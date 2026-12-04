# frozen_string_literal: true

require "test_helper"

class BroadcastDeliveryTest < ActiveSupport::TestCase
  # WindowTransitionJob emits after the surrounding transaction commits.
  # The fixture transaction would swallow that, so these tests commit.
  self.use_transactional_tests = false

  include ActiveSupport::Testing::TimeHelpers

  Campaign = RecordingStudioBroadcasts::Campaign
  Delivery = RecordingStudioBroadcasts::Delivery
  Recipient = RecordingStudioBroadcasts::Recipient

  setup do
    reset_tables!
    ActionMailer::Base.deliveries.clear
    @ann = create_user("ann@example.com")
    @bob = create_user("bob@example.com")
    grant_sender!(@ann)
    Current.actor = @ann
    @recording = create_broadcast
  end

  teardown { reset_tables! }

  test "a send finishes as sent when the job has no current actor" do
    queued = []
    later = RecordingStudioNotifications::FanOutDeliveryJob.method(:perform_later)
    RecordingStudioNotifications::FanOutDeliveryJob.stub(:perform_later, lambda { |*args|
      queued << args
      later.call(*args)
    }) do
      perform_enqueued_jobs(except: RecordingStudioNotifications::FanOutDeliveryJob) do
        RecordingStudioBroadcasts.launch(@recording, actor: @ann)
      end
    end

    assert_equal "sending", broadcast_status(@recording)
    Current.actor = nil

    assert_emails 2 do
      queued.each { |args| RecordingStudioNotifications::FanOutDeliveryJob.perform_now(*args) }
    end

    assert_equal "completed", broadcast_status(@recording)
    assert_equal @ann, @recording.events(actions: "updated", limit: 1).first.actor
    refute_includes RecordingStudioBroadcasts::Campaign.actions_for(broadcast_status(@recording)), :cancel
  end

  test "launch emails each ready person once and completes" do
    assert_emails 2 do
      perform_enqueued_jobs { RecordingStudioBroadcasts.launch(@recording, actor: @ann) }
    end

    mail = ActionMailer::Base.deliveries.find { |message| message.to == [ "bob@example.com" ] }
    text = mail.text_part.decoded
    assert_equal "What's new in October", mail.subject
    assert_includes text, "We shipped broadcasts."
    notice = RecordingStudioNotifications::Notification.find_by!(
      recipient: @bob, idempotency_key: Delivery.idempotency_key(@recording)
    )
    assert_equal RecordingStudioBroadcasts::NOTICE_TITLE_KEY, notice.title_key
    assert_equal RecordingStudioBroadcasts::NOTICE_SHORT_KEY, notice.body_key
    assert_nil notice.url
    assert_equal "What's new in October", notice.title
    assert_equal "We shipped broadcasts.", notice.params["body"]
    assert_includes notice.deliveries.map(&:channel), "in_app"
    assert_includes notice.deliveries.map(&:channel), "email"
    assert_equal 1, text.scan("Unsubscribe:").size
    assert_match %r{\A<http://example.com/notifications/unsubscribe/product_update/email\?token=.+>\z},
                 mail["List-Unsubscribe"].value
    assert_equal "List-Unsubscribe=One-Click", mail["List-Unsubscribe-Post"].value
    assert_equal %w[sent sent], Recipient.where(recording_id: @recording.id).pluck(:status)
    assert_equal "completed", broadcast_status(@recording)
    assert_raises(ArgumentError) { RecordingStudioBroadcasts.launch(@recording, actor: nil) }
  end

  test "a retry after the snapshot rows were not recorded sends nothing more" do
    start_sending!
    key = Delivery.idempotency_key(@recording)

    Delivery.stub(:finish, nil) do
      assert_emails(2) { deliver! }
      assert_equal 2, notifications_for(key).count

      Recipient.where(recording_id: @recording.id).update_all(
        status: "pending", skip_reason: nil, notification_id: nil, claimed_at: nil, updated_at: Time.current
      )

      assert_no_emails { deliver! }
    end

    assert_equal %w[sent sent], Recipient.where(recording_id: @recording.id).pluck(:status)
    assert_equal "broadcast/#{@recording.id}", key
    assert_equal 2, notifications_for(key).count
    Delivery.finish(@recording, @ann)
    assert_equal "completed", broadcast_status(@recording)
  end

  test "cancel skips the people not yet sent to and sends nothing more" do
    RecordingStudioBroadcasts.launch(@recording, actor: @ann)
    RecordingStudioBroadcasts.cancel(@recording, actor: @ann)

    assert_no_emails { 4.times { perform_enqueued_jobs } }
    assert_equal [ %w[skipped cancelled] ] * 2, Recipient.where(recording_id: @recording.id).pluck(:status, :skip_reason)
    assert_equal "cancelled", broadcast_status(@recording)
    assert_no_enqueued_jobs
  end

  test "cancel during fan-out stops the chunks that have not been loaded" do
    start_sending!
    chunks = 0
    record_chunk = Delivery.method(:record_chunk)

    Delivery.stub(:record_chunk, lambda { |recording, people|
      record_chunk.call(recording, people)
      chunks += 1
      RecordingStudioBroadcasts.cancel(@recording, actor: @ann) if chunks == 1
    }) do
      RecordingStudioNotifications::Services::FanOut.stub(:chunk_size, 1) do
        assert_emails(1) { deliver! }
      end
    end

    counts = Recipient.where(recording_id: @recording.id).group(:status, :skip_reason).count
    assert_equal 1, counts[["sent", nil]]
    assert_equal 1, counts[["skipped", "cancelled"]]
    assert_equal "cancelled", broadcast_status(@recording)
  end

  test "an email failure still delivers the inbox" do
    start_sending!
    adapter = RecordingStudioNotifications.channels.fetch(:email)
    original = adapter.method(:deliver)

    adapter.stub(:deliver, failure_for(@bob, original)) do
      assert_emails(1) { deliver! }
    end

    bob = Recipient.find_by!(recording_id: @recording.id, recipient_id: @bob.id)
    notice = RecordingStudioNotifications::Notification.find(bob.notification_id)
    assert_equal "sent", bob.status
    assert_predicate notice.deliveries.find_by!(channel: "in_app"), :delivered?
    refute_predicate notice.deliveries.find_by!(channel: "email"), :delivered?
    assert_equal "sent", Recipient.find_by!(recording_id: @recording.id, recipient_id: @ann.id).status
    assert_equal "completed", broadcast_status(@recording)
  end

  test "a failure on every channel marks that person failed and still sends the others" do
    start_sending!
    adapter = RecordingStudioNotifications.channels.fetch(:email)
    original = adapter.method(:deliver)

    inbox = RecordingStudioNotifications.channels.fetch(:in_app)
    inbox.stub(:deliver, ->(*) { raise RecordingStudioNotificationsEmail::DeliveryError, "inbox down" }) do
      adapter.stub(:deliver, failure_for(@bob, original)) do
        assert_emails(1) { deliver! }
      end
    end

    bob = Recipient.find_by!(recording_id: @recording.id, recipient_id: @bob.id)
    ann = Recipient.find_by!(recording_id: @recording.id, recipient_id: @ann.id)
    assert_equal "failed", bob.status
    assert_equal "sent", ann.status
    delivery = RecordingStudioNotifications::Notification.find(bob.notification_id).deliveries.find_by!(channel: "email")
    refute_predicate delivery, :delivered?
    assert_match(/from/i, delivery.error_message)
    assert_equal "completed", broadcast_status(@recording)
  end

  test "someone who turns product updates off after launch is skipped without a notification" do
    start_sending!
    %i[email in_app].each do |channel|
      RecordingStudioNotifications::Preference.set!(
        recipient: @bob, notification_type: :product_update, channel: channel, enabled: false
      )
    end

    assert_no_difference -> { RecordingStudioNotifications::Notification.where(recipient_id: @bob.id).count } do
      assert_emails(1) { deliver! }
    end

    row = Recipient.find_by!(recording_id: @recording.id, recipient_id: @bob.id)
    assert_equal [ "skipped", "preference" ], [ row.status, row.skip_reason ]
    assert_equal "sent", Recipient.find_by!(recording_id: @recording.id, recipient_id: @ann.id).status
    assert_equal "completed", broadcast_status(@recording)
  end

  test "a suppressed address skips email and still delivers the inbox" do
    start_sending!
    RecordingStudioNotificationsEmail::Suppression.suppress!(
      address: "bob@example.com", reason: "complaint", provider: "test"
    )

    assert_emails(1) { deliver! }

    row = Recipient.find_by!(recording_id: @recording.id, recipient_id: @bob.id)
    notice = RecordingStudioNotifications::Notification.find(row.notification_id)
    assert_equal "sent", row.status
    assert_predicate notice.deliveries.find_by!(channel: "in_app"), :delivered?
    refute_predicate notice.deliveries.find_by!(channel: "email"), :delivered?
    assert_equal [ "ann@example.com" ], ActionMailer::Base.deliveries.flat_map(&:to)
    assert_equal "completed", broadcast_status(@recording)
  end

  test "a suppressed address with the inbox turned off is skipped" do
    start_sending!
    RecordingStudioNotifications::Preference.set!(
      recipient: @bob, notification_type: :product_update, channel: :in_app, enabled: false
    )
    RecordingStudioNotificationsEmail::Suppression.suppress!(
      address: "bob@example.com", reason: "complaint", provider: "test"
    )

    assert_emails(1) { deliver! }

    row = Recipient.find_by!(recording_id: @recording.id, recipient_id: @bob.id)
    assert_equal [ "skipped", "suppressed" ], [ row.status, row.skip_reason ]
    assert_equal "completed", broadcast_status(@recording)
  end

  test "a subject and body with percent signs, interpolation markers, and HTML go out as written" do
    subject_line = "50% off %{foo}"
    body = "Save 50% on <b>plans</b> %{foo}"
    recording = create_broadcast(actor: @ann, subject: subject_line, body: body)

    notification = nil
    assert_emails(1) { notification = RecordingStudioBroadcasts.test_send(recording, actor: @ann) }

    mail = ActionMailer::Base.deliveries.last
    assert_equal subject_line, mail.subject
    assert_equal subject_line, notification.title
    assert_equal RecordingStudioBroadcasts::NOTICE_SHORT_KEY, notification.body_key
    assert_equal subject_line, notification.params["title"]
    assert_equal body, notification.params["body"]
    assert_includes mail.text_part.decoded, body
    assert_includes mail.html_part.decoded, "Save 50% on &lt;b&gt;plans&lt;/b&gt; %{foo}"
    refute_includes mail.html_part.decoded, "<b>plans</b>"
  end

  test "notice translations load from the gem locale" do
    locale = RecordingStudioBroadcasts::Engine.root.join("config/locales/en.yml")
    assert_includes I18n.load_path.map { |path| File.expand_path(path) }, locale.to_s

    assert_equal "Hello", I18n.t(RecordingStudioBroadcasts::NOTICE_TITLE_KEY, title: "Hello")
    assert_equal "View online: /published/1/hello", I18n.t(
      RecordingStudioBroadcasts::NOTICE_SHORT_KEY, url: "/published/1/hello"
    )
    assert_equal "Body\n\nView online: http://example.com/published/1/hello", I18n.t(
      RecordingStudioBroadcasts::NOTICE_EMAIL_BODY_KEY,
      body: "Body", online_url: "http://example.com/published/1/hello"
    )
    assert_equal "Product update", RecordingStudioNotifications::Translation.translate(
      RecordingStudioBroadcasts::NOTICE_LABEL_KEY
    )
    assert_equal "News on the channels you already use.", RecordingStudioNotifications::Translation.translate(
      RecordingStudioBroadcasts::NOTICE_DESCRIPTION_KEY
    )
    assert_equal "Sent when an admin sends a broadcast.", RecordingStudioNotifications::Translation.translate(
      RecordingStudioBroadcasts::NOTICE_TRIGGER_KEY
    )
  end

  test "someone who turns email off still gets the inbox" do
    start_sending!
    RecordingStudioNotifications::Preference.set!(
      recipient: @bob, notification_type: :product_update, channel: :email, enabled: false
    )

    assert_emails(1) { deliver! }

    row = Recipient.find_by!(recording_id: @recording.id, recipient_id: @bob.id)
    notice = RecordingStudioNotifications::Notification.find(row.notification_id)
    assert_equal "sent", row.status
    assert_predicate notice.deliveries.find_by!(channel: "in_app"), :delivered?
    assert_nil notice.deliveries.find_by(channel: "email")
    assert_equal [ "ann@example.com" ], ActionMailer::Base.deliveries.flat_map(&:to)
  end

  test "someone who opted out of every channel is left out of the audience" do
    %i[email in_app].each do |channel|
      RecordingStudioNotifications::Preference.set!(
        recipient: @bob, notification_type: :product_update, channel: channel, enabled: false
      )
    end

    assert_emails(1) do
      perform_enqueued_jobs { RecordingStudioBroadcasts.launch(@recording, actor: @ann) }
    end

    assert_nil Recipient.find_by(recording_id: @recording.id, recipient_id: @bob.id)
    assert_nil RecordingStudioNotifications::Notification.find_by(
      recipient: @bob, idempotency_key: Delivery.idempotency_key(@recording)
    )
    assert_equal "sent", Recipient.find_by!(recording_id: @recording.id, recipient_id: @ann.id).status
  end

  test "the audience filter leaves people outside it with nothing" do
    create_user("old@example.com", created_at: Time.zone.parse("2000-01-01"))
    future = create_user("future@example.com", created_at: Time.zone.parse("2100-01-01"))
    recording = create_broadcast(filter_params: { "registered_after" => "2099-12-31" })

    perform_enqueued_jobs { RecordingStudioBroadcasts.launch(recording, actor: @ann) }

    assert_equal [ future.id ], Recipient.where(recording_id: recording.id).pluck(:recipient_id)
    assert_nil RecordingStudioNotifications::Notification.find_by(
      recipient_id: @bob.id, idempotency_key: Delivery.idempotency_key(recording)
    )
  end

  test "a send by someone who cannot send leaves the draft and reaches nobody" do
    stranger = create_user("stranger@example.com")

    assert_no_emails do
      assert_no_enqueued_jobs { RecordingStudioBroadcasts.launch(@recording, actor: stranger) }
    end

    assert_equal "draft", broadcast_status(@recording)
    assert_equal 0, Recipient.where(recording_id: @recording.id).count
  end

  test "launch sends through a background job" do
    assert_enqueued_with(job: RecordingStudioBroadcasts::DeliverBroadcastJob, args: [ @recording, @ann ]) do
      RecordingStudioBroadcasts.launch(@recording, actor: @ann)
    end

    assert_equal "sending", broadcast_status(@recording)
    assert_equal 2, Recipient.where(recording_id: @recording.id, status: "pending").count
  end

  test "a published send links every channel to the public page" do
    perform_enqueued_jobs { RecordingStudioBroadcasts.publish_now(@recording, actor: @ann) }

    notice = RecordingStudioNotifications::Notification.find_by!(
      recipient: @bob, idempotency_key: Delivery.idempotency_key(@recording)
    )
    assert_match %r{\A/published/}, notice.url
    assert_equal RecordingStudioBroadcasts::NOTICE_SHORT_KEY, notice.body_key
    assert_equal "View online: #{notice.url}", notice.body
    assert_equal "What's new in October", notice.title
    mail = ActionMailer::Base.deliveries.find { |message| message.to == [ "bob@example.com" ] }
    text = mail.text_part.decoded
    assert_includes text, "We shipped broadcasts."
    assert_includes text, "View online: http://example.com#{notice.url}"
    html = mail.html_part.decoded
    assert_includes html, "We shipped broadcasts."
    assert_includes html, %(href="http://example.com#{notice.url}")
    assert_includes html, ">View online</a>"
    assert_equal "completed", broadcast_status(@recording)
    refute_includes RecordingStudioBroadcasts::Campaign.actions_for("completed"), :cancel
  end

  test "product updates use the channels notifications has registered" do
    type = RecordingStudioNotifications.notification_types.fetch(:product_update)
    assert_includes type.default_channels, :email
    assert_includes type.default_channels, :in_app
    assert_equal RecordingStudioNotifications.channels.keys.sort, type.available_channels.sort
    assert type.inbox
  end

  test "a test send emails only the person asking and leaves the draft alone" do
    assert_emails(1) { RecordingStudioBroadcasts.test_send(@recording, actor: @ann) }

    assert_equal [ "ann@example.com" ], ActionMailer::Base.deliveries.last.to
    assert_equal "draft", broadcast_status(@recording)
    assert_equal 0, Recipient.where(recording_id: @recording.id).count
  end

  test "a test send with a missing from does not raise" do
    notification = RecordingStudioNotificationsEmail.configuration.stub(:from, nil) do
      RecordingStudioBroadcasts.test_send(@recording, actor: @ann)
    end

    assert_predicate notification, :persisted?
    assert_equal "draft", broadcast_status(@recording)
    delivery = notification.deliveries.find_by!(channel: "email")
    refute_predicate delivery, :delivered?
  end

  test "the scheduled job launches at the latest schedule and the superseded job does nothing" do
    first = 1.hour.from_now.change(usec: 0)
    latest = 2.hours.from_now.change(usec: 0)
    RecordingStudioBroadcasts.schedule(@recording, at: first, actor: @ann)
    RecordingStudioBroadcasts.schedule(@recording, at: latest, actor: @ann)

    travel_to(first + 1.minute) do
      perform_enqueued_jobs(only: RecordingStudioPublishable::WindowTransitionJob, at: Time.current)
      assert_equal "scheduled", broadcast_status(@recording)
      assert_no_enqueued_jobs(only: RecordingStudioBroadcasts::DeliverBroadcastJob)
    end

    travel_to(latest + 1.minute) do
      perform_enqueued_jobs(only: RecordingStudioPublishable::WindowTransitionJob, at: Time.current)
      assert_equal "sending", broadcast_status(@recording)
    end
    assert_enqueued_with(job: RecordingStudioBroadcasts::DeliverBroadcastJob, args: [ @recording, @ann ])
  end

  private

  def start_sending!
    RecordingStudioBroadcasts::Audience.snapshot!(@recording)
    Campaign.revise!(@recording, actor: @ann, status: "sending")
  end

  def deliver!
    perform_enqueued_jobs { RecordingStudioBroadcasts::DeliverBroadcastJob.perform_now(@recording, @ann) }
  end

  def notifications_for(key)
    RecordingStudioNotifications::Notification.where(idempotency_key: key)
  end

  def failure_for(person, original)
    lambda do |notification:, delivery:|
      raise RecordingStudioNotificationsEmail::DeliveryError, "from is missing" if notification.recipient_id == person.id

      original.call(notification:, delivery:)
    end
  end
end
