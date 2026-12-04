# frozen_string_literal: true

module RecordingStudioBroadcasts
  # Fan-out does not write broadcast recipient rows. This records the snapshot
  # status the admin detail page counts, from each inserted notification and
  # from the channel delivery that follows.
  module DeliveryStatus
    TERMINAL = %w[sent skipped failed].freeze

    module_function

    def record_chunk(recording, people)
      return if people.empty?

      rows = rows_for(recording, people)
      notes = notifications_for(recording, people)
      people.each { |person| record_person(rows[person.id.to_s], notes[person.id.to_s]) }
    end

    def record_delivery(event)
      notification = notification_for(event)
      row = row_for(notification)
      return if row.nil? || row.skip_reason == "cancelled"

      row.update!(DeliveryOutcome.for(notification, event).merge(notification_id: notification.id))
      finish_later(row)
    end

    def record_person(row, notification)
      return if row.nil? || row.skip_reason == "cancelled" || terminal?(row)
      return apply_outcome!(row, notification) if notification
      return unless row.status == "pending"

      row.update!(status: "skipped", skip_reason: "preference")
    end

    def rows_for(recording, people)
      Recipient.where(recording_id: recording.id, recipient_id: people.map(&:id))
               .index_by { |row| row.recipient_id.to_s }
    end

    def notifications_for(recording, people)
      RecordingStudioNotifications::Notification
        .where(notification_scope(recording, people))
        .includes(:deliveries)
        .index_by { |notification| notification.recipient_id.to_s }
    end

    def notification_scope(recording, people)
      {
        idempotency_key: Delivery.idempotency_key(recording),
        recipient_type: people.first.class.base_class.name,
        recipient_id: people.map(&:id)
      }
    end

    def notification_for(event)
      found = RecordingStudioNotifications::Notification.find_by(id: event.payload[:notification_id])
      found if found && broadcast_id(found)
    end

    def row_for(notification)
      return if notification.nil?

      Recipient.find_by(recording_id: broadcast_id(notification), recipient_id: notification.recipient_id)
    end

    def broadcast_id(notification)
      notification.idempotency_key.to_s[%r{\Abroadcast/([0-9a-f-]{36})\z}i, 1]
    end

    def finish_later(row)
      return if Delivery.fan_out_active?

      recording = RecordingStudio::Recording.find_by(id: row.recording_id)
      Delivery.finish(recording, nil) if recording
    end

    def apply_outcome!(row, notification)
      row.update!(DeliveryOutcome.for(notification).merge(notification_id: notification.id))
    end

    def terminal?(row)
      TERMINAL.include?(row.status)
    end
    private_class_method :record_person, :rows_for, :notifications_for, :notification_scope,
                         :notification_for, :row_for, :broadcast_id, :finish_later,
                         :apply_outcome!, :terminal?
  end
end
