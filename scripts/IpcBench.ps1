# Measures the input-file write methods against the real FotG engine's Lua reader (main menu, no mission needed).
# For each method and rate the bridge's --ipc-bench writer runs for a while and the engine counts what it could read.
# Needs a Knossos-portable FotG 2.x install; builds a throwaway library of junctions and removes it afterwards.
param(
    [string]$Real = 'C:\Games\Fate of the Galaxy 2\kn_portable',
    [string]$Rel = '2.0.6',
    [string[]]$Modes = @('Direct', 'InPlace', 'Replace'),
    [int[]]$Rates = @(40, 100),
    [int]$Seconds = 15,
    [string]$Bridge = (Join-Path $PSScriptRoot '..\bridge\WheelBridge.exe'),
    [string]$Out = (Join-Path $PSScriptRoot '..\docs\IPC-MEASUREMENTS-raw.txt')
)
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$bridge = (Resolve-Path $Bridge).Path
if (Get-Process -Name 'fs2_open*' -ErrorAction SilentlyContinue) { throw 'game already running' }
$main = Get-Content -Raw (Join-Path $repo 'mod\FotG_Gamepad_Wheel\data\tables\lua\zzz_fotg_wheel-sct.lua')
$parser = [regex]::Match($main, '(?s)-- IPC-PARSER-BEGIN\r?\n(.*?)-- IPC-PARSER-END').Groups[1].Value
if (-not $parser) { throw 'parser markers not found' }
$probe = (Get-Content -Raw (Join-Path $PSScriptRoot 'ipc-bench.lua')).Replace('--PARSER--', $parser)
$work = Join-Path ([IO.Path]::GetTempPath()) ('fc-ipcbench-' + [Guid]::NewGuid().ToString('N').Substring(0, 8))
$luaFile = Join-Path $work 'probe.lua'
New-Item -ItemType Directory -Force $work | Out-Null
[IO.File]::WriteAllText($luaFile, $probe, (New-Object Text.UTF8Encoding($false)))
$results = @()
function Read-Bench([string]$path) { try { return [IO.File]::ReadAllText($path).Trim() } catch { return '' } }

foreach ($mode in $Modes) { foreach ($hz in $Rates) {
    $box = Join-Path $work "box-$mode-$hz"
    $lib = "$box\Library"; $prefs = "$box\prefs"; $players = "$prefs\data\players"
    $links = "$lib\FotG_2\FotG_2-$Rel", "$lib\bin\FSO_2601SDL3-26.0.1-1"
    $game = $null; $writer = $null
    try {
        New-Item -ItemType Directory -Force "$lib\FotG_2", "$lib\bin", $players | Out-Null
        New-Item -ItemType Junction -Path $links[0] -Target "$Real\Library\FotG_2\FotG_2-$Rel" | Out-Null
        New-Item -ItemType Junction -Path $links[1] -Target "$Real\Library\bin\FSO_2601SDL3-26.0.1-1" | Out-Null
        Copy-Item "$Real\Library\FotG_2\MyMod-1.0.0" "$lib\FotG_2\MyMod-1.0.0" -Recurse
        Copy-Item $luaFile "$lib\FotG_2\MyMod-1.0.0\core\data\tables\lua\zzz_fotg_wheel-sct.lua" -Force
        $src = "$Real\HardLightProductions\FreeSpaceOpen"
        Copy-Item "$src\fs2_open.ini" $prefs
        Copy-Item "$src\data\FotG_2_settings.ini" "$prefs\data"
        Copy-Item "$src\data\players\Issur.json" $players
        $info = New-Object Diagnostics.ProcessStartInfo
        $info.FileName = "$lib\bin\FSO_2601SDL3-26.0.1-1\windows-x64\fs2_open_26_0_1_sdl3_x64_SSE2.exe"
        $info.WorkingDirectory = $lib; $info.UseShellExecute = $false
        $info.EnvironmentVariables['FSO_PREFERENCES_PATH'] = $prefs
        $pk = 'FG_Core','FG_Effects','FG_Maps1','FG_Maps2','FG_Maps3','FG_Maps4','FG_Maps5','FG_Models','FG_Music','FG_SndVA','FG_UI' | Where-Object { Test-Path "$lib\FotG_2\$_" }
        $mods = if ($pk) { $pk -join ',' } else { "FotG_2\FotG_2-$Rel" }
        $info.Arguments = '-mod "FotG_2\MyMod-1.0.0\core,' + $mods + '" -aa -soft_particles -deferred_cockpit'
        $game = [Diagnostics.Process]::Start($info)
        $benchFile = "$players\fotg-bench.txt"
        $shell = New-Object -ComObject WScript.Shell
        $end = (Get-Date).AddSeconds(150)
        while ((Get-Date) -lt $end -and -not $game.HasExited -and -not (Read-Bench $benchFile).StartsWith('ready=1')) {
            Start-Sleep -Milliseconds 1000
            if ($shell.AppActivate($game.Id)) { $shell.SendKeys('{ENTER}') }
        }
        if ($game.HasExited) { $results += "$mode ${hz}Hz: engine exited $($game.ExitCode)"; continue }
        Start-Sleep -Seconds 3                       # let the menu settle before measuring
        $before = Read-Bench $benchFile
        $writer = Start-Process -FilePath $bridge -ArgumentList @('--ipc-bench', $players, $mode, $hz, $Seconds) -PassThru -WindowStyle Hidden
        $writer.WaitForExit(($Seconds + 30) * 1000) | Out-Null
        Start-Sleep -Milliseconds 1500
        $after = Read-Bench $benchFile
        $w = Read-Bench "$players\bench-writer.txt"
        $results += "$mode ${hz}Hz`n  writer: $w`n  engine: $after"
        Write-Host $results[-1]
    } finally {
        if ($writer -and -not $writer.HasExited) { $writer.Kill() }
        if ($game -and -not $game.HasExited) { $game.Kill(); $game.WaitForExit(15000) | Out-Null }
        foreach ($j in $links) { if ((Test-Path $j) -and (Get-Item $j -Force).LinkType -eq 'Junction') { [IO.Directory]::Delete($j) } }
        Start-Sleep -Milliseconds 800
        if ((Test-Path $box) -and -not (Get-ChildItem $box -Recurse -Force -Attributes ReparsePoint -ErrorAction SilentlyContinue)) { Remove-Item $box -Recurse -Force }
    }
} }
Remove-Item $work -Recurse -Force -ErrorAction SilentlyContinue
$results -join "`n`n" | Set-Content -Encoding UTF8 $Out
Write-Host "Written $Out"
