# frozen_string_literal: true

require 'test_helper'

class SettlementAttemptFlowTest < ActionDispatch::IntegrationTest
  setup do
    @owner = create_user(name: 'Recipient')
    @owner.update!(upi_id: 'recipient@bank')
    @payer = create_user(name: 'Payer')
    @other = create_user(name: 'Other payer')
    @group = create_group(owner: @owner, members: [@payer, @other])
    create_expense(group: @group, paid_by: @owner, amount: '200.00',
                   splits: { @payer => '100.00', @other => '100.00' })
    @headers = auth_headers_for(@payer)
    @other_headers = auth_headers_for(@other)
    @path = "/api/v1/groups/#{@group.id}/settlement_attempts"
  end

  test 'preparing a payment persists its details without recording a settlement' do
    assert_difference 'SettlementAttempt.count', 1 do
      assert_no_difference 'Settlement.count' do
        prepare_payment(amount: '40.00')
      end
    end

    assert_response :created
    attempt = SettlementAttempt.find(json_response.fetch('id'))
    assert_equal @payer.id, attempt.user_id
    assert_equal @owner.id, attempt.to_user_id
    assert_decimal '40.00', attempt.amount
    assert_equal Date.new(2026, 10, 29), attempt.date
    assert_equal 'Trip payment', attempt.note
    assert attempt.pending?
    assert_equal @owner.name, json_response.dig('to_user', 'name')
  end

  test 'a fresh session recovers only the current payer pending attempt' do
    attempt = prepare_payment
    fresh_session = open_session
    fresh_session.get @path, headers: @headers, as: :json

    assert_equal 200, fresh_session.response.status
    assert_equal [attempt.id], JSON.parse(fresh_session.response.body).pluck('id')

    get @path, headers: @other_headers, as: :json
    assert_response :ok
    assert_empty json_response
  end

  test 'another payment attempt is blocked until the pending one is resolved' do
    existing = prepare_payment(amount: '40.00')
    assert_no_difference 'SettlementAttempt.count' do
      prepare_payment(amount: '60.00')
    end

    assert_response :conflict
    assert_equal existing.id, json_response.dig('payment_attempt', 'id')
    assert_decimal '40.00', existing.reload.amount
  end

  test 'different payers can each prepare a payment to the same recipient' do
    prepare_payment
    assert_difference 'SettlementAttempt.count', 1 do
      prepare_payment(headers: @other_headers)
    end
    assert_response :created
  end

  test 'repeating a partial payment confirmation returns the original settlement' do
    attempt = prepare_payment(amount: '40.00')
    record_payment(attempt)
    assert_response :created
    original_id = json_response.fetch('id')

    assert_no_difference ['Settlement.count', 'Notification.count'] do
      record_payment(attempt)
    end
    assert_response :ok
    assert_equal original_id, json_response.fetch('id')
    assert_decimal '40.00', @group.settlements.sum(:amount)
    assert attempt.reload.recorded?
    assert_equal original_id, attempt.settlement_id
  end

  test 'confirmation uses the saved amount and recipient rather than changed request fields' do
    attempt = prepare_payment(amount: '40.00')
    record_payment(attempt, amount: '100.00', to_user_id: @other.id)
    assert_response :created
    assert_decimal '40.00', Settlement.find(json_response.fetch('id')).amount
    assert_equal @owner.id, json_response.fetch('to_user_id')
  end

  test 'full confirmation can be retried after the group was archived' do
    attempt = prepare_payment
    record_payment(attempt)
    original_id = json_response.fetch('id')
    @group.update!(archived_at: Time.current)

    assert_no_difference 'Settlement.count' do
      record_payment(attempt)
    end
    assert_response :ok
    assert_equal original_id, json_response.fetch('id')
  end

  test 'another payer cannot confirm or cancel an attempt' do
    attempt = prepare_payment
    record_payment(attempt, headers: @other_headers)
    assert_response :not_found
    delete "#{@path}/#{attempt.id}", headers: @other_headers, as: :json
    assert_response :not_found
    assert attempt.reload.pending?
  end

  test 'attempt identifiers cannot be used across groups' do
    attempt = prepare_payment
    other_group = create_group(owner: @owner, members: [@payer])
    post "/api/v1/groups/#{other_group.id}/settlements",
         params: { settlement: { payment_attempt_id: attempt.id } }, headers: @headers, as: :json
    assert_response :not_found
  end

  test 'a pending payment blocks ordinary recording until it is resolved' do
    prepare_payment(amount: '40.00')
    assert_no_difference 'Settlement.count' do
      post "/api/v1/groups/#{@group.id}/settlements",
           params: { settlement: { to_user_id: @owner.id, amount: '40.00' } }, headers: @headers, as: :json
    end
    assert_response :unprocessable_entity
  end

  test 'a changed balance leaves the payment pending with instructions to avoid paying again' do
    attempt = prepare_payment
    create_settlement(group: @group, from: @payer, to: @owner, amount: '60.00')
    assert_no_difference 'Settlement.count' do
      record_payment(attempt)
    end
    assert_response :unprocessable_entity
    assert attempt.reload.pending?
    assert_includes json_response.fetch('errors').join, 'do not pay again'
  end

  test 'confirming no money was sent releases the pending payment' do
    attempt = prepare_payment
    delete "#{@path}/#{attempt.id}", headers: @headers, as: :json
    assert_response :no_content
    assert attempt.reload.cancelled?

    assert_no_difference 'Settlement.count' do
      record_payment(attempt)
    end
    assert_response :unprocessable_entity
    prepare_payment
    assert_response :created
  end

  test 'a recorded payment cannot be cancelled or recreated after its settlement was deleted' do
    attempt = prepare_payment
    record_payment(attempt)
    delete "#{@path}/#{attempt.id}", headers: @headers, as: :json
    assert_response :conflict

    attempt.reload.settlement.destroy!
    assert_no_difference 'Settlement.count' do
      record_payment(attempt)
    end
    assert_response :conflict
    assert attempt.reload.recorded?
  end

  test 'invalid or stale payment details never create an attempt' do
    %w[0 -10 101 invalid NaN Infinity].each do |amount|
      assert_no_difference 'SettlementAttempt.count' do
        prepare_payment(amount: amount)
      end
      assert_response :unprocessable_entity
    end
  end

  test 'archived groups and recipients without UPI details cannot start a payment' do
    @owner.update!(upi_id: nil)
    prepare_payment
    assert_response :unprocessable_entity
    @owner.update!(upi_id: 'recipient@bank')
    @group.update!(archived_at: Time.current)
    prepare_payment
    assert_response :unprocessable_entity
  end

  private

  def prepare_payment(amount: '100.00', headers: @headers)
    post @path, params: { payment_attempt: { to_user_id: @owner.id, amount: amount,
                                             date: '2026-10-29', note: 'Trip payment' } }, headers: headers, as: :json
    SettlementAttempt.find(json_response.fetch('id')) if response.status == 201
  end

  def record_payment(attempt, headers: @headers, **attributes)
    post "/api/v1/groups/#{@group.id}/settlements",
         params: { settlement: { payment_attempt_id: attempt.id, **attributes } }, headers: headers, as: :json
  end
end
