param([switch]$Database, [switch]$NativeDatabase, [switch]$Media, [switch]$Build)
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
Push-Location (Join-Path $projectRoot 'mobile')
try {
  dart format --output=none --set-exit-if-changed lib test integration_test service_test
  if ($LASTEXITCODE -ne 0) { throw 'Dart format failed' }
  flutter analyze
  if ($LASTEXITCODE -ne 0) { throw 'Flutter analyze failed' }
  flutter test --concurrency=1
  if ($LASTEXITCODE -ne 0) { throw 'Flutter tests failed' }
  if ($Build) {
    flutter build apk --debug --dart-define-from-file=local.json
    if ($LASTEXITCODE -ne 0) { throw 'Android build failed' }
  }
} finally { Pop-Location }
if ($Database) {
  Push-Location $projectRoot
  try {
    & .\node_modules\.bin\supabase.cmd test db
    if ($LASTEXITCODE -ne 0) { throw 'Database tests failed' }
  } finally { Pop-Location }
}
Push-Location $projectRoot
try {
  if ($Media -and (-not $env:FFMPEG_PATH -or -not $env:FFPROBE_PATH)) { throw 'Set FFMPEG_PATH and FFPROBE_PATH to run all real media tests.' }
  node --test supabase/tests/media/*.test.mjs
  if ($LASTEXITCODE -ne 0) { throw 'Media/worker tests failed' }
  node scripts/audit.mjs
  if ($LASTEXITCODE -ne 0) { throw 'Privacy/config review failed' }
  if ($NativeDatabase) {
    node scripts/test-db.mjs
    if ($LASTEXITCODE -ne 0) { throw 'Native SQL tests failed' }
    node scripts/test-concurrency.mjs
    if ($LASTEXITCODE -ne 0) { throw 'Concurrency tests failed' }
  }
} finally { Pop-Location }
