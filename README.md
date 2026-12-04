# Recording Studio Broadcasts

`recording_studio_broadcasts` adds a **Broadcasts** section to Recording Studio Admin. An admin writes a product update, picks who gets it with filters the host app defines, sees how many people it will reach, and sends it now or at a set time.

Each person gets that update on the channels they already use in Recording Studio Notifications. Email includes the full message and a link to read it online. Shorter channels, such as the in-app inbox, show the subject and that link. The link opens the published page for the broadcast. A draft, a scheduled send, or an unpublished broadcast has no public page.

Each broadcast is a Recording under the admin root, so edits and status changes keep Recording Studio history. Sending goes through `recording_studio_notifications`. Channel defaults, each person's preferences, idempotency, and address suppressions apply to every notice.

## Install

These gems are not on RubyGems. Broadcasts 0.10.0 needs Recording Studio 7.8, Notifications 0.25.0, the email channel 0.8.0, and Publishable 1.5.0. Pin them from GitHub in the host `Gemfile`:

```ruby
gem "recording_studio", "~> 7.8", github: "bowerbird-app/RecordingStudio", tag: "v7.8.0"
gem "recording_studio_accessible", "~> 0.58", github: "bowerbird-app/RecordingStudio_accessible", tag: "v0.58.0"
gem "recording_studio_admin", "~> 2.20", github: "bowerbird-app/RecordingStudio_admin", tag: "v2.20.0"
gem "recording_studio_notifications", "~> 0.25", github: "bowerbird-app/RecordingStudio_notifications", tag: "v0.25.0"
gem "recording_studio_notifications_email", "~> 0.8", github: "bowerbird-app/RecordingStudio_notifications_email", tag: "v0.8.0"
gem "recording_studio_attachable", "~> 0.34", github: "bowerbird-app/RecordingStudio_attachable", tag: "v0.34.0"
gem "recording_studio_publishable", "~> 1.5", github: "bowerbird-app/RecordingStudio_publishable", tag: "v1.5.0"
gem "recording_studio_broadcasts", "~> 0.10", github: "bowerbird-app/RecordingStudio_broadcasts", tag: "v0.10.0"
```

Create roots with `RecordingStudio.create_root_recording!(recordable, actor:)`. `root_recording_for` only finds one. The events table needs `root_recording_id` (`bin/rails generate recording_studio:migrations`). Admin 2.16 uses `access_recording_resolver`. Kept recordings are `Recording.kept`.

Install Admin, Notifications, the email channel, and Publishable first, following their READMEs. Publishable's recordable includes Attachable, so install that gem too. Notifications 0.25 keeps the subject and body as translation params. The product-update type defines those keys when it registers. Copy the Notifications migrations and migrate before you send. Notifications 0.25 adds no migration of its own.

```bash
bin/rails recording_studio_notifications:install:migrations
bin/rails db:migrate
```

`20261203010000_replace_notification_text_with_translation_keys` deletes every notification, delivery, and reply. Preference rows stay. `down` is irreversible. A broadcast you already sent keeps `notification_id` on its recipient rows. Those ids no longer match a notification.

Install Publishable and Broadcasts next.

```bash
bin/rails generate recording_studio_publishable:install
bin/rails generate recording_studio_publishable:migrations
bin/rails generate recording_studio_broadcasts:install
bin/rails generate recording_studio_broadcasts:migrations
bin/rails db:migrate
```

The install generator writes `config/initializers/recording_studio_broadcasts.rb`. Add these recordable types if your initializer lists them by hand. Broadcasts registers them after your initializers load:

```ruby
"RecordingStudioBroadcasts::Broadcast",
"RecordingStudioPublishable::Publishable",
"RecordingStudioAttachable::Attachment"
```

If your admin root model lists its sections with `recording_studio_admin_sections`, the generator adds `section :broadcasts` to that block. Admin 2.3 cannot add a section to a host list on its own. If you add the line by hand, it is one line:

```ruby
recording_studio_admin_sections do
  section :root
  section :broadcasts
end
```

Set the sender on the email channel. Broadcasts does not keep its own copy:

```ruby
RecordingStudioNotificationsEmail.configure do |config|
  config.from = "Product updates <updates@example.com>"
end
```

## Configure recipients and filters

```ruby
RecordingStudioBroadcasts.configure do |config|
  config.admin_root_type = "AdminRoot"
  config.recipients(
    relation: -> { User.all }
  )
end

RecordingStudioBroadcasts.register_filter(:registered_after, label: "Joined after", input: :date) do |scope, value|
  scope.where(users: { created_at: Time.zone.parse(value.to_s).. })
end
```

`relation` returns the people a broadcast can reach. Addresses come from the email channel. It uses `recipient.email` by default. If an address lives elsewhere, register that lookup once on the email channel so preview and send agree:

```ruby
RecordingStudioNotificationsEmail.config.recipients.register("User", ->(user) { user.contact_email })
```

Each filter gets the current scope and the admin's value and returns a narrower scope. Filters combine with AND. A blank value skips its filter. Registering the same key again replaces it, so reloading code is safe. A saved broadcast whose filter key is no longer registered matches nobody. It never widens to everyone.

## Send

The Broadcasts screen lists every broadcast. The detail page shows who gets it (Matching, Ready, Left out), the filters, and how sending is going. Ready means at least one of that person's channels would deliver. A missing email address does not leave someone out when another channel, such as the inbox, is on. Turning every channel off for product updates leaves them out. View access can open both pages. Sending, scheduling, cancelling, editing, test sends, and deleting need admin access. Only a draft can be deleted. A sent or cancelled broadcast stays as a record.

The composer warns that a published broadcast is public. The subject, the publish date, and the message are the public page, inside a card on Recording Studio's default layout. Under the card, a link opens notification settings. A visitor who is signed out signs in first. The page opts into Core's default background with `recording_studio_background_image`. Broadcasts does not set a layout or ship its own backdrop. A host can set `RecordingStudioPublishable.configuration.layout`, or `RecordingStudio.configuration.layout` when that is nil. `RecordingStudio.configuration.default_background_image` changes the backdrop.

Once `sent_at` is set, the broadcast is locked. Opening edit redirects to the broadcasts list with an alert. Edit and Delete on the admin resource are hidden and refused. Publishable cannot update that broadcast or run publish, schedule, unpublish, or draft, including SEO and social fields. That refusal is a Recording Studio `around_service` hook on Publishable's Update and Transition services. Publishable's pages, JSON responses, and API return the same refusal. Other services are left alone. Cancel and completing a send still work: those writes are marked as Broadcasts' own Publishable write for that recording. A draft or a scheduled broadcast can still be edited. Direct `update!` or `update_columns`, revising the publishable child, and trash bypass this lock.

Each admin gets one test per broadcast, on the channels they use. The test uses a fixed idempotency key, so asking again sends nothing and the page says so. A draft has no published page yet, so that test has no online link.

The same commands are available in Ruby:

```ruby
RecordingStudioBroadcasts.preview(recording)            # => { matching:, eligible:, excluded: }
RecordingStudioBroadcasts.test_send(recording, actor: user)
RecordingStudioBroadcasts.launch(recording, actor: user)
RecordingStudioBroadcasts.publish_now(recording, actor: user)
RecordingStudioBroadcasts.schedule(recording, at: 1.day.from_now, actor: user)
RecordingStudioBroadcasts.unpublish(recording, actor: user)
RecordingStudioBroadcasts.cancel(recording, actor: user)
```

`schedule` stores the send time as Publishable's `publish_at`. Publishable enqueues `WindowTransitionJob` for that time, and the published event sends the broadcast. A publish time that is already due sends immediately. Unpublishing before that time returns the broadcast to draft and sends nothing. `sent_at` is set when sending starts, so a second publish, a reschedule, or a job from an older clock cannot send twice.

Launch copies the ready audience into a recipients table, then enqueues `DeliverBroadcastJob`. That job calls `RecordingStudioNotifications.notify_fan_out` for the snapshot. Notifications writes the rows in chunks of 1,000 and picks the channels from the product-update defaults plus each person's preferences. The defaults are email and the in-app inbox, and any other channel plugin that is registered when the type is prepared. Broadcasts does not choose channels on the call, and it does not add a way to force email.

One idempotency key per broadcast, `broadcast/<recording id>`, means a retry does not notify the same person again. Someone who turns product updates off on every channel after launch is skipped and counted. A suppressed email address skips email only. Another channel that is still on can still deliver, and that person counts as sent. Cancel marks people who are still waiting as skipped, and later chunks leave them out. A chunk already loaded, up to 1,000 people, can still be notified. The detail page counts Waiting, Sending, Sent, Skipped, and Failed from the snapshot rows. A person is sent when any channel delivers, failed when every channel fails, and skipped as suppressed only when every finished channel was a suppression. A test send is one synchronous notification, with its own idempotency key. The unsubscribe link and `List-Unsubscribe` headers come from the email channel.

The product-update registration owns the title, the short body, and the trigger. `notify` and `notify_fan_out` pass `params` only. Those params are `title`, `body`, `url`, and `online_url`, the same names as the placeholders in `config/locales/en.yml`. The row copies the registered keys at send time. The subject is the `title` param. The inbox and other short channels use `recording_studio_broadcasts.notices.short`, which is the published path. Email uses a delivery payload for `recording_studio_broadcasts.notices.email_body`, which is the full message plus an absolute "View online" link when the app has a URL host. The notification `url` stays a relative path so it passes the Notifications URL check. A subject or body that contains `%{...}` is inserted once. It is not interpolated again. HTML in that text is escaped in the email.

Sending finishes by marking the broadcast sent. The delivery jobs have no current actor, so that write uses the actor stored on the send. The Sent page no longer offers Cancel.

## Development

```bash
bundle install
bundle exec rake test:all
bundle exec rubocop
```

The dummy app in `test/dummy` signs in as `admin@admin.com` / `Password` (admin) or `viewer@example.com` / `Password` (view only).

## License

MIT
