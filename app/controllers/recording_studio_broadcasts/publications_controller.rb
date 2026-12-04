# frozen_string_literal: true

module RecordingStudioBroadcasts
  # Publishable calls show while it prepares the public page. The published
  # controller renders the template. This action does not render on its own.
  class PublicationsController < ApplicationController
    def show
      @broadcast
    end
  end
end
