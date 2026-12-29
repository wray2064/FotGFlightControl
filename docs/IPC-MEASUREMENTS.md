# Input file write methods, measured in the real game

Measured with `scripts/IpcBench.ps1` on 2026-12-28. The bridge's `--ipc-bench` writer wrote a frame that differs every time,
at a fixed rate, for 20 seconds. The real Fate of the Galaxy 2.0.6 engine (FSO 26.0.1-1, SDL3, Windows 10) read the file
once per main-menu frame with the same strict parser the game script uses. The game itself was not flown; this is the
file channel only.

| Method | Writes/s | Reads | Unreadable (extra) | Torn records | Torn share of reads |
|---|---|---|---|---|---|
| Direct (open, truncate, write) | 40 | 1415 | about 0 | 3 | 0.2 % |
| Direct | 100 | 1392 | about 0 | 65 | 4.7 % |
| InPlace (open without truncating, write, trim) | 40 | 1404 | about 0 | 0 | 0 % |
| InPlace | 100 | 1330 | about 0 | 9 | 0.7 % |
| Replace (write a side file, swap it in) | 40 | 1458 | about 610 | 0 | 0 % |
| Replace | 100 | 1445 | about 1130 | 0 | 0 % |

"Unreadable" is reads where the game could not open the file, minus about 210 reads that happen in every run before the
writer starts. A torn record is a read that returned part of a frame, or two frames mixed.

## What this means

- **No method is atomic against the game's reader.** Every method that keeps the file in place showed torn reads at some
  rate. This is why every record carries a checksum and the game rejects anything that does not validate (`docs/IPC-PROTOCOL.md`).
  None of the 77 torn records was accepted as input.
- **Replace is the wrong choice.** It never produced a torn record, but at 100 writes a second the game could open the file
  only 108 times out of 1445. Input would have been missing most of the time.
- **InPlace is the default.** It had the fewest torn reads and no extra unreadable reads. The bridge ticks every 25 ms, so
  it writes at most 40 times a second (about 10 a second when nothing changes), which is the rate where InPlace had no
  torn reads in this run.
- A torn or unreadable read costs nothing visible: the game keeps the last good input for up to 0.35 s.
- `--ipc-write direct|inplace|replace` on the bridge command line selects the method for diagnosis.

## Limits

One machine, one run per row, the main menu rather than a mission, no HOTAS or VR running, and whatever antivirus
scanning was active at the time. Another PC may differ, which is why the receiver does not depend on these results. The
ack round-trip time (bridge to game and back) was not measured here, because the bench probe does not write acknowledgements;
the bridge reports it in the diagnostic log when the full game script is running.

Raw output: `IPC-MEASUREMENTS-raw.txt`.
