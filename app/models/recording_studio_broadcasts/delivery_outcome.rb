# frozen_string_literal: true

module RecordingStudioBroadcasts
  # One recipient can be on several channels. Sent means any channel delivered.
  # Suppressed means every finished channel was a suppression.
  module DeliveryOutcome
    SUPPRESSED_MESSAGE = "email recipient is suppressed"

    module_function

    def for(notification, event = nil)
      states = channel_states(notification, event)
      return in_flight if states.empty? || states.any?(:pending)
      return sent if states.any?(:delivered)
      return suppressed if states.all?(:suppressed)

      failed
    end

    def channel_states(notification, event)
      channel = event&.payload&.[](:channel).to_s
      error = event&.payload&.[](:exception_object)
      notification.deliveries.map { |delivery| state_for(delivery, channel, error, event) }
    end

    def state_for(delivery, channel, error, event)
      return event_state(error) if event && delivery.channel == channel

      delivery_state(delivery)
    end

    def event_state(error)
      return :delivered if error.nil?
      return :suppressed if suppressed_error?(error)

      :failed
    end

    def delivery_state(delivery)
      return :delivered if delivery.delivered?
      return :pending if delivery.pending? || delivery.processing?
      return :suppressed if delivery.error_message == SUPPRESSED_MESSAGE

      :failed
    end

    def suppressed_error?(error)
      error.is_a?(RecordingStudioNotificationsEmail::SuppressedRecipientError) ||
        error.message == SUPPRESSED_MESSAGE
    end

    def in_flight
      { status: "sending", claimed_at: Time.current, skip_reason: nil }
    end

    def sent
      { status: "sent", skip_reason: nil }
    end

    def failed
      { status: "failed", skip_reason: nil }
    end

    def suppressed
      { status: "skipped", skip_reason: "suppressed" }
    end
    private_class_method :channel_states, :state_for, :event_state, :delivery_state,
                         :suppressed_error?, :in_flight, :sent, :failed, :suppressed
  end
end
