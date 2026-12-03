RecordingStudioBroadcasts install complete.

Next steps:

1. Point `config.recipients(relation:)` in config/initializers/recording_studio_broadcasts.rb at the people broadcasts can reach. Register addresses on the email channel when they are not `#email`.
2. Set `config.from` in config/initializers/recording_studio_notifications_email.rb.
3. Copy the Notifications migrations with `bin/rails recording_studio_notifications:install:migrations`. Migration `20261203010000_replace_notification_text_with_translation_keys` deletes every notification, delivery, and reply. Preference rows stay. `down` is irreversible. Recipient rows for broadcasts you already sent keep `notification_id`, and those ids no longer match a notification.
4. Install Publishable and copy its migrations with `bin/rails generate recording_studio_publishable:migrations`. Broadcasts reads the send time from that gem.
5. Copy the Broadcasts migrations with `bin/rails generate recording_studio_broadcasts:migrations`.
6. Apply them with `bin/rails db:migrate`.
7. If your admin root lists its sections, make sure the block includes `section :broadcasts`.
