# Nearby-Connect staging

Only the linked **Nearby-Connect-Staging** project in Singapore is authorized. Its ref is `egipltbwzuxlfkbajwlj`. Do not reset it, run local fixture/benchmark scripts against it, apply seeds or touch another project. Use `npm.cmd` and `npx.cmd` in PowerShell. Main requires the owner's confirmation.

P8 implementation and test results are in [P8 evidence](../evidence/P8.md). Local development remains documented separately in [LOCAL_SETUP.md](LOCAL_SETUP.md).

## Manual access needed

1. Realtime is configured and tested: the owner saved **Realtime ON / Allow public access OFF** in this project's dashboard. Actual WebSocket tests accepted the owner's private channel and rejected public and other-account joins. Keep this setting disabled.
2. A container host is required for the existing FFmpeg/FFprobe media service. Supabase Edge Functions cannot replace the bounded native transcoder. Render Free is an option for private staging: HTTPS, an ephemeral filesystem and idle sleep are acceptable for temporary jobs, with retry after wake-up. No service has been purchased or created there.
3. Hosted email needs an approved SMTP sender for invitations beyond the Supabase organization team. Built-in delivery is restricted and rate limited. Never paste SMTP credentials into chat or commit them; configure the project's Auth SMTP dashboard directly.

The database, private Storage, Auth/RPC/Realtime, Edge media reads and scheduled cleanup/deletion are hosted. FFmpeg uploads need the Render step below. A configured APK alone does not establish working media hosting or physical screenshot behavior.

## Manual Render setup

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

The APK already points at the stable Supabase Edge media endpoint. Setting the processor URL needs no APK rebuild. An idle Free Render service sleeps after 15 minutes and can take about a minute to wake. The app preserves upload retries; retry after wake-up. Do not add keep-alive traffic to evade platform limits. Free compute may need testing with larger allowed videos. No Render service was created by this agent because the owner chose manual setup. [Render Free limits](https://render.com/docs/free), [Docker support](https://render.com/docs/docker).

## Email setup

In this staging project's **Authentication → Email / SMTP**, configure an approved sender and its SMTP credentials. Keep credentials in the dashboard. Do not change the project or buy a plan as part of these steps. Built-in Supabase email is restricted to organization team recipients and rate limited; arbitrary invited tester delivery needs custom SMTP. [Official SMTP guide](https://supabase.com/docs/guides/auth/auth-smtp).

The attempted template update was rejected by the platform's free/default-provider entitlement. The committed staging config therefore leaves hosted templates unchanged. Once custom SMTP is configured, use the confirmation/recovery HTML under `supabase/templates/` to display `{{ .Token }}`; otherwise use the provider's verification/recovery links. Hosted OTP length is eight, and the app accepts it. The callback is `com.nearby.pilot://auth`, registered in Android/iOS and allowlisted in hosted Auth. Delivery and native email-link handling still require an actual mailbox/phone check.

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

The staging test scripts create unique synthetic accounts, use normal user RPCs and remove their own accounts through the hosted worker. Ignored `.local/staging-test-*.json` ledgers support diagnosing an interrupted run. They do not reset schemas, alter clocks, import local fixtures or write to another project. Never pass staging credentials to native/local fixture scripts.

The worker is deployed as `nearby-worker`; `pg_cron` calls it every minute using a short-lived HMAC proof and single-use nonce. The signing secret stays in Vault and Edge secrets. Older pg_net queue grants cannot be revoked by `postgres`; the queue therefore contains no long-lived credential. Application roles cannot execute its private signing function. Replaying a proof is rejected. `nearby-presence-cleanup` separately clears stale points and expired text each minute. [Scheduling functions](https://supabase.com/docs/guides/functions/schedule-functions), [platform queue constraint](https://supabase.com/kb/troubleshooting/database-roles-can-read-request-headers-queued-by-pg_net-ad6357).

## APK and two-phone checks

The configured APK is **`artifacts/nearby-staging-release.apk`**, 55,227,478 bytes (52.7 MiB), built from source `e6c864022b54b2101e3a8c225d6f4331d1bc0976`. SHA-256: `8c13c4381f3f82b682d58b221770281b722de083bc2791c8a1dbe5e33e31c30b`. Provenance, manifest, secret scan and observed installation are recorded in [`P8-artifact.json`](../evidence/P8-artifact.json). It stays on this workstation, ignored by Git; cloning the repository does not download the APK. Android 7.0/API 24 or newer is required; ARM64, ARMv7 and x86_64 are included. Build the ordinary app entry, never an integration-test APK:

```powershell
cd mobile
flutter build apk --release -t lib/main.dart --dart-define-from-file=staging.json
```

This private test build uses the existing development signing certificate and application ID. It is not a store release. Release Android transport uses HTTPS; debug-only local HTTP exceptions are not included.

The APK installed on the Android 16/API 36.1 emulator. UI automation observed the denied-location gate, Android's foreground permission dialog, authenticated Invisible Home, signed-in restart, automatic token renewal retaining a draft, Friends-only text Story publication/read and sign-out/signed-out restart. The private window retained `FLAG_SECURE`; the owner's own Story permitted capture and exiting restored protection. Local Auth/media ports were closed and ADB forwarding was empty. The temporary native test account and Story were removed. The constrained emulator had system-service ANRs and clock lag; these observations do not establish phone performance, physical screenshot behavior or operation on two phones while the laptop is off.

Two confirmed synthetic phone accounts **have already been created**. Open ignored `.local/staging-phone-accounts.json` in your editor for account A/B credentials. Complete the profile/guidelines in the app, use no real private content and delete the accounts after testing. This permits immediate synthetic testing before SMTP is ready. The one-time creation command is `node --env-file=.local/staging.env scripts/create-staging-phone-accounts.mjs`; it refuses to overwrite the existing credentials, so do not rerun it for these accounts.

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
| Text, photo and short video Stories; Friends default, Nearby requires current visibility | Not run — media upload requires Render |
| Actual screenshots: stranger/pending/chat-only/friend/former friend; rapid transitions and app previews | Not run |
| Block/report, saved media range denied; confirm restricted operator workflow | Not run |
| Leave a Story for 24 hours; old reference and media unavailable after expiry | Not run |
| With location denied, Help → secure reauthentication → delete account; verify removal | Not run |
| Put laptop to sleep; use separate phone Internet connections and repeat chat/media/reconnect | Not run |

Physical two-phone, OEM screenshot, battery/network measurements and iPhone/Xcode remain owner/device checks. iPhone cannot promise ordinary screenshot prevention. Before real participants, assign the safety contact/operator and confirm policy/retention/age decisions in the operations document.

## Potential recurring costs and limits

No paid plan or purchase was made. Supabase Free currently includes a 500 MB database, 1 GB Storage and 5 GB uncached egress; inactivity can pause the project. Media/Edge/Realtime usage and the minute worker consume quotas. A chosen SMTP provider may have its own limits or charges. Render Free has sleep, compute-hour, build-minute and bandwidth limits; paid continuous compute would require separate authorization. Check the dashboards before increasing usage. [Supabase pricing](https://supabase.com/pricing), [Render Free](https://render.com/docs/free).

The advisor reports leaked-password checking disabled; Supabase reserves that feature for Pro and above. No upgrade was purchased. Minimum length, recent-auth checks, session revocation and rate limits remain enforced. [Password security](https://supabase.com/docs/guides/auth/password-security).
