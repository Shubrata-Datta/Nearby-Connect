param([Parameter(Mandatory=$true)][string]$Phase,[Parameter(Mandatory=$true)][string]$Status,[Parameter(Mandatory=$true)][string]$Evidence)
$ErrorActionPreference='Stop'
$projectRoot=Split-Path -Parent $PSScriptRoot
$statusPath=Join-Path $projectRoot 'BUILD_STATUS.md'
$text=Get-Content -Raw -Encoding UTF8 $statusPath
$lines=$text -split "`r?`n"
for($i=0;$i -lt $lines.Length;$i++) {
  if($lines[$i].StartsWith('| '+$Phase+' |')) {
    $cells=$lines[$i].Split('|')
    $cells[4]=' '+$Status+' '
    $cells[5]=' '+$Evidence+' '
    $lines[$i]=$cells -join '|'
  }
}
[IO.File]::WriteAllText($statusPath,($lines -join "`n"))
