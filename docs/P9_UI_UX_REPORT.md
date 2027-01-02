# P9 UI/UX redesign and reliability

Date: 2 January 2027. Branch: `codex/p9-ui-ux-redesign`, created from the verified latest P8 commit `adf96c64e4ef471c6c15d1b467666bc57dbdb236`. Starting working tree was clean. **Implementation and verification in progress; this document is a checkpoint, not a completion claim.**

## Scope and implementation

The existing Flutter app, backend adapter, location service, capture authorization controller, Android identity and signing configuration are retained. Supabase/Render services, migrations, RLS, private Storage, Realtime and media validation are unchanged. No production database operation, purchase, deployment or main merge is part of P9.

- Central design tokens implement the requested light/dark palette, Story gradient, typography, inputs, spacing, avatars, empty states and loading skeletons. Light is the fresh-install default; dark/system preferences persist.
- The main navigation is fixed at the bottom: Home, Nearby, Create, Messages, Profile. Account-owned navigation survives background/resume; Android Back closes details before returning a selected tab to Home.
- Home and Nearby use real API results, circular avatars, audience-separated Story collections, voluntary timed visibility and the existing 500 m rules.
- Create has Text/Photo/Video modes, a local preview, Friends default, explicit audience selection and one Share action for upload/processing/publication. Retry identifiers remain stable; an uncertain post stays locked until retry or an idempotent discard resolves it.
- Story viewing is full-screen with progress, previous/next, hold/pause, swipe-down dismissal, video controls and authorized replies. The existing server lease, friendship capture policy, secure-window transitions, expiry and revocation remain authoritative.
- Messages have separate requests, profile avatars, owned/received bubbles, timestamps, a bottom composer, retry state and safety menus. The current inbox API does not expose unread counts, last-message summaries or a total friend count; the app does not invent them or add an N+1 message scan.
- Profile, editing, friends, blocked users and settings are separate surfaces. Both Profile and Settings offer a confirmation-based Log out. Settings include functional appearance, password, recovery, privacy and deletion paths. App-problem reporting explicitly copies a user-authored report for the pilot organizer; it does not claim delivery to an unconfigured support service. Content reports retain the real restricted moderation workflow.

## Gallery bug root cause

`didChangeAppLifecycleState` treated every non-resumed event, including a native gallery activity, as background. This correctly stopped location and obscured private content, but changing the gate stage disposed `HomeShell`, `CreateStory` and `AvatarEditor`. Their selection, audience, client IDs and text were widget-local. After the picker completed, Story selection returned at `!mounted`, and profile selection likewise could no longer update the disposed widget. Resume recreated the shell at Home. There was no Android `retrieveLostData()` handling.

`Drafts` now owns in-memory Story/avatar state above disposable widgets, bound to the authenticated account and stable Auth session identity. Picker intent metadata (account/session, purpose, kind, audience, random request and time) is recorded before opening the native gallery. No Story text, bytes or private file paths are persisted there. Android lost results are accepted only for a matching account/session and an intent under one hour old; otherwise the result is drained and discarded. Logout/account changes clear private state, and stale picker callbacks cannot restore it. A recovered selection never publishes automatically.

Background transitions still clear rendered private data, stop collection, pause server presence and unsubscribe. Resume still checks location permission, device location and server account status. If access is lost during an upload, publication waits for a valid foreground retry. Profile-picture selection uses the same ownership/recovery path.

## Logout

Logout immediately clears navigation, private drafts and message retry state, stops location, cancels visibility, unsubscribes and calls Supabase sign-out. The adapter attempts global sign-out and clears the local session even if the network fails. A controller barrier prevents a stale SDK session from reopening private screens after failed logout. Minimal pending presence-cancellation metadata remains for a future authenticated cleanup retry; no private draft/content is retained. Unreachable presence expires under the existing freshness rule. Deletion remains separate and requires secure reauthentication.

## Verification checkpoint

- Existing Flutter suite initially had five UI failures caused by changed copy, icon-only send controls and old unbounded scroll test containers. Updated the tests to exercise the new controls with real bounded screen layouts; privacy/consent assertions remain.
- The new draft suite initially exposed eight fixture failures: `XFile.fromData` ignores `name` on native platforms. Corrected the synthetic adapter to provide `path` as specified by the installed library. All **15 draft/lifecycle/logout tests then passed**.
- The 30 existing Flutter tests passed in the preceding combined run; a fresh combined run and additional light/dark/accessibility/navigation tests are pending.
- Emulator screenshots, real native gallery return/recreation, current backend regressions, configured v2 release APK and feature-branch CI are pending. No physical P9 device result is claimed.

## References

Installed dependencies remain pinned. [Image picker Android lost-data guidance](https://pub.dev/packages/image_picker), [Flutter lifecycle semantics](https://api.flutter.dev/flutter/dart-ui/AppLifecycleState.html), [Supabase Dart sign-out](https://supabase.com/docs/reference/dart/auth-signout). The Supabase changelog was reviewed before session changes; no relevant new breaking change required infrastructure modification.

## Current automated results

| Command | Actual result |
| --- | --- |
| `dart format lib test integration_test test_driver` in `mobile` | 40 files checked, zero changes |
| `flutter analyze --no-pub` in `mobile` | No issues found |
| `flutter test --concurrency=1 --no-pub` in `mobile` | 52 passed, zero failed |
| `npm.cmd test` with FFmpeg/FFprobe paths | 15 passed, zero failed/skipped |
| `npm.cmd run audit:privacy` | 30 static checks passed |
| Staging API script with ignored staging environment | 46 Auth/API/private Realtime checks passed |
| Staging media script `--hosted-processor` with ignored staging environment | 95 checks passed; hosted processing, privacy, simulated expiry and cleanup |
| `npm.cmd run test:staging:flutter` | One production adapter/controller flow passed, including token rotation |

Sanitized rerun results are in `evidence/P9-api.json`, `evidence/P9-media-hosted.json` and `evidence/P9-flutter-hosted.json`. Historical P8 evidence was restored byte-for-byte after each existing script ran. The first hosted media attempt failed its health assertion before creating accounts. A later separate request returned HTTP 200/ready and the complete media rerun passed. The precise cause of the transient response was not established.

The new UI suite initially missed an off-screen registration-link tap at 800 × 600; the test now scrolls to the control. All 52 tests subsequently passed. Two new lint findings were corrected before clean analysis. No test was skipped and no assertion was suppressed.

SMTP delivery and native email links remain unverified because no sender is configured. Follow [the existing staging email setup](CLOUD_SETUP.md#email-setup); enter credentials directly in Supabase, never in the repository or chat.
