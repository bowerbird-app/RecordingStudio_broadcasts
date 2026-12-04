# frozen_string_literal: true

module RecordingStudioBroadcasts
  class ApplicationController < ActionController::Base
    protect_from_forgery with: :exception

    # Nil uses Publishable's layout, then Core's layout setting, then Core's default.
    recording_studio_layout { RecordingStudioPublishable.configuration.layout }
  end
end
