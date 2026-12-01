# frozen_string_literal: true

require 'test_helper'
require 'timeout'

class PaymentReminderConcurrencyTest < ActionDispatch::IntegrationTest
  self.use_transactional_tests = false

  setup do
    @creditor = create_user(name: 'Concurrent creditor')
    @debtor = create_user(name: 'Concurrent debtor')
    @group = create_group(owner: @creditor, members: [@debtor])
    create_expense(group: @group, paid_by: @creditor, amount: '50', splits: { @debtor => '50' })
    @headers = auth_headers_for(@creditor)
  end

  teardown do
    @group&.destroy!
    [@debtor, @creditor].compact.each(&:destroy!)
  end

  test 'simultaneous reminders from separate sessions create exactly one notification' do
    responses = simultaneous_reminders

    assert_equal [201, 429], responses.map(&:status).sort
    assert_equal 1, @debtor.notifications.payment_reminders.count
    assert_equal 0, @group.settlements.count
    assert_decimal '-50', Balances::Calculator.new(@group).call.fetch(@debtor.id)
  end

  test 'a queued reminder rechecks that a group was archived before sending' do
    responses = simultaneous_reminders { @group.update!(archived_at: Time.current) }

    assert_equal [422, 422], responses.map(&:status)
    assert_equal 0, @debtor.notifications.payment_reminders.count
  end

  private

  def simultaneous_reminders
    pids = Queue.new
    threads = []
    @group.with_lock do
      threads = 2.times.map { reminder_thread(open_session, pids) }
      worker_pids = Timeout.timeout(10) { 2.times.map { pids.pop } }
      wait_until_blocked(worker_pids)
      yield if block_given?
    end
    completed_responses(threads)
  ensure
    stop_threads(threads)
  end

  def completed_responses(threads)
    threads.map do |thread|
      assert thread.join(10), 'Reminder request did not finish after the lock was released'
      thread.value
    end
  end

  def stop_threads(threads)
    threads.each do |thread|
      thread.kill if thread.alive?
      thread.join
    end
  end

  def reminder_thread(session, pids)
    path = "/api/v1/groups/#{@group.id}/payment_reminders"
    Thread.new do
      ActiveRecord::Base.connection_pool.with_connection do |connection|
        pids << connection.raw_connection.backend_pid
        session.post path, params: { payment_reminder: { to_user_id: @debtor.id } }, headers: @headers, as: :json
        session.response
      end
    end
  end

  def wait_until_blocked(pids)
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
