# Nearby app | Build status

**Current checkpoint** — P0–P6 implemented; P7 local service verification passed. [CI run 11](https://github.com/Shubrata-Datta/Nearby-Connect/actions/runs/52718313213) passed: 25 Flutter tests, 1 production Flutter-adapter service flow, 67 SQL checks, 3 concurrent scenarios, 15 pgTAP checks, 35 Auth/API/Realtime checks, the complete local email flow, 20 media/Storage checks, 6 pipeline/worker tests and 25 privacy/config review checks. Actual account/file removal and repeat cleanup passed. Three Android emulator smoke tests passed with permission denied; the granted variant and final clean APK are in progress. Physical Android/iPhone capture and two-device checks remain unverified. See [P7 evidence](evidence/P7.md) and [acceptance results](spec/acceptance.csv).

**Next action** — Finish Android artifact/device smoke verification and evidence handoff. Keep incomplete service/device obligations explicit. Obtain owner confirmation before any push to main.

| Phase | Deliverable | Checks | Status | Evidence or blocker |
| --- | --- | --- | --- | --- |
| P0 | Project setup | T01–T02 | Local setup/build verified; configured phone partial | Clean disposable Supabase replay, safe-bootstrap widget/emulator checks; evidence/P7.md |
| P1 | Entry and accounts | T03–T08 | Local services verified; physical OS transitions partial | Real confirmation/recovery/sign-out, account isolation, denied emulator gate; evidence/P7.md |
| P2 | Discovery | T09–T14 | Database and Flutter service flow verified; two-device physical checks pending | Inclusive boundaries, freshness, cancellation, production adapter discovery, foreground cadence regression; evidence/P7.md |
| P3 | Conversations and friendship | T15–T21 | Verified with local services | Consent, separate friendship, concurrency, actual private WebSocket denial/delivery/reconnect and Bangla round-trip; evidence/P7.md |
| P4 | Stories and capture | T22–T27 | Backend/widget checks verified; physical capture incomplete | Audience/expiry/replies verified; emulator secure-window transitions pass; Android phone/iPhone checks unrun; evidence/P7.md |
| P5 | Media | T28–T30 | Local processing/Storage verified | Photo/video processing, sanitized metadata, range/block denial, actual Storage removal and cleanup retry; evidence/P7.md |
| P6 | Safety and deletion | T31–T34 | Local backend/deletion verified; operator/device walkthrough partial | Restricted reports/moderation, limits, GoTrue/Storage removal, old-session denial and idempotent cleanup; evidence/P7.md |
| P7 | Pilot verification | T35–T38 | Final artifact in progress; physical pilot verification incomplete | Green full CI; narrow/large-text widgets; emulator checks; benchmark; evidence/P7.md |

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
