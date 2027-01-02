# Nearby app | Build status

**P9 checkpoint — 3 January 2027:** UI redesign and gallery/logout repairs are implemented on `codex/p9-ui-ux-redesign`, based on latest P8 `adf96c6`. Runtime `6e30433` adds bounded media retries: at most three 90-second HTTP attempts, five-/ten-second waits, accessible processing/wake-up feedback, stable IDs and account/foreground checks. Render returned HTTP 200/ready; no service recreation/configuration change occurred. **75 Flutter tests**, clean analysis/45-file format check, **15 Node tests**, **31 static privacy checks**, **46 hosted Auth/API/Realtime checks**, **95 hosted media checks**, **one production Flutter hosted controller flow** and **one production Flutter photo/video uploader flow** passed. All ten requested Android screenshots were captured and individually reviewed; the normal release additionally passed native gallery/audience/preview, text/photo/video/avatar publication, playback, owner deletion and logout/restart checks, with **25 independent checks of native-created posts**. See [P9 report](docs/P9_UI_UX_REPORT.md), [evidence ledger](evidence/P9.md) and [screenshots](evidence/P9-visual.json).

**Current P9 APK:** [`artifacts/nearby-staging-v2.apk`](artifacts/nearby-staging-v2.apk), source `6e30433`, version `0.2.0+2`, 56,755,386 bytes, SHA-256 `58f308d2acdc7e839d1eee441c49abad7b72a3d790d72195da74eb7eb58022eb`. Normal configured HTTPS staging release; same app ID/development certificate, all three ABIs and 383-entry credential/fixture scan verified. Installed as an update on Android 16 and opened the signed-out login screen; current-build smoke passed. The old P8 APK remains unchanged. [Exact artifact evidence](evidence/P9-artifact.json).

**P9 CI:** [Run 25](https://github.com/Shubrata-Datta/Nearby-Connect/actions/runs/53341854866) passed on exact runtime `6e30433`: Flutter 75, Node host/container 15 each, privacy 31, SQL 67, concurrency 3, pgTAP 15, API 35, local email, media/Storage 20 and production local adapter. Main remains `cde6a63`; all ten migrations and original 46 acceptance requirements are preserved. No purchase, main push/merge or Play publication occurred.

**Acceptance:** 42 Pass, 14 Partial, 2 Not run across 58 cases; P9 is 9 Pass / 3 Partial.

**Still partial:** SMTP delivery/native email links, physical two-phone/laptop-off testing, OEM/iOS capture, actual OS process-death recovery, an actual 24-hour wait, maximum-size/concurrency and device-performance measurements. Transient Render 502 responses resolved and hosted uploads passed; their cause and actual cold-start latency were not established. [Email setup](docs/CLOUD_SETUP.md#email-setup) and the [physical checklist](docs/P9_UI_UX_REPORT.md#physical-device-handoff-checklist) give the remaining manual steps. All newly created automated/native fixtures were removed through the normal worker; exact native Auth/profile/Story/location/media counts are zero. The missing first phone fixture was replaced under explicit owner authorization on 3 January. Both saved accounts now pass password sign-in, confirmed-email and authenticated bootstrap checks; the second account and its credential record are unchanged. The replacement needs profile/guidelines completion in the app. The ignored local file was backed up and updated atomically; verification sessions were signed out locally. See [phone-account repair evidence](evidence/P9-phone-accounts.json). [Cleanup audit](evidence/P9-cleanup.json).

The P8/P0–P7 sections below preserve historical evidence; use the P9 artifact and report above for the current UI.

**P8 checkpoint — 31 December 2026.** Only linked **Nearby-Connect-Staging**, Singapore (`egipltbwzuxlfkbajwlj`), was modified. All seven original migrations plus three additive P8 migrations were reviewed, dry-run and applied; ten local/remote history versions match. Hosted verification passed **46 Auth/API/Realtime checks**, confirmation/recovery/password/logout checks using synthetic admin-generated codes, **1 production Flutter-adapter flow**, catalog/security/scheduled-worker assertions and **95 fully hosted media checks** (Render processing; hosted Storage, Edge reads and cleanup), plus **90 hybrid regression checks**. Full Node suite: **15 passed, 0 skipped**, including two CI-output privacy regressions; Flutter: **30 passed**, analysis clean; fresh native replay: ten migrations, **67 SQL checks, 3 concurrent scenarios and the 52-avatar cleanup regression passed**. [CI run 21](https://github.com/Shubrata-Datta/Nearby-Connect/actions/runs/52833201502) passed the full disposable-service suite, including real encoding inside the media image, token-refresh regressions and credential-free CLI startup logging. Work stays on `codex/p8-cloud-staging`; main and local configuration preserved.

**Configured APK:** [`artifacts/nearby-staging-release.apk`](artifacts/nearby-staging-release.apk), 52.7 MiB, source `e6c8640`. Signature/manifest and all 383 archive entries checked; no server or worker credential included. Installed on Android 16/API 36.1 emulator: location gate/system permission, hosted sign-in, Invisible Home, authenticated restart, automatic token renewal retaining a draft, Friends text Story publish/read, owner-view capture/restoration and sign-out/restart observed with no local Auth/media listener or ADB forwarding. Temporary native account/content removed; only two intended phone fixtures retained. See [artifact identity, checksum and device limits](evidence/P8-artifact.json).

**Render follow-up — 31 December 2026:** The owner created `https://nearby-connect-staging-media.onrender.com`. Health returned HTTP 200/ready, and the guarded configuration script set `NEARBY_PROCESSOR_URL` only for the linked staging project. **95 fully hosted media checks passed**, including actual JPEG/video transcoding, GPS metadata removal, AAC retention, private original/thumbnail/range reads, invalid-file rejection, block/expiry denial and physical Storage removal. The separate hybrid regression passed **90 checks**. Local FFmpeg only generated/inspected fixtures in the hosted run. No runtime code, migration or APK change was required. See [hosted media evidence](evidence/P8-media-hosted.json).

**P8 still incomplete:** Custom SMTP/actual email delivery, native email links and physical two-phone checks remain pending. The owner has no SMTP provider configured; [email setup](docs/CLOUD_SETUP.md#email-setup) now gives a private-test Gmail option and provider/domain alternatives. Simulated expiry used one strictly scoped synthetic Story; actual 24-hour passage, maximum-size uploads and cold-start behavior remain unmeasured. A paid-only leaked-password advisor warning remains documented; no purchase was made. See [P8 evidence](evidence/P8.md). P0–P7 checkpoint below is historical local evidence.

| P8 slice | Status | Observed evidence / remaining work |
| --- | --- | --- |
| P8.1 Audit | Complete | Clean starting tree; implementation/reports reviewed; exact linked identity and empty remote schema verified |
| P8.2 Cloud database | Verified | Ten migrations match, 21 private RLS tables, PostGIS/index/trigger/grant/bucket checks, scheduled cleanup and signed worker |
| P8.3 Auth/Realtime | Partial | Core Auth and 46 API/Realtime checks pass; actual SMTP delivery and native email links unverified |
| P8.4 Media/services | Verified by hosted integration | Render configured; 95 hosted checks pass across processing, privacy, simulated expiry and deletion; larger inputs/cold-start/physical UI still need measurement |
| P8.5 Flutter connection | Verified in service test and native basic flow | Ignored staging config, exact HTTPS endpoint guards, production adapter and release emulator sign-in/restart pass; no server key in mobile |
| P8.6 Verification | Partial | Automated hosted processor checks pass; actual email and physical-device scenarios open |
| P8.7 Standalone APK | Artifact verified; physical testing partial | Configured normal release APK installed; native hosted sign-in and restart observed; two physical phones unavailable |
| P8.8 Report | Recorded and checked | Status, 46 acceptance rows, setup/Render/SMTP/costs, native/artifact identity and exact code CI results recorded; P8 remains partial for external/physical obligations |

**P8 next action:** Configure an approved SMTP sender and complete the documented email and two-phone/laptop-off checklist. Install the existing staging APK; its stable Edge endpoint now routes uploads to Render without rebuilding. Two synthetic account credentials are already in ignored `.local/staging-phone-accounts.json`. Main requires owner confirmation.

**Current checkpoint** — P0–P6 implemented; available P7 local verification complete. [CI run 13](https://github.com/Shubrata-Datta/Nearby-Connect/actions/runs/52721919350) passed: 26 Flutter tests, 1 production Flutter-adapter service flow, 67 SQL checks, 3 concurrent scenarios, 15 pgTAP checks, 35 Auth/API/Realtime checks, the complete local email flow, 20 media/Storage checks, 6 pipeline/worker tests and 25 privacy/config review checks. Android 16 emulator checks passed 3/3 with permission denied and 3/3 granted. The final clean app APK installed and displayed its safe setup screen. Acceptance: **28 Pass, 8 Partial, 2 Not run**. P7 physical pilot verification remains incomplete; this is not yet a real-pilot-ready build. See [P7 evidence](evidence/P7.md) and [acceptance results](spec/acceptance.csv).

**Historical P0–P7 next action** — Set up Docker/local services for a configured native-phone walkthrough, then complete physical Android/iPhone capture, two-device/network/restart and phone performance checks. Confirm operator/safety/policy decisions before real participants. Obtain owner confirmation before any push to main.

**Run/build** — [Local setup](docs/LOCAL_SETUP.md) documents services, synthetic accounts and configuration. From `mobile`, use `flutter run --dart-define-from-file=local.json`. The locally built `artifacts/nearby-local-debug.apk` is an unconfigured debug app: it displays **Local setup needed** until rebuilt with real local service settings. Build identity, checksum and device installation evidence are in [artifact.json](evidence/artifact.json). The APK stays local and is ignored by Git.

| Phase | Deliverable | Checks | Status | Evidence or blocker |
| --- | --- | --- | --- | --- |
| P0 | Project setup | T01–T02 | Local setup/build verified; configured phone partial | Clean disposable Supabase replay, safe-bootstrap widget/emulator checks; evidence/P7.md |
| P1 | Entry and accounts | T03–T08 | Local services verified; physical OS transitions partial | Real confirmation/recovery/sign-out, account isolation, denied/granted emulator gates; evidence/P7.md |
| P2 | Discovery | T09–T14 | Database and Flutter service flow verified; two-device physical checks pending | Inclusive boundaries, freshness, cancellation, production adapter discovery, foreground cadence regression; evidence/P7.md |
| P3 | Conversations and friendship | T15–T21 | Verified with local services | Consent, separate friendship, concurrency, actual private WebSocket denial/delivery/reconnect and Bangla round-trip; evidence/P7.md |
| P4 | Stories and capture | T22–T27 | Backend/widget checks verified; physical capture incomplete | Audience/expiry/replies verified; emulator secure-window transitions pass; Android phone/iPhone checks unrun; evidence/P7.md |
| P5 | Media | T28–T30 | Local processing/Storage verified | Photo/video processing, sanitized metadata, range/block denial, actual Storage removal and cleanup retry; evidence/P7.md |
| P6 | Safety and deletion | T31–T34 | Local backend/deletion verified; operator/device walkthrough partial | Restricted reports/moderation, limits, GoTrue/Storage removal, old-session denial and idempotent cleanup; evidence/P7.md |
| P7 | Pilot verification | T35–T38 | Local artifact/checks complete; physical pilot verification incomplete | Green full CI, clean APK installed/booted, narrow/large-text widgets, emulator checks and benchmark; evidence/P7.md |

## Decisions still open before public release

- Permanent name, application identifiers, distribution platforms and pilot audience.
- Location policy for store distribution and iPhone capture limitations.
- Staff ownership, safety contact, policy pages, retention, real services and costs.

No launch subscription. No public release or paid services are authorized by the starter.

## Session record template

Copy this section for each session. Keep the latest checkpoint and next action at the top.

- Date, phase and requirements covered
- Environment, branch or snapshot, dependency versions and devices
- Files and migrations changed
- Actual commands, check IDs, counts and evidence paths
- Open failures, checks not run and why
- Decisions and remaining risks
- How to run the current build
- Exact next task
