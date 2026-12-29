# Runs every scripts/test-*.cjs against the real wheel Lua with a mocked engine (needs node).
# fengari (the Lua interpreter these tests use) is installed once into %LOCALAPPDATA%\FlightControlBuild\fengari.
param([string]$Bridge = (Join-Path $PSScriptRoot '..\bridge\WheelBridge.exe'))
$ErrorActionPreference = 'Stop'
if (-not (Get-Command node -ErrorAction SilentlyContinue)) { Write-Host 'node not found: Lua tests skipped.'; exit 2 }
$cache = Join-Path $env:LOCALAPPDATA 'FlightControlBuild\fengari'
$fengari = Join-Path $cache 'node_modules\fengari'
if (-not (Test-Path -LiteralPath (Join-Path $fengari 'package.json'))) {
    New-Item -ItemType Directory -Path $cache -Force | Out-Null
    Push-Location $cache
    try { & npm init -y | Out-Null; & npm install fengari --no-audit --no-fund | Out-Null } finally { Pop-Location }
}
$failed = 0
foreach ($test in Get-ChildItem -LiteralPath $PSScriptRoot -Filter 'test-*.cjs' | Sort-Object Name) {
    $out = & node $test.FullName $fengari $Bridge 2>&1 | Out-String
    if ($LASTEXITCODE -ne 0) { $failed++; Write-Host ('FAIL ' + $test.Name); Write-Host $out }
    else { Write-Host ('ok   ' + $test.Name) }
}
if ($failed) { exit 1 }
