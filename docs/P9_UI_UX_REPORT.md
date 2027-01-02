# P9 UI/UX redesign and reliability

Updated 3 January 2027. Branch: `codex/p9-ui-ux-redesign`, based on latest P8 `adf96c64e4ef471c6c15d1b467666bc57dbdb236`. The initial working tree was clean. P9 implementation is available for private staging tests; the physical-device and external-email obligations below remain open.

## Implemented behavior

- Central requested light/dark palette, Story gradient, typography, spacing, avatars, skeletons and accessible states. Light is the fresh-install default; Light/Dark/System persist. English/Bangla and large-text layouts have widget coverage.
- Fixed Home, Nearby, Create, Messages and Profile tabs; account-owned routes/drafts survive background/resume. Android Back closes details before returning to Home. Share and Profile Log out are visible above the navigation bar on the tested compact screen.
- Home has separate Friends/Nearby Story circles and owner selection; Nearby uses real eligible profiles, bios/interests, refresh and empty/loading states. Existing mandatory location entry, automatic foreground refresh, 500 m server rule, temporary visibility and Invisible mode remain intact.
- Create offers Text/Photo/Video, local preview, Friends default, explicit audience, one Share action, processing feedback, manual retry and idempotent discard. Story/avatar selection survives the native gallery without publishing automatically.
- Full-screen Story progress, previous/next, hold/pause, swipe dismissal, video controls, authorized replies, safety actions and owner deletion. Existing server leases, audience checks, friendship-only capture, expiry and revocation remain authoritative.
- Messages separates Requests/Chats, with profile avatars, sent/received bubbles, timestamps, bottom composer, retries and block/report actions. The API does not expose unread counts, last-message summaries or total friend counts; the UI displays no invented activity or totals.
- Separate Profile, Edit, Friends, own Stories and Settings. Both Profile and Settings have Cancel/confirm Log out. Settings include functional account, privacy, appearance, safety and deletion paths. App-problem reporting copies a user-authored report for the organizer and does not claim delivery; content reports retain real backend moderation.
- Separate login, registration, verification and recovery screens with password visibility controls. Hosted verified-email requirements remain enabled.

The existing Flutter architecture, Android identity/signing, Supabase/Render services, local development setup, migrations, RLS, private Storage and Realtime are retained. No service was recreated or reconfigured for this follow-up. No production database modification, purchase, Play publication or main push/merge occurred.

Changed areas: `mobile/lib/app/` (shell/gates/controller/design/appearance), `mobile/lib/core/` (backend/drafts/uploader), `mobile/lib/features/` (account, discovery, profile, stories, messages and safety), Flutter unit/widget/service/native visual tests, `scripts/test-staging-flutter-media.mjs`, P9 branch CI and repository reports/evidence. Dependencies remain pinned; Flutter 3.50.4 / Dart 3.14.4.

## Gallery root cause and repair

Every non-resumed lifecycle event, including the native picker activity, correctly obscured private content and stopped location, but it also disposed the shell and its widget-owned file/audience/text state. Picker callbacks then returned at `!mounted`; resume recreated Home. Android lost-data retrieval was absent.

`Drafts` now holds Story/avatar state above disposable widgets and binds it to the account and stable Auth session. It persists only a short-lived picker intent (owner/session, purpose/kind/audience, random request and time), without Story text, media bytes or file paths. Android results require a matching account/session and an intent under one hour old. Expired/mismatched results are drained and discarded. Logout/account switching and stale callbacks cannot restore another account's draft. Recovered selections never auto-publish.

Background still covers private screens, stops collection/presence and unsubscribes. Resume still checks permission, device location and account status. Publication after a background/permission interruption requires a valid foreground retry. Actual Android photo/video/avatar picker return was observed; full OS process death was not achieved in this emulator and remains unverified.

## Bounded media retries

The final uploader retries only connection errors, timeouts and HTTP 502/503/504. Each complete HTTP attempt, including response-body draining, is capped at 90 seconds and closes its connection. At most three attempts run, separated by five and ten seconds. Before every resend, the draft checks the current account/foreground gate and queries `begin_media` with the original client ID; a completed asset is reused. Publication identifiers and audience remain unchanged.

Create and avatar editing show upload/processing feedback and a live-region waiting message explaining that the service may be waking up, including the attempt count. On exhaustion, the file/draft remains available for manual retry. Authentication, authorization, validation and rate-limit errors are not automatically retried. No health polling or keep-alive traffic was added to the app and no Render configuration changed. Real cold-start latency is unmeasured; transient 502 responses followed by 200/ready were observed, without establishing their cause.

## Logout

Logout immediately clears private drafts, messages and navigation, stops location, cancels visibility, unsubscribes and signs out. The backend attempts global sign-out and clears the local session in `finally`; the controller blocks stale SDK-session resurrection if cleanup is offline. Pending presence-cancellation metadata contains no private draft and the existing freshness rule ages out unreachable presence. Account deletion remains a separate, reauthenticated operation.

## Actual verification

| Command/check | Observed result |
| --- | --- |
| `dart format --output=none --set-exit-if-changed lib test integration_test service_test test_driver` | 45 files checked, zero changes |
| `flutter analyze --no-pub` | No issues |
| `flutter test --concurrency=1 --no-pub` | 75 passed, zero failures/skips |
| New retry tests | 22 passed: HTTP classification, header/body timeouts, connection cleanup, maximum attempts, stable IDs, ready-after-timeout, background/account changes and non-retryable errors |
| `npm.cmd test` with local FFmpeg/FFprobe paths | 15 passed, zero failures/skips; real encoding/probe tests |
| `npm.cmd run audit:privacy` | 31 static checks passed |
| Guarded hosted API/private Realtime | 46 checks passed |
| `npm.cmd run test:staging:media:hosted` | 95 checks passed, rerun 3 January; actual Render photo/video processing, metadata removal, AAC retention, private originals/thumbnails/ranges, wrong/anonymous access, block, synthetic expiry and physical object deletion |
| Production Flutter hosted adapter/controller | One flow passed, including token refresh, discovery and consent |
| `npm.cmd run test:staging:flutter:media` | One real production draft/uploader flow passed for photo and video; private reads, ranges and ready retry checked |
| Native release posts checked independently | 25 checks passed: three real UI-created text/photo/video Stories, owner/private reads, range, canonical formats/duration and deletion |
| Android visual integration | All ten requested screens captured and individually reviewed, 480 x 800 Android 16 emulator; scenario passed |
| Feature-branch CI | [Run 25](https://github.com/Shubrata-Datta/Nearby-Connect/actions/runs/53341854866) passed on runtime `6e30433`: 75 Flutter, Node host/container 15 each, privacy 31, SQL 67, concurrency 3, pgTAP 15, API 35, local email, media/Storage 20 and production local adapter |
| Final normal configured release APK | Built from runtime `6e30433`, 56,755,386 bytes, signature/manifest/383-entry scan passed; installed as an update and signed-out login smoke passed |

Evidence: `evidence/P9-api.json`, `P9-media-hosted.json`, `P9-flutter-hosted.json`, `P9-flutter-media.json`, `P9-native-media.json`, `P9-native.json`, `P9-visual.json`, `P9-ci.json` and `P9-artifact.json`. Original P8 evidence is preserved. Temporary accounts created by automated tests are removed through the normal hosted deletion worker; the final scoped cleanup audit is recorded separately.

Earlier failed checks were corrected and rerun: widget expectations/layouts changed with the UI; a native `XFile.fromData` fixture needed `path`; native keyboard dismissal replaced a test-only text-input API; compact-screen preview height and logout placement were improved after screenshot review. A new retry-test lint was fixed before clean analysis. The first native/release mode-switch build failed because `--no-pub` retained integration-test plugin registration; the normal build with dependency resolution regenerated the correct registration. No assertion was suppressed and no test is counted as passed before execution.

## Android review and native results

Screenshots `evidence/P9/01-login.png` through `10-settings.png` cover login, registration, Home, Nearby, Create, Story viewer, inbox, conversation, Profile and Settings. These ten use an explicitly synthetic backend for deterministic layout review and do not establish hosted feature operation. The normal release excludes this fixture code. `11-native-owner-photo.png` and `12-native-owner-video.png` show owned synthetic content from the actual hosted normal release.

On the normal release, observed: mandatory location gate and system While using permission; hosted login and Invisible Home; text Story publication; native Android gallery photo/video return to Create with audience/preview preserved across Home/task return; no automatic post; explicit photo/video sharing through Render; avatar gallery/edit/save without an extra Story; owned photo/video rendering and video play control; owner video deletion; Profile logout Cancel; Settings logout confirmation; Back and force-stop/relaunch staying signed out. No local media/Auth service or USB forwarding is needed. Test-created ADB forward/reverse rules were removed.

The emulator is Android 16/API 36.1 x86_64, 480 x 800 at density 160. SwiftShader and a Skia launch override were used because host graphics produced corrupt text with the alternative renderer; production renderer defaults were retained. Native process-recreation attempts retained the same PID, so actual process-death recovery is not claimed. Its temporary developer setting was restored. The final bounded-retry build was installed separately and displayed login with an obscured password field and no ADB mappings; the cold-boot System UI ANR was dismissed with Wait. No physical phone, iOS, OEM screenshot, real SMTP, 24-hour wait, maximum-size upload, battery or laptop-off performance result is claimed.

Current acceptance: **42 Pass, 14 Partial, 2 Not run** across 58 cases; P9 contributes 9 Pass and 3 Partial. Original 46 requirement IDs/text remain preserved.

## Artifact, external setup and costs

Install the normal configured `artifacts/nearby-staging-v2.apk` as an update. The old `artifacts/nearby-staging-release.apk` remains unchanged. Exact source, checksum, signature, manifest, ABI, credential scan and installation results are in `evidence/P9-artifact.json`. The application ID is `com.nearby.pilot.nearby`, version `0.2.0+2`; it retains the existing development signing certificate for private testing.

SMTP is still unconfigured. Follow [email setup](CLOUD_SETUP.md#email-setup), entering SMTP credentials directly in this staging project's dashboard. Current official [Supabase SMTP guidance](https://supabase.com/docs/guides/auth/auth-smtp) restricts default delivery to team addresses; actual receipt and native links require a mailbox test. A dedicated Gmail App Password requires eligible 2-Step Verification; see [Google's requirements](https://support.google.com/accounts/answer/185833?hl=en). No credentials should be sent through chat.

The current service uses Render Free and hosted Supabase staging. No paid service or subscription was added. Quotas, storage/egress, paid compute or an optional SMTP provider can create future costs if the owner changes plans/usage; consult dashboard usage before doing so. [Render's documented idle behavior](https://render.com/docs/free) explains the free service sleep/wake limitation. No paid uptime guarantee is implied.

Phone-account follow-up, 3 January: the owner authorized replacement of the missing first fixture. Exactly one verified synthetic account was created in the verified staging project. Both saved accounts authenticated successfully and passed bootstrap; the second account/credential record is unchanged. The ignored file was backed up and atomically updated. Complete the replacement profile/guidelines on first login. See `evidence/P9-phone-accounts.json`; the earlier cleanup audit preserves the historical missing-account observation.

## Physical-device handoff checklist

Use `artifacts/nearby-staging-v2.apk` after checking the checksum in `evidence/P9-artifact.json`. Transfer it privately, open it on Android, allow installation from the chosen file-transfer application, and install as an update to the existing staging app. Keep the prior APK as backup. The application ID and existing test signing certificate are retained. Enable foreground precise location and device location; a new session starts Invisible. Saved synthetic account records are in ignored `.local/staging-phone-accounts.json`; both accounts authenticated after replacement of the missing first fixture. Complete the replacement profile/guidelines on first login. Never upload or copy these credentials into reports.

On two Android phones using ordinary internet, with the laptop off and no USB:

1. Sign in as separate synthetic accounts. Verify the mandatory permission/device-location gate, then Invisible by default. Open Nearby; choose a visibility duration, refresh and verify eligible discovery without precise positions. Check Go Invisible and background removal/freshness behavior.
2. Send a chat request. Verify the recipient can accept/decline, and that a composer appears only after acceptance. Send English/Bangla messages, interrupt the network, reconnect and retry once. Separately request/accept friendship.
3. In Create, choose Nearby or Friends, then select a photo/video from the native gallery. Return to Create with the same audience and preview, background/resume, rotate where supported, and confirm no automatic post. Cancel another selection and retain the existing draft. Share once, observe progress and read the Story from the correct audience.
4. Retry a failed upload/post after reconnect; check exactly one Story. Test invalid and oversized files without relaxing validation. Check profile-photo selection/resume/save and removal.
5. Open text/photo/video Stories. Check next/previous/hold/swipe/controls, authorized replies, owner deletion, friend screenshots and stranger protection. Chat-only/pending friends must remain restricted; unfriend/block and re-open. iPhone screenshot limitations require separate physical iOS testing.
6. From Profile and Settings, cancel then confirm Log out. Verify presence stops, private drafts disappear, Back cannot reopen the app, and restart stays logged out. Repeat offline, then sign in as a different account and check no old draft appears.
7. Check light/dark/system persistence, keyboard behavior, TalkBack, larger text and Bangla on each physical screen size. Verify automatic Story expiry after an actual 24 hours; the automated hosted test uses scoped synthetic expiry instead of waiting.
8. Use only a disposable additional account to exercise secure account deletion. Verify account/content removal through the existing worker. Configure SMTP before testing real registration/recovery delivery and native email links as documented in `CLOUD_SETUP.md`.

These are pending physical checks, not observed results. The emulator shares this laptop, so it cannot prove laptop-off operation, physical battery use, phone gallery variants, screenshots on OEM devices or iOS behavior. No performance numbers are inferred from this constrained emulator.
