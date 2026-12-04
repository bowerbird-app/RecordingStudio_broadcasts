# frozen_string_literal: true

require "test_helper"

class BroadcastAudienceTest < ActiveSupport::TestCase
  setup do
    create_user("old@example.com", created_at: Time.zone.parse("2000-01-01"))
    @ready = create_user("ready@example.com", created_at: Time.zone.parse("2100-01-01"))
    create_user("bounced@example.com", created_at: Time.zone.parse("2100-01-02"))
    @opted_out = create_user("optout@example.com", created_at: Time.zone.parse("2100-01-03"))

    RecordingStudioNotificationsEmail::Suppression.suppress!(address: "bounced@example.com", reason: "bounce", provider: "test")
    %i[email in_app].each do |channel|
      RecordingStudioNotifications::Preference.set!(
        recipient: @opted_out, notification_type: :product_update, channel: channel, enabled: false
      )
    end
    Current.actor = @ready
    @recording = create_broadcast(filter_params: { "registered_after" => "2099-12-31" })
  end

  test "preview counts matching, ready, and left out people without sending or saving anything" do
    counts = nil

    assert_no_difference -> { RecordingStudioNotifications::Notification.count } do
      assert_no_difference -> { RecordingStudioBroadcasts::Recipient.count } do
        assert_no_emails { counts = RecordingStudioBroadcasts.preview(@recording) }
      end
    end

    assert_equal({ matching: 3, eligible: 2, excluded: 1 }, counts)
    assert RecordingStudioBroadcasts::Audience.eligible?(@ready)
    assert RecordingStudioBroadcasts::Audience.eligible?(User.find_by!(email: "bounced@example.com"))
    refute RecordingStudioBroadcasts::Audience.eligible?(@opted_out)
  end

  test "turning email off still leaves someone ready for the inbox" do
    RecordingStudioNotifications::Preference.set!(
      recipient: @ready, notification_type: :product_update, channel: :email, enabled: false
    )

    assert RecordingStudioBroadcasts::Audience.eligible?(@ready)
  end

  test "a suppressed address is left out when the inbox is off" do
    bounced = User.find_by!(email: "bounced@example.com")
    RecordingStudioNotifications::Preference.set!(
      recipient: bounced, notification_type: :product_update, channel: :in_app, enabled: false
    )

    refute RecordingStudioBroadcasts::Audience.eligible?(bounced)
  end

  test "the registered filter narrows the host relation and blank values are ignored" do
    matching = RecordingStudioBroadcasts::Audience.matching_scope("registered_after" => "2099-12-31")
    everyone = RecordingStudioBroadcasts::Audience.matching_scope("registered_after" => "")

    assert_equal %w[bounced@example.com optout@example.com ready@example.com], matching.pluck(:email).sort
    assert_includes everyone.pluck(:email), "old@example.com"
  end

  test "a saved filter the host no longer registers matches nobody" do
    Current.actor = @ready
    recording = create_broadcast(filter_params: { "plan" => "pro" })

    assert_equal({ matching: 0, eligible: 0, excluded: 0 }, RecordingStudioBroadcasts.preview(recording))
  end

  test "preview uses the email channel address register" do
    [ @ready, User.find_by!(email: "bounced@example.com") ].each do |user|
      RecordingStudioNotifications::Preference.set!(
        recipient: user, notification_type: :product_update, channel: :in_app, enabled: false
      )
    end
    RecordingStudioNotificationsEmail.config.recipients.register(User) do |user|
      user.email == "ready@example.com" ? "bounced@example.com" : user.email
    end

    assert_equal({ matching: 3, eligible: 0, excluded: 3 }, RecordingStudioBroadcasts.preview(@recording))
  ensure
    RecordingStudioNotificationsEmail.config.recipients.clear!
  end

  test "snapshot inserts each ready person once" do
    2.times { RecordingStudioBroadcasts::Audience.snapshot!(@recording) }

    rows = RecordingStudioBroadcasts::Recipient.where(recording_id: @recording.id).order(:recipient_id)
    bounced = User.find_by!(email: "bounced@example.com")
    assert_equal [ @ready.id, bounced.id ].sort, rows.pluck(:recipient_id).sort
    assert_equal [ "pending" ], rows.pluck(:status).uniq
    refute_includes rows.pluck(:recipient_id), @opted_out.id
  end
end
