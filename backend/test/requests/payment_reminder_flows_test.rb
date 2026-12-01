# frozen_string_literal: true

require 'test_helper'

class PaymentReminderFlowsTest < ActionDispatch::IntegrationTest
  setup do
    @creditor = create_user(name: 'Creditor')
    @debtor = create_user(name: 'Debtor')
    @other = create_user(name: 'Other member')
    @guest = create_user(name: 'Guest', guest: true)
    @group = create_group(owner: @creditor, members: [@debtor, @other, @guest])
    create_expense(group: @group, paid_by: @creditor, amount: '100',
                   splits: { @debtor => '50', @other => '50' })
    @creditor_headers = auth_headers_for(@creditor)
    @debtor_headers = auth_headers_for(@debtor)
    @other_headers = auth_headers_for(@other)
  end

  test 'creditor reminds the debtor using the current server calculated amount' do
    balances_before = Balances::Calculator.new(@group).call
    assert_difference 'Notification.count', 1 do
      assert_no_difference 'Settlement.count' do
        remind(amount: '999', actor_id: @other.id)
      end
    end

    assert_response :created
    notification = @debtor.notifications.payment_reminders.sole
    assert_equal @creditor, notification.actor
    assert_equal @group, notification.group
    assert_equal @group, notification.notifiable
    assert_equal "Payment reminder from #{@creditor.name}", notification.title
    assert_includes notification.body, 'INR 50.00'
    assert_not_includes notification.body, '999'
    assert_equal "/groups/#{@group.id}", notification.url
    assert_equal balances_before, Balances::Calculator.new(@group).call
    assert_equal (notification.created_at + 24.hours).iso8601, json_response.fetch('next_available_at')
    assert_empty @creditor.notifications
  end

  test 'a creditor who is an ordinary group member can also send a reminder' do
    create_expense(group: @group, paid_by: @other, amount: '25', splits: { @debtor => '25' })
    remind(headers: @other_headers)
    assert_response :created
    assert_equal @other, @debtor.notifications.payment_reminders.sole.actor
    assert_includes @debtor.notifications.payment_reminders.sole.body, 'INR 25.00'
  end

  test 'a reminder appears only in the debtor notification feed' do
    remind
    get '/api/v1/notifications', headers: @debtor_headers, as: :json
    assert_response :ok
    assert_equal 1, json_response.fetch('unread_count')
    entry = json_response.fetch('notifications').sole
    assert_equal 'payment_reminder', entry.fetch('event_type')
    assert_equal @creditor.id, entry.dig('actor', 'id')
    assert_includes entry.fetch('body'), 'INR 50.00'

    get '/api/v1/notifications', headers: @creditor_headers, as: :json
    assert_empty json_response.fetch('notifications')
  end

  test 'the debtor cannot send a reminder in the opposite direction' do
    assert_no_difference 'Notification.count' do
      remind(recipient: @creditor, headers: @debtor_headers)
    end
    assert_response :unprocessable_entity
  end

  test 'a group member cannot remind themselves or someone who does not owe them' do
    [@creditor, @guest].each do |recipient|
      assert_no_difference 'Notification.count' do
        remind(recipient: recipient)
      end
      assert_response :unprocessable_entity
    end
  end

  test 'guests with a debt cannot receive reminders' do
    create_expense(group: @group, paid_by: @creditor, amount: '20', splits: { @guest => '20' })
    assert_no_difference 'Notification.count' do
      remind(recipient: @guest)
    end
    assert_response :unprocessable_entity
    assert_includes json_response.fetch('errors').join, 'Guest'
  end

  test 'non members cannot send or receive reminders for the group' do
    outsider = create_user(name: 'Outsider')
    outsider_headers = auth_headers_for(outsider)
    remind(headers: outsider_headers)
    assert_response :not_found
    remind(recipient: outsider)
    assert_response :not_found
  end

  test 'authentication is required' do
    remind(headers: {})
    assert_response :unauthorized
  end

  test 'archived groups reject reminders' do
    @group.update!(archived_at: Time.current)
    assert_no_difference 'Notification.count' do
      remind
    end
    assert_response :unprocessable_entity
  end

  test 'already settled debts cannot be reminded and partial payments reduce the reminder amount' do
    create_settlement(group: @group, from: @debtor, to: @creditor, amount: '20')
    remind
    assert_response :created
    assert_includes @debtor.notifications.payment_reminders.sole.body, 'INR 30.00'

    create_settlement(group: @group, from: @debtor, to: @creditor, amount: '30')
    assert_no_difference 'Notification.count' do
      remind
    end
    assert_response :unprocessable_entity
  end

  test 'reading a reminder or paying partially does not bypass the cooldown' do
    travel_to Time.current.change(usec: 0) do
      remind
      @debtor.notifications.payment_reminders.sole.update!(read_at: Time.current)
      create_settlement(group: @group, from: @debtor, to: @creditor, amount: '20')
      assert_no_difference 'Notification.count' do
        remind
      end
      assert_response :too_many_requests
      assert_equal '86400', response.headers['Retry-After']
      assert_equal 24.hours.from_now.iso8601, json_response.fetch('next_available_at')
    end
  end

  test 'a reminder becomes available again at the 24 hour boundary' do
    sent_at = Time.current.change(usec: 0)
    travel_to sent_at do
      remind
    end
    travel_to sent_at + 24.hours - 1.second do
      @creditor_headers = auth_headers_for(@creditor)
      remind
      assert_response :too_many_requests
      assert_equal '1', response.headers['Retry-After']
    end
    travel_to sent_at + 24.hours do
      @creditor_headers = auth_headers_for(@creditor)
      assert_difference 'Notification.count', 1 do
        remind
      end
      assert_response :created
    end
  end

  test 'cooldown is separate for each debtor and each group' do
    remind
    remind(recipient: @other)
    assert_response :created

    other_group = create_group(owner: @creditor, members: [@debtor])
    create_expense(group: other_group, paid_by: @creditor, amount: '10', splits: { @debtor => '10' })
    remind(group: other_group)
    assert_response :created
    assert_equal 3, Notification.payment_reminders.count
  end

  test 'payment reminder preference can be updated through the profile and is respected' do
    patch '/api/v1/profile', params: { user: { notify_payment_reminder: false } },
                             headers: @debtor_headers, as: :json
    assert_response :ok
    assert_equal false, json_response.dig('user', 'notification_preferences', 'notify_payment_reminder')
    assert_no_difference 'Notification.count' do
      remind
    end
    assert_response :unprocessable_entity
    assert_includes json_response.fetch('errors').join, 'turned off'
  end

  test 'balances expose reminder availability only for payments owed to the viewer' do
    get "/api/v1/groups/#{@group.id}/balances", headers: @creditor_headers, as: :json
    assert_response :ok
    assert_equal true, suggestion_from(@debtor).dig('reminder', 'can_send')
    remind
    get "/api/v1/groups/#{@group.id}/balances", headers: @creditor_headers, as: :json
    assert_equal false, suggestion_from(@debtor).dig('reminder', 'can_send')
    assert suggestion_from(@debtor).dig('reminder', 'next_available_at')

    get "/api/v1/groups/#{@group.id}/balances", headers: @other_headers, as: :json
    assert(json_response.fetch('suggested_settlements').all? { |row| row['reminder'].nil? })
  end

  test 'existing simplified groups can remind their currently suggested debtors' do
    @group.update!(simplify_debts: true)
    remind
    assert_response :created
    assert_includes @debtor.notifications.payment_reminders.sole.body, 'INR 50.00'
  end

  test 'push dispatch happens once and retries do not dispatch it again' do
    deliveries = []
    with_push_sender(->(notification) { deliveries << notification.id }) do
      remind
      assert_response :created
      remind
      assert_response :too_many_requests
    end
    assert_equal [@debtor.notifications.payment_reminders.sole.id], deliveries
  end

  test 'push failure does not lose the saved reminder or fail the request' do
    with_push_sender(->(_notification) { raise StandardError, 'Push is unavailable' }) do
      remind
      assert_response :created
    end
    assert_equal 1, @debtor.notifications.payment_reminders.count
  end

  private

  def remind(recipient: @debtor, headers: @creditor_headers, group: @group, **attributes)
    post "/api/v1/groups/#{group.id}/payment_reminders",
         params: { payment_reminder: { to_user_id: recipient.id, **attributes } }, headers: headers, as: :json
  end

  def suggestion_from(member)
    json_response.fetch('suggested_settlements').find { |row| row.dig('from', 'id') == member.id }
  end

  def with_push_sender(replacement)
    original = PushNotifications::Sender.method(:call)
    PushNotifications::Sender.define_singleton_method(:call, replacement)
    yield
  ensure
    PushNotifications::Sender.define_singleton_method(:call, original)
  end
end
