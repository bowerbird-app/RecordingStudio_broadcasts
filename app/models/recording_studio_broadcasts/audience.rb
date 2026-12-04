# frozen_string_literal: true

module RecordingStudioBroadcasts
  module Audience
    module_function

    def matching_scope(filter_params)
      scope = recipients.relation.call
      filters = RecordingStudioBroadcasts.filters
      # A saved filter the host no longer registers must not widen the audience to everyone.
      return scope.none if filters.unknown_keys(filter_params).any?

      filters.apply(scope, filter_params)
    end

    def counts(filter_params)
      matching = 0
      eligible = 0
      matching_scope(filter_params).find_each do |recipient|
        matching += 1
        eligible += 1 if eligible?(recipient)
      end
      { matching:, eligible:, excluded: matching - eligible }
    end

    def snapshot!(recording)
      matching_scope(recording.recordable.filter_params).find_in_batches do |batch|
        rows = batch.select { |recipient| eligible?(recipient) }.map { |recipient| row_for(recording, recipient) }
        Recipient.insert_all(rows, unique_by: %i[recording_id recipient_type recipient_id]) if rows.any?
      end
    end

    def eligible?(recipient)
      type = RecordingStudioNotifications.notification_types.fetch(NOTIFICATION_TYPE)
      channels = (Array(type.default_channels) + type.optional_channels + type.required_channels).uniq
      channels.any? { |channel| channel_open?(recipient, type, channel) }
    end

    def channel_open?(recipient, type, channel)
      return true if type.required_channels.include?(channel) && ready_for_channel?(recipient, channel)
      return false unless preference_on?(recipient, type, channel)

      ready_for_channel?(recipient, channel)
    end

    def preference_on?(recipient, type, channel)
      RecordingStudioNotifications::Preference.enabled_for?(
        recipient:, notification_type: NOTIFICATION_TYPE, channel:,
        default: Array(type.default_channels).include?(channel)
      )
    end

    def ready_for_channel?(recipient, channel)
      return email_ready?(recipient) if channel == :email

      adapter = RecordingStudioNotifications.channels.fetch(channel)
      return true unless adapter.respond_to?(:available_for?)

      adapter.available_for?(recipient:, notification: nil, delivery: nil)
    rescue KeyError
      false
    end

    def email_ready?(recipient)
      addresses = addresses_for(recipient)
      addresses.present? && !undeliverable?(addresses)
    end

    # Missing/invalid lookup is no address so preview and snapshot match (send never sees them).
    def addresses_for(recipient)
      Array(RecordingStudioNotificationsEmail.config.recipients.resolve(recipient))
    rescue ArgumentError
      []
    end

    def undeliverable?(addresses)
      Array(addresses).any? { |address| RecordingStudioNotificationsEmail::Suppression.suppressed?(address) }
    rescue ArgumentError
      true
    end

    def row_for(recording, recipient)
      now = Time.current
      {
        recording_id: recording.id,
        root_recording_id: recording.root_recording_id,
        recipient_type: recipient.class.polymorphic_name,
        recipient_id: recipient.id,
        status: "pending",
        created_at: now,
        updated_at: now
      }
    end

    def recipients
      RecordingStudioBroadcasts.configuration.recipients
    end

    private_class_method :channel_open?, :preference_on?, :ready_for_channel?, :email_ready?,
                         :addresses_for, :undeliverable?, :row_for, :recipients
  end
end
