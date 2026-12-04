# frozen_string_literal: true

module RecordingStudioBroadcasts
  # The product-update notice. Notifications chooses the channels. This only
  # supplies the copy, the published link, and the email body.
  module Notice
    MAIL_TEMPLATE = "recording_studio_broadcasts/broadcast_mailer/notification"
    REGISTERED_COPY = {
      title_key: NOTICE_TITLE_KEY,
      body_key: NOTICE_SHORT_KEY,
      trigger_key: NOTICE_TRIGGER_KEY,
      params: %i[title body url online_url].freeze,
      sample_params: {
        title: "What's new this month",
        body: "Search is faster, and the inbox is quieter.",
        url: "/published/example/whats-new",
        online_url: "https://example.com/published/example/whats-new"
      }.freeze
    }.freeze

    module_function

    def register!
      registered = RecordingStudioNotifications.channels.keys
      defaults = %i[email in_app].select { |name| registered.include?(name) }
      RecordingStudioNotifications.register_notification_type(
        NOTIFICATION_TYPE, **type_options(defaults, (registered + defaults).uniq)
      )
      RecordingStudioNotifications.register_delivery_payload_resolver(NOTIFICATION_TYPE) do |notification:, delivery:|
        payload_for(notification, delivery)
      end
    end

    def attributes(broadcast, recording)
      path = published_path(recording)
      {
        params: {
          title: broadcast.subject,
          body: broadcast.body.to_s,
          url: path.to_s,
          online_url: absolute_url(path).to_s
        },
        url: path
      }
    end

    def payload_for(notification, delivery)
      body = email_channel?(delivery) ? email_message(notification) : notification.body
      { title: notification.title, body: body, url: notification.url }
    end

    def type_options(defaults, available)
      options = base_options(defaults, available)
      return options unless available.include?(:email)

      options.merge(channel_options: { email: { individual_mailer: MAIL_TEMPLATE } })
    end

    def base_options(defaults, available)
      {
        label_key: NOTICE_LABEL_KEY,
        description_key: NOTICE_DESCRIPTION_KEY,
        **REGISTERED_COPY,
        default_channels: defaults,
        available_channels: available,
        required_channels: [],
        required_cadence: :individual,
        scope: :global
      }
    end

    def email_channel?(delivery)
      delivery&.channel.to_s == "email"
    end

    def published_path(recording)
      child = recording.publishable_child_recording
      publishable = child&.recordable
      return if child.nil? || publishable.nil?

      RecordingStudioPublishable::Routing.path_for(
        publishable_recording: child, publishable: publishable, parent_recordable_type: Broadcast.name
      )
    end

    def email_message(notification)
      message = notification.params.to_h["body"].to_s
      link = absolute_url(notification.url)
      return message if link.blank?

      I18n.t(NOTICE_EMAIL_BODY_KEY, body: message, online_url: link)
    end

    def absolute_url(path)
      return if path.blank?

      options = Rails.application.routes.default_url_options.to_h.symbolize_keys
      host = options[:host].to_s
      return path if host.blank?

      "#{scheme(options)}://#{authority(options, host)}#{path}"
    end

    def scheme(options)
      options[:protocol].presence || "http"
    end

    def authority(options, host)
      port = options[:port]
      return host if port.blank?

      "#{host}:#{port}"
    end
    private_class_method :type_options, :base_options, :email_channel?, :published_path,
                         :email_message, :absolute_url, :scheme, :authority
  end
end
