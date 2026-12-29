param(
    [string[]]$Only,
    # Where the built package is, and the real game folders whose files the throwaway libraries link to.
    [string]$Package = (Join-Path $PSScriptRoot '..\dist\FotG-Flight-Control-1.3.4'),
    [string]$Game2 = 'C:\Games\Fate of the Galaxy 2\kn_portable',
    [string]$Classic = 'C:\Games\Fate of the Galaxy Classic\kn_portable',
    [string]$Work = (Join-Path ([IO.Path]::GetTempPath()) 'fc-release-gate')
)
# Release gate: runs the real Setup.exe, the bridge and the real game engine against throwaway libraries built from
# junctions to the installed game. Nothing real is changed; everything lives under $Work and is removed at the end.
#   A  clean portable library, no MyMod: Setup installs, the launcher starts the game on the right release
#   B  the same on a full-Knossos layout
#   C  existing MyMod with a custom binding: reinstall keeps it
#   D  two releases side by side: the newest is used
#   E  engine really missing: clear message, nothing created
#   F  classic 1.1.3 still installs
#   G  a newer release the build was not tested with but whose engine and default controls match: starts without asking
#   Not covered (needs hardware or a person): flying, HOTAS, VR, and the "start anyway?" dialog.
$ErrorActionPreference = 'Stop'
$Package = (Resolve-Path $Package).Path
if (Get-Process -Name 'fs2_open*' -ErrorAction SilentlyContinue) { throw 'the game is already running' }
if (Test-Path $Work) { throw "$Work already exists" }
$release = (Get-ChildItem "$Game2\Library\FotG_2" -Directory -Filter 'FotG_2-*' | ForEach-Object { $_.Name.Substring(7) } |
    Where-Object { $_ -as [version] } | Sort-Object { [version]$_ } -Descending | Select-Object -First 1)
if (-not $release) { throw 'no Fate of the Galaxy 2 release is installed' }
$results = New-Object System.Collections.ArrayList
$junctions = New-Object System.Collections.ArrayList
function Want($n) { (-not $Only) -or ($Only -contains $n) }
function Link($path, $target) { New-Item -ItemType Junction -Path $path -Target $target | Out-Null; [void]$junctions.Add($path) }
function Note($name, $ok, $detail) {
    [void]$results.Add([pscustomobject]@{ Scenario = $name; Result = $(if ($ok) { 'PASS' } else { 'FAIL' }); Detail = $detail })
    '{0}: {1} {2}' -f $(if ($ok) { 'PASS' } else { 'FAIL' }), $name, $detail
}
function New-Library($name, $layout, $releases, [bool]$engine = $true, [bool]$copyMyMod = $false) {
    $root = "$Work\$name"
    if ($layout -eq 'portable') { $lib = "$root\kn_portable\Library"; $prefs = "$root\kn_portable\HardLightProductions\FreeSpaceOpen" }
    else { $lib = "$root\lib"; $prefs = "$root\prefs"; $root = $lib }
    New-Item -ItemType Directory -Force "$lib\FotG_2", "$lib\bin", "$prefs\data\players" | Out-Null
    foreach ($r in $releases) { Link "$lib\FotG_2\FotG_2-$r" "$Game2\Library\FotG_2\FotG_2-$release" }
    if ($engine) { Link "$lib\bin\FSO_2601SDL3-26.0.1-1" "$Game2\Library\bin\FSO_2601SDL3-26.0.1-1" }
    if ($copyMyMod) { Copy-Item "$Game2\Library\FotG_2\MyMod-1.0.0" "$lib\FotG_2\MyMod-1.0.0" -Recurse }
    $src = "$Game2\HardLightProductions\FreeSpaceOpen"
    Copy-Item "$src\fs2_open.ini" $prefs
    Copy-Item "$src\data\FotG_2_settings.ini" "$prefs\data"
    Copy-Item "$src\data\players\Issur.json" "$prefs\data\players"
    [pscustomobject]@{ Root = $root; Lib = $lib; Prefs = $prefs; Layout = $layout }
}
function Run-Setup($g) {
    $env:FSO_PREFERENCES_PATH = $(if ($g.Layout -eq 'full') { $g.Prefs } else { $null })
    $out = & "$Package\Setup.exe" --install --game $g.Root --hotas off | Out-String
    $code = $LASTEXITCODE
    $env:FSO_PREFERENCES_PATH = $null
    [pscustomobject]@{ Code = $code; Out = $out.Trim() }
}
function Table($g) { "$($g.Lib)\FotG_2\MyMod-1.0.0\core\data\tables\Controlconfigdefaults.tbl" }
# Starts the bridge the way Hangar Bay does and waits for the game's main menu; reports the game's command line.
function Launch-Check($g) {
    $bridge = Start-Process "$($g.Root)\Flight Control Console\WheelBridge.exe" -ArgumentList "--game `"$($g.Root)`"" -WorkingDirectory $g.Root -PassThru
    $stateFile = "$($g.Prefs)\data\players\fotg-wheel-state.txt"
    $shell = New-Object -ComObject WScript.Shell
    $game = $null; $last = ''; $menuSince = $null; $cmd = ''
    $end = (Get-Date).AddSeconds(180)
    try {
        while ((Get-Date) -lt $end) {
            Start-Sleep -Milliseconds 1500
            if (-not $game) {
                $game = Get-Process -Name 'fs2_open*' -ErrorAction SilentlyContinue | Select-Object -First 1
                if ($game) { $cmd = (Get-CimInstance Win32_Process -Filter "ProcessId=$($game.Id)").CommandLine }
            }
            $now = ''; try { $now = [IO.File]::ReadAllText($stateFile) } catch { }
            if ($now) { $last = $now }
            if ($game -and $now -match 'GS_STATE_INITIAL_PLAYER_SELECT') { if ($shell.AppActivate($game.Id)) { $shell.SendKeys('{ENTER}') } }
            if ($now -match 'GS_STATE_MAIN_MENU') { if (-not $menuSince) { $menuSince = Get-Date } elseif (((Get-Date) - $menuSince).TotalSeconds -ge 5) { break } }
        }
    } finally {
        Get-Process -Name 'fs2_open*' -ErrorAction SilentlyContinue | ForEach-Object { try { $_.Kill(); $_.WaitForExit(15000) | Out-Null } catch { } }
        Get-Process -Name 'WheelBridge' -ErrorAction SilentlyContinue | ForEach-Object { try { $_.Kill() } catch { } }
    }
    [pscustomobject]@{ Menu = [bool]$menuSince; Cmd = $cmd; State = $last }
}

try {
    New-Item -ItemType Directory -Force $Work | Out-Null
    "Release gate for Fate of the Galaxy $release, package $Package"

    if (Want 'A') {
        $g = New-Library 'A' 'portable' @($release)
        $r = Run-Setup $g
        $recordFile = "$($g.Root)\Flight Control Console\fotg2-release.txt"
        $rec = if (Test-Path $recordFile) { (Get-Content $recordFile -Raw).Trim() } else { '' }
        Note 'A1 clean portable install' ($r.Code -eq 0 -and (Test-Path "$($g.Lib)\FotG_2\MyMod-1.0.0\mod.json") -and $rec -eq $release) "exit $($r.Code), record='$rec'"
        if ($r.Code -ne 0) { $r.Out }
        else {
            $l = Launch-Check $g
            Note 'A2 launch on the installed release' ($l.Menu -and $l.Cmd -match [regex]::Escape("FotG_2\FotG_2-$release") -and $l.Cmd -match 'MyMod-1\.0\.0\\core') "main menu reached=$($l.Menu); $($l.State -split '\|' | Where-Object { $_ -match '^preset=' })"
        }
    }
    if (Want 'B') {
        $g = New-Library 'B' 'full' @($release)
        $r = Run-Setup $g
        Note 'B full-Knossos clean install' ($r.Code -eq 0 -and (Test-Path "$($g.Lib)\FotG_2\MyMod-1.0.0\mod.json")) "exit $($r.Code)"
        if ($r.Code -ne 0) { $r.Out }
    }
    if (Want 'C') {
        $g = New-Library 'C' 'portable' @($release) $true $true
        [IO.File]::AppendAllText((Table $g), "`r`n; CUSTOM-BINDING-TEST: pilot edit that must survive`r`n")
        $r = Run-Setup $g
        $kept = (Get-Content (Table $g) -Raw) -match 'CUSTOM-BINDING-TEST'
        Note 'C reinstall keeps a custom binding' ($r.Code -eq 0 -and $kept) "exit $($r.Code), kept=$kept"
        if ($r.Code -ne 0) { $r.Out }
    }
    if (Want 'D') {
        $g = New-Library 'D' 'portable' @('2.0.2', $release)
        $r = Run-Setup $g
        Note 'D side by side uses the newest' ($r.Code -eq 0 -and $r.Out -match "Fate of the Galaxy $([regex]::Escape($release))") "exit $($r.Code)"
    }
    if (Want 'E') {
        $g = New-Library 'E' 'portable' @($release) $false
        $r = Run-Setup $g
        $created = Test-Path "$($g.Lib)\FotG_2\MyMod-1.0.0"
        Note 'E missing engine is explained, nothing created' ($r.Code -ne 0 -and -not $created -and $r.Out -match [regex]::Escape($release) -and $r.Out -match 'FSO_2601SDL3-26\.0\.1-1') "exit $($r.Code), MyMod created=$created"
        $r.Out
    }
    if (Want 'F') {
        $root = "$Work\F"; $lib = "$root\kn_portable\Library"; $prefs = "$root\kn_portable\HardLightProductions\FreeSpaceOpen"
        New-Item -ItemType Directory -Force "$lib\FotG_R", "$lib\bin", "$prefs\data\players" | Out-Null
        Link "$lib\FotG_R\FotG_R-1.1.3" "$Classic\Library\FotG_R\FotG_R-1.1.3"
        Link "$lib\bin\FSO-26.0.1" "$Classic\Library\bin\FSO-26.0.1"
        $src = "$Classic\HardLightProductions\FreeSpaceOpen"
        Copy-Item "$src\fs2_open.ini" $prefs
        Copy-Item "$src\data\FotG_R_settings.ini" "$prefs\data"
        Copy-Item "$src\data\players\Issur.json" "$prefs\data\players"
        # A classic install needs a connected gamepad or a saved joystick; this machine may have neither, so save one.
        $joystick = "`r`n[Input]`r`nJoystick={`"guid`":`"030000005e040000a102000000007200`",`"id`":0}`r`n"
        Add-Content "$prefs\data\FotG_R_settings.ini" $joystick
        Add-Content "$prefs\data\GamepadMods_settings.ini" $joystick
        $out = & "$Package\Setup.exe" --install --game $root | Out-String; $code = $LASTEXITCODE
        Note 'F classic 1.1.3 installs' ($code -eq 0 -and (Test-Path "$root\GamepadMods\FotG_Gamepad_Wheel\WheelBridge.exe") -and -not (Test-Path "$lib\FotG_2")) "exit $code"
        if ($code -ne 0) { $out }
    }
    if (Want 'G') {
        # A fresh library on the tested release; install, then rename the release folder to a newer number as if the game
        # had updated itself, and start it through the launcher: it must start without asking.
        $g = New-Library 'G' 'portable' @($release)
        $r = Run-Setup $g
        if ($r.Code -ne 0) { Note 'G1 install' $false $r.Out }
        else {
            [IO.Directory]::Delete("$($g.Lib)\FotG_2\FotG_2-$release")
            Remove-Item "$($g.Root)\Flight Control Console\fotg2-release.txt" -Force
            Link "$($g.Lib)\FotG_2\FotG_2-9.9.9" "$Game2\Library\FotG_2\FotG_2-$release"
            $l = Launch-Check $g
            Note 'G2 unchecked release with matching engine and controls starts without asking' ($l.Menu -and $l.Cmd -match 'FotG_2-9\.9\.9') "main menu reached=$($l.Menu)"
        }
    }
} finally {
    Get-Process -Name 'fs2_open*', 'WheelBridge' -ErrorAction SilentlyContinue | ForEach-Object { try { $_.Kill() } catch { } }
    Start-Sleep -Milliseconds 800
    foreach ($j in $junctions) { if ((Test-Path $j) -and (Get-Item $j -Force).LinkType -eq 'Junction') { [IO.Directory]::Delete($j) } }
    Start-Sleep -Milliseconds 500
    $left = Get-ChildItem $Work -Recurse -Force -Attributes ReparsePoint -ErrorAction SilentlyContinue
    if (Test-Path $Work) { if (-not $left) { Remove-Item $Work -Recurse -Force } else { "NOT REMOVED (links remain): $Work" } }
    'throwaway folders removed: ' + (-not (Test-Path $Work))
}
$results | Format-Table -AutoSize | Out-String -Width 200
