# Changelog

## [Unreleased]

## [0.10.0]

### Changed

- Requires Notifications `>= 0.25.0`, `< 1.0`. Notifications Email stays `>= 0.8.0`, `< 1.0`. That gem already allows Notifications below 1.0, and 0.25.0 does not change the channel adapter contract.
- Development and dummy pins move Notifications to `~> 0.25` (`v0.25.0`). The email pin stays `v0.8.0`.
- Product updates register `title_key`, `body_key`, `trigger_key`, `params`, and `sample_params`. The params are `title`, `body`, `url`, and `online_url`. `notify` and `notify_fan_out` no longer pass `title_key` or `body_key`. The row copies those keys from the type.
- The short body key is always `recording_studio_broadcasts.notices.short`. A send with no public page still stores that key, so the inbox line is "View online:" with an empty path. Email still omits the link when there is no path.
- The English trigger is "Sent when an admin sends a broadcast."

### Upgrade notes

- Pin Notifications to tag `v0.25.0`. Keep Notifications Email on `v0.8.0` unless a host already moved past it.
- Drain queued notify and fan-out jobs before deploying. A queued job that still includes `title_key` raises. A job that is already in flight sends the newly registered copy.
- There is no Broadcasts migration and no new Notifications migration. The audience, the recipient scope `recording_studio_broadcasts.snapshot`, channel choice, and the idempotency key `broadcast/<recording id>` stay as they are.
- Compare [v0.9.0...v0.10.0](https://github.com/bowerbird-app/RecordingStudio_broadcasts/compare/v0.9.0...v0.10.0).

## [0.9.0]

### Changed

- A broadcast goes out on the channels each person already uses. Product updates default to email and the in-app inbox. Channel plugins that are registered when the type is prepared are available too, and stay off until that person turns them on. Broadcasts no longer passes `channels: [:email]` or `inbox: false`.
- A published broadcast has a public page with the subject, the publish date, and the message in a card. Under the card is a link to notification settings. The page uses Recording Studio's default layout, `recording_studio/default_layout`, and opts into its default background with `recording_studio_background_image`. Broadcasts registers the public renderer without a layout, so `RecordingStudioPublishable.configuration.layout` and `RecordingStudio.configuration.layout` still apply. `RecordingStudio.configuration.default_background_image` changes the backdrop. Every notice links to the page. Email includes the full message and a "View online" link. Shorter channels show the subject and the link. Drafts, scheduled sends, and unpublished broadcasts have no public page.
- The composer says a published broadcast is public.
- A finished send moves to Sent. Completing it uses the actor who started the send, because the delivery job has no current actor.

### Security

- The development Gemfile and the dummy app pin Rack `3.2.9`. `3.2.8` matches [GHSA-58mf-c3jj-277p](https://github.com/rack/rack/security/advisories/GHSA-58mf-c3jj-277p), [GHSA-frgv-948x-h96g](https://github.com/rack/rack/security/advisories/GHSA-frgv-948x-h96g), and [GHSA-r243-pfwh-7rpx](https://github.com/rack/rack/security/advisories/GHSA-r243-pfwh-7rpx).

### Upgrade notes

- There is no Broadcasts migration. The idempotency key stays `broadcast/<recording id>`.
- The gemspec does not depend on Rack. In the host Gemfile.lock, move `rack` to `3.2.9` or newer on the `3.2` line.
- People who only turned email off will now also get the inbox, unless they turn that off too. Someone who turned every channel off still gets nothing.
- A host that assumed every recipient got email, and only email, should re-read the audience counts. Ready now means at least one channel would deliver.
- Compare [v0.8.0...v0.9.0](https://github.com/bowerbird-app/RecordingStudio_broadcasts/compare/v0.8.0...v0.9.0).

## [0.7.1]

### Security

- The development Gemfile and the dummy app pin Puma `8.1.4`. `8.1.0` matches [GHSA-4v6q-hvv7-49h9](https://github.com/puma/puma/security/advisories/GHSA-4v6q-hvv7-49h9) and [GHSA-rhww-p99c-hgj9](https://github.com/puma/puma/security/advisories/GHSA-rhww-p99c-hgj9). `8.1.3` also fixes [GHSA-r3wq-wqc8-m4pv](https://github.com/puma/puma/security/advisories/GHSA-r3wq-wqc8-m4pv), [GHSA-rhp6-mwcq-4p4c](https://github.com/puma/puma/security/advisories/GHSA-rhp6-mwcq-4p4c), [GHSA-9v95-fm6g-2gj5](https://github.com/puma/puma/security/advisories/GHSA-9v95-fm6g-2gj5), [GHSA-w67v-xw8r-x55m](https://github.com/puma/puma/security/advisories/GHSA-w67v-xw8r-x55m), and [GHSA-7q89-p6pc-544r](https://github.com/puma/puma/security/advisories/GHSA-7q89-p6pc-544r). `8.1.4` is the current patch on that line.
- The dummy lock moves `net-ssh` from `7.3.8` to `7.3.10`. Kamal requires `~> 7.3`. `7.3.10` covers [GHSA-hjwv-j52r-xcg7](https://github.com/net-ssh/net-ssh/security/advisories/GHSA-hjwv-j52r-xcg7) and [GHSA-qcf4-j55x-72hv](https://github.com/net-ssh/net-ssh/security/advisories/GHSA-qcf4-j55x-72hv).
- Both lockfiles move `websocket-driver` from `0.8.2` to `0.9.2`, and `websocket-extensions` from `0.1.5` to `0.3.0` because `0.9.2` requires it. Versions from `0.9.0` fix [GHSA-pf93-24xc-xgxc](https://github.com/faye/websocket-driver-ruby/security/advisories/GHSA-pf93-24xc-xgxc).
- The dummy lock moves Brakeman from `8.1.0` to `8.1.1`. `test/dummy/bin/brakeman` passes `--ensure-latest`, so the older lock exits 5 before the scan. Brakeman 8.1.1 then reports [CVE-2026-132825](https://www.ruby-lang.org/en/news/2026/11/18/multiple-vulnerabilities-in-regexp-and-string/) because `.ruby-version` was `3.3.6`. Both `.ruby-version` files are now `3.3.14`. The scan reports no warnings.

### Upgrade notes

- There is no Broadcasts migration. The gemspec does not depend on Puma, net-ssh, or websocket-driver.
- Change a copied `gem "puma", "8.1.0"` pin to `"8.1.4"`.
- In the host Gemfile.lock, move `net-ssh` to `7.3.10` on the `7.3` line and `websocket-driver` to `0.9.2`.
- Compare [v0.7.0...v0.7.1](https://github.com/bowerbird-app/RecordingStudio_broadcasts/compare/v0.7.0...v0.7.1).

## [0.8.0]

### Changed

- Requires Notifications `>= 0.23.0`, `< 1.0` and Notifications Email `>= 0.8.0`, `< 1.0`. The Recording Studio floor is `>= 7.1`, `< 8.0`, because those releases require it. Publishable stays `>= 1.0.0`.
- Development and dummy pins move Notifications to `~> 0.23` (`v0.23.0`) and Notifications Email to `~> 0.8` (`v0.8.0`). The other GitHub pins stay on the 0.7.0 set, including Recording Studio `v7.8.0`. Puma `8.1.4`, net-ssh `7.3.10`, websocket-driver `0.9.2`, and Ruby `3.3.14` stay from 0.7.1.
- Product updates register with `label_key` and `description_key`. `notify` and `notify_fan_out` pass `title_key`, `body_key`, and `params`. The subject and body are stored as params and rendered from `config/locales/en.yml` when the email is built.
- The dummy app installs Notifications migrations `add_inbox_indexes_to_recording_studio_notifications_notifications` and `replace_notification_text_with_translation_keys` with `recording_studio_notifications:install:migrations`. The translation-key migration is Notifications `20261203010000_replace_notification_text_with_translation_keys`. The installer stamps a new time on the copy.

### Upgrade notes

- Pin Notifications to tag `v0.23.0` and Notifications Email to tag `v0.8.0`. Recording Studio must be `>= 7.1` and `< 8.0`. A host already on `v7.8.0` can stay there.
- Run `bin/rails recording_studio_notifications:install:migrations`, then `bin/rails db:migrate`. Migration `20261203010000_replace_notification_text_with_translation_keys` deletes every notification, delivery, and reply. Preference rows stay. `down` raises `ActiveRecord::IrreversibleMigration`.
- A sent broadcast keeps `notification_id` on its recipient rows. After this migration those ids do not match a notification row.
- There is no Broadcasts migration. Audience filters, opt-outs, suppressions, and the idempotency key `broadcast/<recording id>` are unchanged.
- Compare [v0.7.1...v0.8.0](https://github.com/bowerbird-app/RecordingStudio_broadcasts/compare/v0.7.1...v0.8.0).

## [0.7.0]

### Changed

- The gemspec cap on FlatPack is `< 1.0`. The floor stays `>= 0.1.376`, so a host on FlatPack 0.1.x still resolves and FlatPack 0.2 resolves.
- Development and dummy pins are FlatPack `~> 0.2` (`v0.2.0`), Recording Studio `~> 7.8` (`v7.8.0`), Accessible `~> 0.58` (`v0.58.0`), Admin `~> 2.20` (`v2.20.0`), Attachable `~> 0.34` (`v0.34.0`), Notifications `~> 0.21` (`v0.21.0`), Notifications Email `~> 0.7` (`v0.7.0`), Publishable `~> 1.5` (`v1.5.0`), Root Switchable `~> 0.17` (`v0.17.0`), Trashable `~> 1.3` (`v1.3.0`), Cache `~> 0.8` (`v0.8.0`), Icons `~> 0.5` (`v0.5.0`), Logs `~> 0.9` (`v0.9.0`), Metrics `~> 0.10` (`v0.10.0`), Moveable `~> 6.1` (`v6.1.0`), and API `~> 1.21` (`v1.21.2`).
- Other gemspec ranges are unchanged: Rails `~> 8.1.0`, Recording Studio `>= 7.0`, `< 8.0`, Accessible `>= 0.44.0`, `< 1.0`, Admin `>= 2.16.0`, `< 3.0`, Attachable `>= 0.28.0`, `< 1.0`, Notifications `>= 0.18.0`, `< 1.0`, Notifications Email `>= 0.5.4`, `< 1.0`, and Publishable `>= 1.0.0`.

### Upgrade notes

- Hosts MUST run the Recording Studio 7.4, 7.5 and 7.7 migrations if they have not. This gem does not ship those core migrations.
- flat_pack 0.2.0 is supported; hosts moving to 0.2 must remove the manual `flat_pack/heroicons` importmap pin and any `flat-pack--icon` controller registration.
- Notifications 0.21.0 adds `20261119120000_add_inbound_replies_to_recording_studio_notifications`. API 1.21.2 adds `20261117000024_add_owner_to_recording_studio_api_api_clients` on an existing API clients table. No Broadcasts migration.
- Compare [v0.6.0...v0.7.0](https://github.com/bowerbird-app/RecordingStudio_broadcasts/compare/v0.6.0...v0.7.0).

## [0.6.0]

### Changed

- Requires Publishable `>= 1.0.0`. This is a breaking change. Publishable 1.0.0 removed `RecordingStudioPublishable::Hooks` and `RecordingStudioPublishable.configuration.hooks`.
- The sent-broadcast lock and the external-write listener register on `RecordingStudio.configuration.hooks`. The lock is an `around_service` hook at priority 0, so it wraps hooks at the default priority of 100. It refuses Publishable Update and Transition on a sent broadcast and calls the next hook for every other service. The `after_service` listener returns immediately unless the service is one of those two.
- `install_publish_delivery!` can run again after `RecordingStudio.configuration.hooks.clear!` or a failed boot. A repeat call does not subscribe twice, so one published event still sends once.
- `RecordingStudioPublishable.subscribe` for `:published`, `:unpublished`, and `:revised` is unchanged. `register_public_renderer` is unchanged.
- Development and dummy pins use Publishable `v1.0.0`. Recording Studio stays `v7.0.0` (`>= 7.0`, `< 8.0`).

### Upgrade notes

- Pin `recording_studio_publishable` to tag `v1.0.0` or newer and remove a `< 1.0` cap. Recording Studio stays `>= 7.0`, `< 8.0`. No Broadcasts migration.
- Delete host code that calls `RecordingStudioPublishable.configuration.hooks` or `RecordingStudioPublishable::Hooks`. Register service hooks on `RecordingStudio.configuration.hooks` and filter by service class. Core runs those hooks for every gem.
- Leave `RecordingStudioPublishable.subscribe(:published)`, `:unpublished`, and `:revised` in place.

## [0.5.0]

### Changed

- Requires Recording Studio 7 (`>= 7.0`, `< 8.0`). Sibling floors are open below the next major: Accessible `>= 0.44.0`, Admin `>= 2.16.0` (`< 3.0`), Attachable `>= 0.28.0`, Notifications `>= 0.18.0`, Notifications Email `>= 0.5.4`, and Publishable `>= 0.18.1`. FlatPack is `>= 0.1.376`, `< 0.2`.
- Development and dummy pins are Recording Studio `v7.0.0`, those floors, and the GitHub gems Bundler needs with them: API `v0.24.0`, Moveable `v5.0.0`, Trashable `v0.17.0`, Metrics `v0.9.0`, Cache `v0.6.3`, Icons `v0.2.1`, Logs `v0.8.0`, Root Switchable `v0.16.0`, and FlatPack `v0.1.376`. Puma is `8.1.0`. msgpack stays `>= 1.8.7`.
- Creating a root uses `RecordingStudio.create_root_recording!(recordable, actor:)`. `root_recording_for` only finds an existing root.
- Kept rows use `RecordingStudio::Recording.kept`. The dummy admin config sets `access_recording_resolver` only.

### Upgrade notes

- Pin Recording Studio `v7.0.0` or newer, below 8. Run `bin/rails generate recording_studio:migrations` so `recording_studio_events.root_recording_id` exists. `config.authorize_write` still runs when a root is created, and `root_recording` is nil on that call.
- Calls that created a root by using `root_recording_for` now call `create_root_recording!`. Lookups stay on `root_recording_for` and can return nil.
- Replace `recording_studio_trashable_kept_sql` with `Recording.kept`. Remove `site_admin_recording_resolver`.
- `RecordingStudioNotifications.notify` and `notify_fan_out` take the same arguments Broadcasts already passes. No Broadcasts migration.
- Root Switchable 0.16 refuses the switcher unless the actor has Accessible view on the current root.

## [0.4.0]

### Changed

- Sending enqueues `RecordingStudioNotifications.notify_fan_out` for the `recording_studio_broadcasts.snapshot` recipient scope. Notifications inserts the snapshotted audience in chunks of 1,000 and dedupes on one idempotency key per broadcast (`broadcast/<recording id>`).
- `config.batch_size` is removed. Broadcasts no longer claims recipient rows or calls `notify` once per person.

### Upgrade notes

- Pin `recording_studio_notifications` to `v0.16.0` or newer, below `0.17`, and FlatPack to `v0.1.353` or newer. Notifications 0.16.0 requires that FlatPack. No Broadcasts migration.
- Remove `config.batch_size` from the Broadcasts initializer.
- Cancel still skips snapshot rows that are waiting. Fan-out has no cancel hook, so a chunk already loaded (up to 1,000 people) can still be emailed. Later chunks read the snapshot again and leave cancelled rows out.
- Fan-out does not write `recording_studio_broadcast_recipients`. Broadcasts still records sent, preference skip, suppression skip, and failure on those rows, which is what the detail page counts.
- A test send still uses synchronous `notify` with its own idempotency key, so the page can tell a first test from a repeat.

## [0.3.2]

### Changed

- Deleting a broadcast loads every snapshot with `recordables(all: true)`. Recording Studio 6.12.0 returns 50 by default and pages with `limit:` and `cursor:`. A draft with more than 50 revisions would otherwise leave the older snapshots in `recording_studio_broadcasts`.
- Development and dummy pins, and the dependency floor, are Recording Studio `v6.12.0`.

### Upgrade notes

- Hosts must pin Recording Studio `v6.12.0` or newer. Delete calls `recordables(all: true)`, which that release added.
- Run `bin/rails generate recording_studio:migrations`, then migrate. That installs `root_recording_id` on `recording_studio_events`.
- Set `config.authorize_write` so a present actor may write. Core 6.12 rejects a write when that callback is missing.

## [0.3.1]

### Changed

- Show-page section headings (Who gets it, Delivery, Schedule) use Flatpack `SectionTitle` (`size: :md`) instead of `PageTitle` `variant: :h2`.

## [0.3.0]

### Changed

- Dummy and development pins use FlatPack `v0.1.341`, Admin `v2.9.1`, Root Switchable `v0.11.5`, and Recording Studio `v6.3.0` so `view_component` stays at 4.14 or newer.
- Lockfiles pin rack 3.2.8.
- Send no longer pre-checks notification preferences. `RecordingStudioNotifications.notify` already drops optional email when the preference is off and returns `nil`. Broadcasts treats that as a preference skip. Audience preview still checks the preference so Ready / Left out counts stay honest.
- Audience eligibility resolves addresses through `RecordingStudioNotificationsEmail.config.recipients`, not a second `email` / `name` lookup on Broadcasts.
- Returning a scheduled broadcast to draft after an outside Publishable edit retries only `InvalidTransition`, `RecordInvalid`, and `RecordNotSaved`. Other errors raise.

### Upgrade notes

- Hosts must pin FlatPack `v0.1.341` or newer, Admin `v2.9.1` or newer, Recording Studio `v6.3.0` or newer, Notifications `v0.14.8`, the email channel `v0.5.2`, Attachable `v0.22.0`, and Publishable `v0.13.0`. Admin also needs Logs `v0.7.3`.
- Stop passing `email:` and `name:` to `RecordingStudioBroadcasts.config.recipients`. Pass `relation:` only. If an address is not `#email`, register the same lookup once on the email channel: `RecordingStudioNotificationsEmail.config.recipients.register("User", ->(user) { user.contact_email })`.

## [0.2.2]

### Changed

- Cursor Cloud environment name is `recording-studio-broadcasts`.
- Dummy PostgreSQL databases default to `broadcasts_development`, `broadcasts_test`, and `broadcasts_production`.
- README install pin for this gem matches shipped tag `v0.2.1`.
- GitHub Actions `setup-ruby` steps that read `.ruby-version` now request `3.3`, so ubuntu-latest can install a 3.3 patch that exists on 26.04. Matrix jobs are unchanged.
- Dummy schedule tests and seeds use a time relative to the clock, so a hard-coded send day cannot go stale.

## [0.2.1]

### Added

- Once a broadcast has been sent, Publishable writes that would change the send clock are refused. Edit redirects to the broadcasts list. Edit and Delete stay hidden on the admin resource. Cancel and completing a send still run.

## [0.2.0]

### Added

- A broadcast's send time is Recording Studio Publishable's `publish_at` (git tag `v0.9.1`). Scheduling stores that time. Publishable's `WindowTransitionJob` sends when it is due. Publishing with no future time sends immediately, the same as Send now. `sent_at` is set when sending starts, so a reschedule, a late job, or unpublishing before the time cannot send twice.
- Once `sent_at` is set, Publishable update and transition writes are refused (pages, JSON, and API). Edit redirects to the broadcasts list. Edit and Delete are hidden on the admin resource. Cancel and completing a send still run.
- The broadcast show page and the broadcasts table show that time and a Scheduled or Sent state with Flatpack components.
- Unpublish returns a scheduled broadcast to draft and does not send it.

### Changed

- The dummy asset path serves `application.css`, so engine layouts that link it no longer 500.
- The dummy app installs Recording Studio Accessible's access-request migrations, including `recording_studio_access_request_intents`.
- The broadcasts screen subtitle stays "Product updates sent by email". An empty list uses Admin's normal empty table.
- Show-page actions use Flatpack buttons that wrap: Send now stands alone, the other actions are the same button shape, and Delete is a separate danger button. Details stack as a key/value list on a narrow screen, with Flatpack's own one-pixel list divider between rows. The status badge sits beside the same page title the index uses. The message field uses Flatpack's control radius. The dummy's rounded theme keeps a textarea at the default radius, so the message is not a pill.
- A published event sends only when Publishable's window job fires (`source` `scheduled`), the broadcast is still scheduled, and the job's `publish_at` still matches `scheduled_at`. Publishing a draft through Publishable does not send, and Send now enqueues delivery once. When that clock no longer matches, the broadcast returns to draft instead of staying scheduled. Scheduling a broadcast that is already live keeps it scheduled. `launch` raises `ArgumentError` when no actor is given.
- Broadcasts owns the send time. An outside Publishable edit of a scheduled broadcast (the time moved, published now, or unpublished) returns it to draft, records that editor, and cancels the pending send. The show page says who changed it, or "the system" when there is no actor. The broadcast does not follow the new time. Publishable's write and that draft are not one transaction. If the draft fails, it is logged and the retry is enqueued after the host transaction commits, with the editor's id and type. The job retries five times and discards an invalid transition. A live unpublish or revise still returns a scheduled broadcast to draft.
- A host that mounts Publishable serves `/published/:uuid/:slug` for a sent broadcast as an empty page. The broadcast stays published so the send is not withdrawn.
- Scheduling stores who scheduled it. The send re-checks that person can still send. Cancel also unpublishes the Publishable record. Schedule and unpublish each write the publishable clock and the broadcast status in one transaction. An unpublish or revise of a live Publishable record returns a scheduled broadcast to draft.
- Notifications is pinned to `v0.11.0` and Flatpack to `v0.1.254` (`flat_pack ~> 0.1.254`). Admin is pinned to tag `v2.4.0` (the merge of RecordingStudio_admin #31).

## [0.1.0]

### Added

- Broadcasts section, screen, and detail pages in Recording Studio Admin, built with Flatpack components.
- `RecordingStudioBroadcasts::Broadcast` recordable with draft, scheduled, sending, completed, and cancelled statuses, changed through `revise`.
- Host-registered audience filters combined with AND, plus `preview` counts for matching, eligible, and excluded people.
- `launch`, `schedule`, `cancel`, and `test_send` commands. Sending snapshots the audience into `recording_studio_broadcast_recipients` and delivers in batches through `recording_studio_notifications` email. Unsubscribe links and `List-Unsubscribe` headers come from `recording_studio_notifications_email` 0.3.15.
- Install generator for the initializer and the admin section key, and a migrations generator.

[Unreleased]: https://github.com/bowerbird-app/RecordingStudio_broadcasts/compare/v0.10.0...HEAD
[0.10.0]: https://github.com/bowerbird-app/RecordingStudio_broadcasts/compare/v0.9.0...v0.10.0
[0.9.0]: https://github.com/bowerbird-app/RecordingStudio_broadcasts/compare/v0.8.0...v0.9.0
[0.8.0]: https://github.com/bowerbird-app/RecordingStudio_broadcasts/compare/v0.7.1...v0.8.0
[0.7.1]: https://github.com/bowerbird-app/RecordingStudio_broadcasts/compare/v0.7.0...v0.7.1
[0.7.0]: https://github.com/bowerbird-app/RecordingStudio_broadcasts/compare/v0.6.0...v0.7.0
