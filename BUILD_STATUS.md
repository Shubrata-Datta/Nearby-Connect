# Nearby app | Build status

**Current checkpoint** — P0–P6 implemented; available P7 local verification complete. [CI run 13](https://github.com/Shubrata-Datta/Nearby-Connect/actions/runs/52721919350) passed: 26 Flutter tests, 1 production Flutter-adapter service flow, 67 SQL checks, 3 concurrent scenarios, 15 pgTAP checks, 35 Auth/API/Realtime checks, the complete local email flow, 20 media/Storage checks, 6 pipeline/worker tests and 25 privacy/config review checks. Android 16 emulator checks passed 3/3 with permission denied and 3/3 granted. The final clean app APK installed and displayed its safe setup screen. Acceptance: **28 Pass, 8 Partial, 2 Not run**. P7 physical pilot verification remains incomplete; this is not yet a real-pilot-ready build. See [P7 evidence](evidence/P7.md) and [acceptance results](spec/acceptance.csv).

**Next action** — Set up Docker/local services for a configured native-phone walkthrough, then complete physical Android/iPhone capture, two-device/network/restart and phone performance checks. Confirm operator/safety/policy decisions before real participants. Obtain owner confirmation before any push to main.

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
