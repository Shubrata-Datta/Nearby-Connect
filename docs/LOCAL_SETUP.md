# Local development

Use Flutter stable with Android SDK/JDK, Node.js, and Docker Desktop running Linux containers. Run commands from the repository root unless indicated. No remote Supabase project is needed or authorized.

1. `npm ci` installs the pinned local Supabase CLI. `npx supabase --help` shows commands for this version.
2. `npx supabase start` starts the isolated local stack. With CLI 3.8.0, `npx supabase db reset` targets **this disposable local stack by default**. Do not pass `--remote`. The older `--local` switch is no longer accepted by this pinned CLI.
3. Open the local email testing UI at `http://127.0.0.1:54324` to confirm synthetic email accounts and recovery requests. Never send real mail.
4. Copy `mobile/local.example.json` to ignored `mobile/local.json`. Use the local public client key from `npx supabase status`. Never use a service-role or secret key. Android emulator uses `http://10.0.2.2:54321`; Chrome uses `http://127.0.0.1:54321`. A physical phone needs a reachable development computer on a private network and a narrowly configured debug-only transport exception. Phone loopback cannot reach the computer.
5. In `mobile`, run `flutter pub get` then `flutter run --dart-define-from-file=local.json`. Without configuration, the app shows a safe setup screen.
6. Run `powershell -ExecutionPolicy Bypass -File scripts/check.ps1`. Add `-Database` with the local stack running. Device checks need an explicit configured target.

Copy `supabase/functions/.env.example` to ignored `supabase/functions/.env.local`. Fill the local public key, local server key and local database URL from `npx supabase status`; do not copy those values into chat or logs. Set FFmpeg and FFprobe executable paths. `npm run seed:local` creates four fictional accounts, all hidden. Their emails are `mina@example.invalid`, `rafi@example.invalid`, `tuli@example.invalid` and `operator@example.invalid`; the disposable fixture password is `Nearby-Synthetic!2026`. This password is for synthetic local fixtures only. Registration and recovery through the app instead use numeric codes in the local email inbox.

Before opening the app, run `node --env-file=supabase/functions/.env.local scripts/lock-local-realtime.mjs`. CLI 3.8's config schema does not expose the private-only channel setting, so this local-only helper updates the single local Realtime tenant and restarts only `supabase_realtime_nearby-local-pilot`. It requires Docker and the loopback database on 54322. Its actual transport behavior remains unverified on this machine because Docker is missing; `npm run test:api` includes own-inbox, other-inbox and public-join checks. Private and public topics are separate in Realtime, and the app always uses private channels.

Run `npm run media:local` and `npm run worker:local` in separate terminals. The first validates and serves private media on loopback port 54328; the second handles bounded cleanup/deletion batches. `MEDIA_URL` in the mobile example reaches that service from Android Emulator. Text Stories work without this service; raw photos/videos cannot be published to bypass it. For the synthetic operator queue, apply `supabase/fixtures/moderator.sql` using `psql` on the **local** database after seeding.

For local API integration, run `npm run test:api` with the stack configured; it creates disposable synthetic accounts and queues deletion afterward. This script has not run here because the full stack is blocked. `npx supabase test db` runs the pgTAP checks; the native SQL fixture harness is deliberately outside `supabase/tests` so pgTAP cannot accidentally execute its bootstrap.

Native SQL verification on this workstation uses ignored portable PostgreSQL 17.12/PostGIS 3.7.0, a project-owned cluster under `.local/pgdata`, and loopback port 55432. `node scripts/test-db.mjs` runs transactional tests against that existing disposable database; `node scripts/test-concurrency.mjs` checks actual parallel transactions. `LOCAL_DATABASE_URL` can target the local Supabase database instead, using only a loopback host. The native harness in `scripts/fixtures/native_bootstrap.sql` models Supabase-owned SQL interfaces for tests and must never be applied to an initialized Supabase database. It does not replace GoTrue, Storage or Realtime integration.

Set `FFMPEG_PATH` and `FFPROBE_PATH` then run `powershell -ExecutionPolicy Bypass -File scripts/check.ps1 -NativeDatabase -Media` for the full available workstation suite. Without those paths, the default Node suite marks real encoding as skipped. `node scripts/benchmark-db.mjs` measures a rollback-only 10,000-account dataset and writes a sanitized report to `evidence/performance.json`.

Android smoke tests: in `mobile`, run `flutter test integration_test/device_smoke_test.dart -d emulator-5554`. The default expects OS permission denied. Grant foreground location with the emulator's app settings, then repeat with `--dart-define=EXPECT_LOCATION_GRANTED=true`. These tests use a synthetic backend adapter for the gate and inspect the real Android secure-window flag; they do not prove Auth/Storage integration or physical screenshot controls. Never compile integration-test adapters into `lib/`.

The unconfigured `flutter build apk --debug` artifact shows the safe setup screen. Rebuild with `--dart-define-from-file=local.json` to use the actual local stack. A successful APK alone does not establish pilot readiness. On this 8-GB machine, run build/tests and the emulator sequentially to avoid memory pressure.

`supabase/config.jsonc` is the CLI 3 configuration format. Do not link a remote project. Migrations and seed data belong only to this project. Local development HTTP exceptions must remain debug-only.

Git work is on `codex/p0-p7-local`, based on the existing repository README commit. The owner requires confirmation before any push to `main`. No deployment or production database operation is part of this build.
