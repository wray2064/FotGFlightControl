# Install Flight Control on Fate of the Galaxy 2

For Fate of the Galaxy 2.0.2 and 2.0.3.

1. Install FotG 2 with its SDL3 engine. Run it once, create a pilot, and exit.
2. Extract the entire player ZIP. Close Hangar Bay and WheelBridge if upgrading.
3. Run Setup.exe and point it to the folder that contains `kn_portable` (portable Knossos), or your Knossos library folder (full Knossos: the folder that holds `FotG_2` and `bin`, by default `Documents\Freespace2-mods`; Knossos shows it in Settings). Click Install / Repair.
4. Open Hangar Bay.exe beside Knossos. On Deploy, select the base game or an installed compatible mission pack, then choose Standard Flight.
5. Use Console for Flight response, Wheels, Buttons and Profiles. Close the game before applying changes.

Setup stages the overlay in MyMod (creating it if Knossos did not offer one) and stores overwritten files under Flight Control Backups in the game folder and changed pilot controls under FreeSpaceOpen/ControllerSetupBackups. An existing Flight Control wheel config and generated control table are retained on repair. For a new pilot, switch the Console to Advanced and use Buttons -> Reserve wheel buttons before flying.

Use Advanced (Experimental) for custom bindings, axes and gestures. Flight Control recommends configuring the gamepad in its console. Profile exports cover console settings and omit game-native controls and campaign progress.

If something misbehaves in flight, use **05 Diagnose** in Hangar Bay: it records a flight and builds one ZIP report in the `Flight Control Diagnostics` folder. Nothing is sent anywhere.

For the HOTAS tab, see the [HOTAS guide](web/HOTAS-Manual.md). HOTAS is experimental and works on FotG 2 only.
