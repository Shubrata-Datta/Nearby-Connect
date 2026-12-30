# Nearby app | Build status

**Current checkpoint** — P0–P6 implemented; P7 verification in progress. Latest checks: 23 Flutter tests, 67 SQL checks on both native and actual Supabase databases, 3 concurrent scenarios, 6 media/worker tests, 15 actual Supabase pgTAP checks and 25 privacy/config review checks passed. The HTTP/WebSocket/email/Storage and production Flutter-adapter suites are being repaired and rerun in disposable local CI services. Physical Android/iPhone capture and two-device checks remain unverified. See [P7 evidence](evidence/P7.md) and [acceptance results](spec/acceptance.csv) for observed coverage and failures.

**Next action** — Finish Android artifact/device smoke verification and evidence handoff. Keep incomplete service/device obligations explicit. Obtain owner confirmation before any push to main.

| Phase | Deliverable | Checks | Status | Evidence or blocker |
| --- | --- | --- | --- | --- |
| P0 | Project setup | T01–T02 | Implemented; partially verified | evidence/P0.md; 2 Flutter tests pass; T02 blocked: Docker missing |
| P1 | Entry and accounts | T03–T08 | Implemented; partially verified | evidence/P1.md; 13 Flutter tests pass; Auth and OS integration blocked |
| P2 | Discovery | T09–T14 | Implemented; partially verified | evidence/P2.md; 15 Flutter tests pass; PostGIS and two-device checks pending |
| P3 | Conversations and friendship | T15–T21 | Implemented; SQL verified, transport partial | evidence/P3.md; 29 native DB checks, Flutter 15 tests; websocket and two-device checks unrun |
| P4 | Stories and capture | T22–T27 | Implemented; SQL and adapter tests pass, devices unverified | evidence/P4.md; 17 Flutter and 29 native SQL checks; Android/iPhone capture unrun |
| P5 | Media | T28–T30 | Implemented; pipeline and SQL verified, Storage integration blocked | evidence/P5.md; 4 media tests, 31 native SQL checks; full local Storage requires Docker |
| P6 | Safety and deletion | T31–T34 | Implemented; SQL and worker verified, live services partial | evidence/P6.md; 63 SQL, 17 Flutter, 5 media/worker tests pass; full GoTrue/Storage integration blocked |
| P7 | Pilot verification | T35–T38 | In progress; device verification incomplete | evidence/P7.md; APK compiled, 10,000-account spatial benchmark recorded; service suite/emulator verification in progress |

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
