# frozen_string_literal: true

require "test_helper"
require "recording_studio_notifications/test_helpers"

class NotificationContractTest < ActiveSupport::TestCase
  include RecordingStudioNotifications::TestHelpers

  test "registered notification types resolve in English" do
    assert_notification_types_valid(locales: [:en])
  end
end
