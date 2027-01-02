# Nearby-Connect staging

Only the linked **Nearby-Connect-Staging** project in Singapore is authorized. Its ref is `egipltbwzuxlfkbajwlj`. Do not reset it, run local fixture/benchmark scripts against it, apply seeds or touch another project. Use `npm.cmd` and `npx.cmd` in PowerShell. Main requires the owner's confirmation.

P8 implementation and test results are in [P8 evidence](../evidence/P8.md). Local development remains documented separately in [LOCAL_SETUP.md](LOCAL_SETUP.md).

**P9 update, 3 January 2027:** Use [`artifacts/nearby-staging-v2.apk`](../artifacts/nearby-staging-v2.apk) for the redesigned UI, gallery repair and bounded media retries. Check its exact source/checksum and installation evidence in [`P9-artifact.json`](../evidence/P9-artifact.json), and see the [P9 report and physical checklist](P9_UI_UX_REPORT.md). The earlier APK remains as backup. The Render service and cloud configuration are unchanged. A fresh hosted run passed 95 media checks; the production Flutter uploader also passed hosted photo/video sharing and private-access tests.

## Manual access needed

1. Realtime is configured and tested: the owner saved **Realtime ON / Allow public access OFF** in this project's dashboard. Actual WebSocket tests accepted the owner's private channel and rejected public and other-account joins. Keep this setting disabled.
2. The owner created the Render service at **https://nearby-connect-staging-media.onrender.com**. Health and **95 fully hosted media checks passed on 31 December 2026**. Supabase Edge Functions delegate native FFmpeg/FFprobe work to this service; private reads and scheduled cleanup remain on Supabase. No service was purchased by this agent.
3. Hosted email needs an approved SMTP sender for invitations beyond the Supabase organization team. Built-in delivery is restricted and rate limited. Never paste SMTP credentials into chat or commit them; configure the project's Auth SMTP dashboard directly.

The database, private Storage, Auth/RPC/Realtime, photo/video processing, Edge reads and scheduled cleanup/deletion are hosted. The existing APK needs no update for this connection. Physical screenshot behavior and laptop-off operation still need the two-phone walkthrough.

## Manual Render setup

**Current deployment is configured and tested.** The following is a reference for rebuilding that same staging service, not a request to create another one. The guarded configuration command already succeeded with `https://nearby-connect-staging-media.onrender.com`; it changes only this project's processor secret.

The repository includes `render.yaml` for a single **Free web service**. It creates no database, disk or paid background worker. You can use a Blueprint, or set these values through **New → Web Service → Public Git Repository**:

| Field | Value |
| --- | --- |
| Repository | `https://github.com/Shubrata-Datta/Nearby-Connect` |
| Branch | `codex/p8-cloud-staging` — keep main untouched |
| Name | `nearby-connect-staging-media` |
| Region | Singapore |
| Runtime / language | Docker |
| Dockerfile path | `./deploy/media/Dockerfile` |
| Docker build context | `.` |
| Instance plan | **Free** |
| Health check path | `/healthz` |
| Auto deploy | Off / manual |

1. Open ignored `.local/staging.env` **in your editor**. Copy its four settings (`NEARBY_ENV`, `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY`, `SUPABASE_SERVICE_ROLE_KEY`) into the Render service's Environment screen. The last variable accepts the staging server secret key despite its legacy name. Never copy these values into chat, Flutter, Git or a Docker build argument.
2. Deploy the service. Render builds the container; Docker is not needed on your laptop. The container runs as a non-root user, verifies FFmpeg/FFprobe at startup and uses temporary files only. Supabase Storage holds persistent media.
3. Open the assigned `https://…onrender.com/healthz`. It must return `{"service":"nearby-media","ready":true}`. This proves startup, not an upload.
4. From this project in PowerShell, run `node scripts/configure-staging-processor.mjs https://YOUR-SERVICE.onrender.com`. It verifies the linked staging project and health response, then sets only `NEARBY_PROCESSOR_URL` in that project's Edge secrets.
5. With local FFmpeg/FFprobe paths set to generate tiny synthetic test inputs, run `npm.cmd run test:staging:media:hosted`. This uses the hosted processor, Edge reads, Storage and deletion worker. Only a passing run establishes hosted uploads. The existing hybrid test uses local processing and is explicitly labelled that way.

The APK points at the stable Supabase Edge media endpoint. Setting the processor URL needs no APK rebuild. An idle Free Render service sleeps after 15 minutes and can take about a minute to wake. The P9 APK makes at most three upload attempts for transient connection/timeout/502/503/504 failures, each capped at 90 seconds, with five- and ten-second waits. It displays upload, processing and wake-up/retry feedback. Stable IDs and ready-state checks avoid duplicate publication; authentication, access, validation and rate-limit errors do not automatically retry. An exhausted draft remains available for manual retry. Do not add keep-alive traffic to evade platform limits. Real cold-start duration, maximum-size inputs and sustained concurrency remain unmeasured. [Render Free limits](https://render.com/docs/free), [Docker support](https://render.com/docs/docker).

## Email setup

**Not configured:** the owner confirmed there is no email provider yet. For a small private test, a dedicated Gmail mailbox with an available App Password is one option without buying a domain. For a larger pilot, use an SMTP provider and an already owned, verified sender/domain. Do not purchase a domain or plan for these steps.

1. For the Gmail option, enable **2-Step Verification**, then create an [App Password](https://myaccount.google.com/apppasswords) named `Nearby staging SMTP`. Some organization/security configurations do not offer App Passwords; use an approved SMTP provider if unavailable. Never use your ordinary Google password. [Google account requirements](https://support.google.com/accounts/answer/185833?hl=en).
2. Open **Nearby-Connect-Staging** (`egipltbwzuxlfkbajwlj`) → **Authentication → Email / SMTP settings** and enable custom SMTP. Enter these values directly in the dashboard:

   | Setting | Private-test Gmail value |
   | --- | --- |
   | Sender name | `Nearby staging` |
   | Sender email | Your dedicated Gmail address |
   | SMTP host | `smtp.gmail.com` |
   | Port | `587` (STARTTLS) |
   | Username | The same full Gmail address |
   | Password | The generated App Password |

   Keep credentials out of chat, Git, `.local/staging.env`, Render and the APK. Supabase alone sends Auth email. [Google SMTP settings](https://developers.google.com/workspace/gmail/imap/imap-smtp).
3. For a transactional provider instead, verify its permitted sender/domain, including its required DNS records, then use its SMTP host/port/username/password in the same fields. Stay within an available free plan. Disable email link tracking, which can alter one-use Auth links.
4. Save. Review **Authentication → Rate Limits**: the default provider is team-recipient-only and currently limited to two emails/hour. Custom SMTP permits a configured email limit; start low, such as ten/hour, within your provider allowance. Preserve verified-email requirements and the existing callback. [Supabase SMTP](https://supabase.com/docs/guides/auth/auth-smtp), [rate limits](https://supabase.com/docs/guides/auth/rate-limits).
5. On the APK, use **Create account** with a mailbox you control; check inbox/spam, complete confirmation and sign in. Then sign out, use **Recover account**, open the new recovery link or enter its code in **Recovery email code → Verify email code**, then choose **Save new password** and sign in again. Confirm the old password fails. Record receipt times and any error codes; never share codes or full private email URLs. These actual delivery/native-link checks are still **not run**. The existing confirmed phone fixtures allow other testing first.

The attempted template update was rejected by the platform's free/default-provider entitlement. The committed staging config therefore leaves hosted templates unchanged. After saving custom SMTP, open **Authentication → Email Templates → Confirm signup / Reset password**, copy the matching HTML from `supabase/templates/confirmation.html` and `supabase/templates/recovery.html`, then save each template. They display `{{ .Token }}` for the app's code entry; they do not contain a clickable verification link. Hosted OTP length is eight, and the app accepts it. If retaining the default link templates instead, the callback is `com.nearby.pilot://auth`, registered in Android/iOS and allowlisted in hosted Auth. Delivery and native email-link handling still require an actual mailbox/phone check.

Auth core was tested with isolated admin-generated signup/recovery codes, password updates, login/logout and immediate old-session denial. This does **not** prove email delivery. A public signup using an `example.invalid` fixture was rejected as `email_address_invalid`; no real recipient was contacted.

## Configuration and verification commands

`npm.cmd run staging:prepare` verifies name, ref, Singapore and health, then writes ignored `mobile/staging.json`, `.local/staging.env` and `.local/staging-cli/`. No privileged key is included in mobile configuration or printed. The normal `supabase/config.jsonc`, local `.env.local` and `mobile/local.json` are preserved. Staging builds require the exact verified HTTPS Supabase and Edge media endpoints and reject emulator/loopback/other-project addresses.

Do not run `supabase config push` from the root against staging: the root config intentionally contains local URLs. Use the isolated config prepared by the script and preview its diff first:

```powershell
npx.cmd supabase config diff --workdir .local/staging-cli --remote=egipltbwzuxlfkbajwlj
# After reviewing the exact diff:
npx.cmd supabase config push --workdir .local/staging-cli --remote=egipltbwzuxlfkbajwlj --yes
npm.cmd run staging:catalog
npm.cmd run test:staging:auth
npm.cmd run test:staging:api
npm.cmd run test:staging:flutter
```

The staging scripts create unique synthetic accounts, use normal user RPCs and remove their accounts through the hosted worker. Ignored `.local/staging-test-*.json` ledgers support interrupted-run diagnosis. The media expiry test additionally backdates **one newly created owned synthetic Story**, guarded by this run's account/email/asset/Story identifiers and a 15-minute creation window; exactly one row must change. It preserves the 24-hour publication interval. This tests read-time expiry denial without waiting a day. No shared clock, schema, grant, other account or existing content changes. After denial, normal owner discard and the worker verify physical removal; automatic asset aging over 24 hours is not claimed. Never pass staging credentials to native/local fixture scripts.

```powershell
$env:FFMPEG_PATH=(Resolve-Path '.tools/ffmpeg/ffmpeg-9.1-essentials_build/bin/ffmpeg.exe').Path
$env:FFPROBE_PATH=(Resolve-Path '.tools/ffmpeg/ffmpeg-9.1-essentials_build/bin/ffprobe.exe').Path
npm.cmd run test:staging:media:hosted
npm.cmd run test:staging:media:hybrid
```

Hosted mode starts no local gateway: FFmpeg on the workstation only generates/probes synthetic files. Results are written to `evidence/P8-media-hosted.json` and canonical `P8-media.json`. Hybrid mode intentionally processes locally and writes `P8-media-hybrid.json`, preserving the hosted result. A missing processor's fail-closed response remains covered by the Node unit suite.

The worker is deployed as `nearby-worker`; `pg_cron` calls it every minute using a short-lived HMAC proof and single-use nonce. The signing secret stays in Vault and Edge secrets. Older pg_net queue grants cannot be revoked by `postgres`; the queue therefore contains no long-lived credential. Application roles cannot execute its private signing function. Replaying a proof is rejected. `nearby-presence-cleanup` separately clears stale points and expired text each minute. [Scheduling functions](https://supabase.com/docs/guides/functions/schedule-functions), [platform queue constraint](https://supabase.com/kb/troubleshooting/database-roles-can-read-request-headers-queued-by-pg_net-ad6357).

## APK and two-phone checks

The current P9 APK is **`artifacts/nearby-staging-v2.apk`**; [`P9-artifact.json`](../evidence/P9-artifact.json) records its checksum, exact source and verification. The preserved P8 backup is `artifacts/nearby-staging-release.apk`, 55,227,478 bytes (52.7 MiB), source `e6c864022b54b2101e3a8c225d6f4331d1bc0976`, SHA-256 `8c13c4381f3f82b682d58b221770281b722de083bc2791c8a1dbe5e33e31c30b`; its historical evidence is [`P8-artifact.json`](../evidence/P8-artifact.json). Both APKs stay on this workstation, ignored by Git; cloning the repository does not download them. Android 7.0/API 24 or newer is required; ARM64, ARMv7 and x86_64 are included. Build the ordinary app entry, never an integration-test APK:

```powershell
cd mobile
flutter build apk --release -t lib/main.dart --dart-define-from-file=staging.json
```

This private test build uses the existing development signing certificate and application ID. It is not a store release. Release Android transport uses HTTPS; debug-only local HTTP exceptions are not included.

The APK installed on the Android 16/API 36.1 emulator. UI automation observed the denied-location gate, Android's foreground permission dialog, authenticated Invisible Home, signed-in restart, automatic token renewal retaining a draft, Friends-only text Story publication/read and sign-out/signed-out restart. The private window retained `FLAG_SECURE`; the owner's own Story permitted capture and exiting restored protection. Local Auth/media ports were closed and ADB forwarding was empty. The temporary native test account and Story were removed. The constrained emulator had system-service ANRs and clock lag; these observations do not establish phone performance, physical screenshot behavior or operation on two phones while the laptop is off.

Ignored `.local/staging-phone-accounts.json` now contains two verified synthetic accounts that both pass password sign-in and authenticated bootstrap. The owner authorized replacement of the missing first fixture on 3 January; exactly one replacement was created, the working second account/credential record was preserved, and the file was backed up then updated atomically. Complete the replacement profile/guidelines on first login. Verification sessions were signed out locally without signing out other phone sessions. See [repair evidence](../evidence/P9-phone-accounts.json). Do not rerun the one-time account creation script over this file. Use synthetic content and delete test accounts when finished.

Copy the APK to each phone using your own private transfer method. Open it in Files, allow **Install unknown apps** for that source when Android requests it, install, then turn that permission back off. Enable automatic date/time and device location, then grant foreground precise location in Nearby. No USB, Docker, Flutter tooling or laptop server is needed to run the configured app. If Android reports a conflicting signature from an older development build, use a separate test device/profile or remove that old test app after preserving anything you need.

Record phone model, Android version, app hash, network and result for each row:

| Check | Phone A / Phone B observation |
| --- | --- |
| Deny location, reopen/back/chat link; private screens remain gated | Not run |
| Grant foreground precise location and enable device location; reopen without another prompt | Not run |
| Sign in separately, complete guidelines/profiles; both start Invisible | Not run |
| Within about 500 m, choose 15/30/60-minute visibility; reciprocal discovery | Not run |
| Go invisible, background, turn location off/revoke permission; no stale reappearance | Not run |
| Request/accept chat; Unicode send, retry after network loss, restart and reconnect without duplicates | Not run |
| Request/accept friendship separately; unfriend keeps chat and revokes Friends access | Not run |
| Text, photo and short video Stories; Friends default, Nearby requires current visibility | Not run on physical phones; hosted media integration passes |
| Actual screenshots: stranger/pending/chat-only/friend/former friend; rapid transitions and app previews | Not run |
| Block/report, saved media range denied; confirm restricted operator workflow | Not run |
| Leave a Story for 24 hours; old reference and media unavailable after expiry | Not run |
| With location denied, Help → secure reauthentication → delete account; verify removal | Not run |
| Put laptop to sleep; use separate phone Internet connections and repeat chat/media/reconnect | Not run |

Physical two-phone, OEM screenshot, battery/network measurements and iPhone/Xcode remain owner/device checks. iPhone cannot promise ordinary screenshot prevention. Before real participants, assign the safety contact/operator and confirm policy/retention/age decisions in the operations document.

## Potential recurring costs and limits

No paid plan or purchase was made. Supabase Free currently includes a 500 MB database, 1 GB Storage and 5 GB uncached egress; inactivity can pause the project. Media/Edge/Realtime usage and the minute worker consume quotas. A chosen SMTP provider may have its own limits or charges. Render Free has sleep, compute-hour, build-minute and bandwidth limits. With a payment method attached, bandwidth/build overages can incur charges; without one, the documented limits can suspend services or new builds. Review the workspace's usage and available spending controls before increasing testing. Paid continuous compute requires separate authorization. [Supabase pricing](https://supabase.com/pricing), [Render Free](https://render.com/docs/free).

The advisor reports leaked-password checking disabled; Supabase reserves that feature for Pro and above. No upgrade was purchased. Minimum length, recent-auth checks, session revocation and rate limits remain enforced. [Password security](https://supabase.com/docs/guides/auth/password-security).
