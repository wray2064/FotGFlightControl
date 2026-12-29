# Changelog

## 1.4.0

A reliability release for the link between the controller bridge and the game. Not flown yet at the time of writing: the checks below are the test suites and the game's menu, not a mission.

- **The game checks every input record.** The bridge now writes one line per change with a checksum, and the game accepts it only if it is complete and valid. Before, a record that was caught half-written could be read as a shorter, valid one and briefly set the wrong controls.
- **No input from an old file.** A file left behind by an earlier run is ignored until the new run shows it is alive, so the first third of a second of a session can no longer apply stale controls.
- **D-pad taps and encoder steps are queued instead of overwritten.** Each one is numbered, kept until the game confirms it (or 1.5 seconds pass), and dropped (not replayed) if a dialog, mission change or focus change happens in between. Rapid presses below 40 frames a second no longer merge.
- **The game answers back.** It writes a small acknowledgement the bridge uses to retire commands and to count what was received; the diagnostic report now includes those counts and the bridge-to-game round-trip time.
- **Write method measured, not assumed.** Writing the input file in place had the fewest torn reads in the real game; swapping a file in made it unreadable most of the time. See `docs/IPC-MEASUREMENTS.md`. No method is atomic, which is why the checksum matters.
- **The input file is removed when the bridge closes** instead of leaving a neutral record behind.
- **HOTAS: two identical devices can no longer be mixed up after a reconnect.** Two mappings of the same model with no serial number could both claim the same stick. A device that is already in use is now skipped.
- **HOTAS: levers ignore saturation, as the console already showed.** The console writes 100 % for a lever, so an old or edited value cannot change it.
- **For testers:** `scripts/Run-LuaTests.ps1` runs the script tests and `scripts/IpcBench.ps1` repeats the write-method measurement. The wire format is in `docs/IPC-PROTOCOL.md`.

Not tested: HOTAS hardware, VR, a flown mission with the new transport.

## 1.3.4

- **Fate of the Galaxy 2.0.6.** Setup and Hangar Bay now support 2.0.6 (2.0.2 to 2.0.6). The game's default controls did not change, so your presets and bindings carry over.
- **Hangar Bay asks instead of refusing after a game update.** 1.3.3 would not start a game release newer than your Flight Control, and could not start anything when Knossos had removed the older one. Now a release with the same engine and default controls as the tested ones starts as before. Any other new release gets a question: start the checked release, start the new one anyway (remembered), or cancel.
- **Less disk activity.** The controller bridge writes its input file only when your controls change (plus a short heartbeat), and the game reads it no more than about 60 times a second.

## 1.3.3

- **Fate of the Galaxy 2.0.5.** Setup and Hangar Bay now support 2.0.5 (2.0.2 to 2.0.5). The game's default controls did not change, so your presets and bindings carry over.
- **Setup could not find the engine on a fresh game folder.** On a Fate of the Galaxy 2 install that had never had Flight Control, Setup said it could not find the FSO engine even though the game ran fine in Knossos. Setup now finds the engine the installed game release asks for, whether or not Flight Control is installed yet.
- **A clearer message when the engine really is missing.** It now names the game release, the engine it needs, the folder it looked in and what is missing, and changes nothing.
- **Hangar Bay starts a game release it has been checked with.** If the game updates to a version newer than your Flight Control, Hangar Bay tells you which release it is starting instead of starting the new one without warning. Install the newer Flight Control, or use Setup's version override, to use the new release.

## 1.3.2

- **Fate of the Galaxy 2.0.4.** The game updated and Setup refused it. Setup now installs on 2.0.2, 2.0.3 and 2.0.4.
- **Link guns on a HOTAS.** The game's "link guns" (the E key in the tutorial) and "link missiles" actions were listed as "Cycle primary firing rate" and "Cycle secondary firing rate", so nobody could find them. They are now named **Link guns** and **Link missiles**, still under Weapons. Saved profiles keep working.
- **Print your HOTAS setup.** The HOTAS page has a **Print sheet** button: it opens a one-page sheet for each controller (a picture of its axes, hats and buttons, and a table of what each one does) in your browser, ready to print or save as PDF. Nothing is uploaded.
- **Shared profiles.** manictrashpanda.dev now has a page where pilots can share a `.fchotas` profile and download or print other people's.

## 1.3.1

HOTAS hotfix (experimental, FotG 2 only).

- **HOTAS game bindings now load.** With Flight Axes on any setting except "Game's saved setup", the game switched back to the gamepad layout, so throttle, pitch, the trigger and hats did not do what you had assigned. You do not need to apply your profile again for this.
- **Unassigned flight axes stay idle.** An axis you had not assigned could still follow an unrelated control, such as pitch on a twist grip. Apply to pilot once more to get this; the Console now says which axes have nothing assigned.
- **Diagnostic report.** It now says when the game is not using the HOTAS bindings, and shows the ship's throttle for joystick-only setups.

## 1.3.0

One download again: the experimental HOTAS support is now part of Flight Control.

- **HOTAS (experimental, FotG 2 only).** Off unless you turn it on: tick **HOTAS (experimental)** in Setup and choose Install / Repair, then set Controls to Advanced in the Console to see the HOTAS tab. It maps joysticks, throttles and pedals to game controls and the command wheels, with per-axis settings and shareable profiles. With it off, Flight Control behaves as a gamepad add-on.
- **Coming from the HOTAS download?** Update to this one. HOTAS stays on if you already have a HOTAS profile.
- **Console.** The mode button is now a **Controls: Simple | Advanced** switch.
- **Help.** The built-in help describes the current Console pages.

## 1.2.4

Hotfix.

- **Fate of the Galaxy 2.0.3.** The game updated and Flight Control refused it. Setup now installs on 2.0.2 and 2.0.3, and Hangar Bay starts whatever FotG 2 release is installed, so a later game update will not stop it launching.
- **Diagnostic flight (FotG 2).** Hangar Bay has a Diagnose page that records what your devices report, what Flight Control sends and what the game does, and builds one ZIP report for the developer, without serial numbers or user names. F8 marks a lever fully forward, F7 fully back, F9 a problem.
- **Save Wheel works in Default mode.** With a subsystem macro (one of the default four) Save Wheel stopped with "choose a subsystem" unless the Console was in Advanced mode, on both game versions.
- **Save Wheel works on Fate of the Galaxy 2.** The Console asked for the FotG_Gamepad_Wheel folder and would not save or load macros, button actions, wheel layouts or custom stick axes on FotG 2 installs.

## 1.2.2

Works with a vanilla (full) Knossos library that has no MyMod and keeps Fate of the Galaxy 2's data merged.

- **MyMod is created for you.** A vanilla Knossos cannot make the MyMod that Flight Control installs into (only the Fate of the Galaxy 2 launcher does), so Setup now creates the same minimal private mod when FotG 2.0.2 is installed without one.
- **Fate of the Galaxy 2 installed by a vanilla Knossos** keeps its data in one folder (`data	ables`) instead of per-package folders; Setup now finds the control table in either layout.
- Setup also finds your library from a custom launcher's own Knossos settings.

## 1.2.1

Setup, Hangar Bay, the Console and the bridge now work with a full (installed) Knossos, not only portable Knossos.

- **Full Knossos installs.** Choose your Knossos library folder (the one that holds `FotG_2` and `bin`, by default `Documents\Freespace2-mods`). Pilots and settings are read from `%APPDATA%\HardLightProductions\FreeSpaceOpen`. If you pick the Knossos app folder, Setup now says which folder to choose.
- **`Setup.exe --install` prints its output** in the command prompt it was started from, and shows a message when it fails and no prompt is attached.

## 1.2.0

One release for Fate of the Galaxy 2.0.2 and the final classic FotG 1.1.3. Changes since 1.1.4:

- **New button bindings.** New hold actions for R3 (mouse movement), RB (ship mode), L3 (link guns) and LB (link torpedoes), plus quick and held actions for weapon banks, ship modes, gun linking, torpedo linking and mouse control. These cover what the Excoriator training mission and the campaign interface need.
- **Reorganized Hangar Bay Console.** Flight Response, Wheels, Buttons and Profiles tabs, with Advanced for custom axes and gestures. The Hangar Bay has its own title bar and the Flight Control icon.
- **Updated wheel order.** The Targeting wheel changed (slot 6 is now Targeting computer) and the Systems, Macros and Squad wheels were reordered. The Systems wheel opens Manual power (Y) and Shield allocation (X), and the Macros wheel carries the mission-command groups.
- **Hyperspace on both shoulders.** Hold LB and RB together for 300 ms to request hyperspace. Each shoulder keeps its own action.
- **Targeting computer toggle and Next subsystem** on the Targeting wheel.
- **Campaign bindings.** Mission responses 1-5 and 6-0, Dock / nav (Enter, next nav point, autopilot), mission log (F4), fleet info (F11) and fleet page (Space) are on the Macros wheel.
- **FotG 2.0.2 support.** Setup installs through MyMod alongside the classic installation.
- **Help.** Illustrated wheels, plus Manual power and Shield allocation.

Updating from 1.1.4 or earlier on FotG 1.1.x keeps your settings: the new holds start off, RB tap stays on ship mode, and the Targeting order is reset once with a notice. See docs/UPGRADING.md. A fresh install gets the new defaults.

VR ready: Flight Control's own VR mode works with the gamepad wheels. This is separate from the game's built-in VR support. Works with FotG 2.0.2 and FotG 1.1.3. Multiplayer and FotG releases after 2.0.2 are not verified.
