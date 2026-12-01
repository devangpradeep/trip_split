# frozen_string_literal: true

require 'test_helper'
require 'timeout'

class SettlementConcurrencyTest < ActionDispatch::IntegrationTest
  # Each request needs a separate connection and must see committed fixtures.
  self.use_transactional_tests = false

  setup do
    @owner = create_user(name: 'Concurrency owner')
    @payer = create_user(name: 'Concurrency payer')
    @guest = create_user(name: 'Concurrency guest', guest: true)
    @group = create_group(owner: @owner, members: [@payer, @guest])
    @payer_headers = auth_headers_for(@payer)
    @owner_headers = auth_headers_for(@owner)
  end

  teardown do
    @group&.destroy!
    [@guest, @payer, @owner].compact.each(&:destroy!)
  end

  [false, true].each do |simplify_debts|
    mode = simplify_debts ? 'simplified' : 'direct'

    test "#{mode} duplicate full payments cannot overpay the same debt" do
      prepare_debt(simplify_debts: simplify_debts)

      responses = overlapping_payments(amount: '100.00')

      assert_equal [201, 422], responses.map(&:status).sort
      assert_equal 1, @group.settlements.count
      assert_decimal '100.00', @group.settlements.sum(:amount)
      assert_empty Balances::SettlementPlanner.new(@group).call
      assert_includes rejected_errors(responses), 'No payable balance found for this member'
      assert_equal 1, @owner.notifications.where(event_type: 'settlement_created').count
    end

    test "#{mode} overlapping partial payments use the updated payable limit" do
      prepare_debt(simplify_debts: simplify_debts)

      responses = overlapping_payments(amount: '60.00')

      assert_equal [201, 422], responses.map(&:status).sort
      assert_decimal '60.00', @group.settlements.sum(:amount)
      assert_decimal '-40.00', Balances::Calculator.new(@group).call.fetch(@payer.id)
      assert_includes rejected_errors(responses), 'Amount exceeds payable limit of 40.00'
    end

    test "#{mode} overlapping partial payments within the balance both succeed" do
      prepare_debt(simplify_debts: simplify_debts)

      responses = overlapping_payments(amount: '40.00')

      assert_equal [201, 201], responses.map(&:status)
      assert_equal 2, @group.settlements.count
      assert_decimal '80.00', @group.settlements.sum(:amount)
      assert_decimal '-20.00', Balances::Calculator.new(@group).call.fetch(@payer.id)
    end

    test "#{mode} concurrent guest proxy payments cannot overpay" do
      prepare_debt(simplify_debts: simplify_debts, payer: @guest)

      responses = overlapping_payments(amount: '100.00', payer: @guest, headers: @owner_headers)

      assert_equal [201, 422], responses.map(&:status).sort
      assert_decimal '100.00', @group.settlements.sum(:amount)
      assert_empty Balances::SettlementPlanner.new(@group).call
      assert_equal 0, @owner.notifications.where(event_type: 'settlement_created').count
    end

    test "#{mode} concurrent confirmations of one partial payment record it once" do
      prepare_debt(simplify_debts: simplify_debts)
      attempt = @group.settlement_attempts.create!(user: @payer, to_user: @owner,
                                                   amount: '40.00', date: Date.current)

      responses = overlapping_payments(amount: '40.00', attempt_id: attempt.id)

      assert_equal [200, 201], responses.map(&:status).sort
      assert_equal 1, @group.settlements.count
      assert_decimal '40.00', @group.settlements.sum(:amount)
      assert_equal 1, responses.map { |response| JSON.parse(response.body).fetch('id') }.uniq.length
      assert_equal 1, @owner.notifications.where(event_type: 'settlement_created').count
      assert attempt.reload.recorded?
    end

    test "#{mode} simultaneous payment preparation creates only one pending attempt" do
      prepare_debt(simplify_debts: simplify_debts)
      @owner.update!(upi_id: 'recipient@bank')

      responses = overlapping_payments(amount: '40.00', preparing: true)

      assert_equal [201, 409], responses.map(&:status).sort
      assert_equal 1, @group.settlement_attempts.pending.count
      assert_equal 0, @group.settlements.count
    end
  end

  test 'a queued payment rechecks whether the group was archived while waiting' do
    prepare_debt(simplify_debts: false)

    responses = overlapping_payments(amount: '100.00') do
      create_settlement(group: @group, from: @payer, to: @owner, amount: '100.00')
      @group.update!(archived_at: Time.current)
    end

    assert_equal [422, 422], responses.map(&:status)
    assert_equal 1, @group.settlements.count
    assert_decimal '100.00', @group.settlements.sum(:amount)
    responses.each do |response|
      assert_includes JSON.parse(response.body).fetch('errors'), 'Restore this group before changing settlements'
    end
  end

  private

  def prepare_debt(simplify_debts:, payer: @payer)
    @group.update!(simplify_debts: simplify_debts)
    create_expense(group: @group, paid_by: @owner, amount: '100.00', splits: { payer => '100.00' })
  end

  def rejected_errors(responses)
    JSON.parse(responses.find { |response| response.status == 422 }.body).fetch('errors')
  end

  def overlapping_payments(amount:, payer: @payer, headers: @payer_headers, attempt_id: nil, preparing: false)
    resource = preparing ? 'settlement_attempts' : 'settlements'
    params = { preparing ? :payment_attempt : :settlement => payment_payload(amount, payer, attempt_id) }
    overlapping_requests("/api/v1/groups/#{@group.id}/#{resource}", params, headers) { yield if block_given? }
  end

  def overlapping_requests(path, params, headers)
    worker_pids = Queue.new
    threads = []

    @group.with_lock do
      threads = 2.times.map do
        settlement_request_thread(path, params, headers, worker_pids)
      end

      pids = Timeout.timeout(10) { 2.times.map { worker_pids.pop } }
      wait_for_blocked_requests(pids)
      yield if block_given?
    end

    threads.map { |thread| completed_response(thread) }
  ensure
    stop_request_threads(threads)
  end

  def payment_payload(amount, payer, attempt_id)
    payload = { to_user_id: @owner.id, amount: amount }
    payload[:from_user_id] = payer.id if payer.is_guest?
    payload[:payment_attempt_id] = attempt_id if attempt_id
    payload
  end

  def settlement_request_thread(path, params, headers, worker_pids)
    session = open_session

    Thread.new do
      ActiveRecord::Base.connection_pool.with_connection do |connection|
        worker_pids << connection.raw_connection.backend_pid
        session.post path, params: params, headers: headers, as: :json
        session.response
      end
    end
  end

  def completed_response(thread)
    assert thread.join(10), 'Settlement request did not finish after the group lock was released'
    thread.value
  end

  def stop_request_threads(threads)
    threads.each do |thread|
      thread.kill if thread.alive?
      thread.join
    end
  end

  def wait_for_blocked_requests(pids)
    # Wait for actual PostgreSQL lock contention, rather than assuming that
    # starting two threads makes their balance checks overlap. Without the fix,
    # both requests check the old balance and then block while inserting.
    sql = <<~SQL
      SELECT COUNT(*) FROM UNNEST(ARRAY[#{pids.join(',')}]) AS workers(pid)
      WHERE CARDINALITY(pg_blocking_pids(workers.pid)) > 0
    SQL
    ActiveRecord::Base.uncached do
      Timeout.timeout(10) do
        loop do
          break if ActiveRecord::Base.connection.select_value(sql).to_i == pids.length

          sleep 0.01
        end
      end
    end
  end
end
