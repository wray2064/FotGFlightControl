# Flight Control input transport (protocol FCI1)

How the controller bridge (`WheelBridge.exe`, Windows) sends controller input to the Flight Control script running inside Fate of the Galaxy. It is a small text protocol over two files, because the game's Lua cannot open pipes or sockets (see "Why files").

Both ends ship together in one Flight Control package. There is no fallback to the older unversioned record: a game script that sees anything else reports it and treats input as neutral.

## Files

Both live in the game's preferences folder, `data/players/`.

| File | Written by | Read by | Content |
|---|---|---|---|
| `fotg-wheel-input.txt` | bridge | game script | one input frame (below) |
| `fotg-wheel-ack.txt` | game script | bridge | receiver feedback (below) |
| `fotg-wheel-state.txt` | game script | bridge | game state and telemetry (unchanged, not part of this protocol) |

## Input frame

One line of ASCII, ending in `\n`, at most 640 bytes, 18 fields separated by `|`:

```
FCI1|session|seq|ctx|ms|buttons|rx|ry|lx|ly|slot|pitch|yaw|roll|throttle|mask|events|crc
```

| Field | Meaning | Valid values |
|---|---|---|
| `FCI1` | magic and protocol version | exactly `FCI1` |
| `session` | random id chosen when the bridge starts | 8 lowercase hex digits |
| `seq` | frame counter, +1 for every frame written | integer 0 to 2147483647 |
| `ctx` | context generation, +1 whenever pending events are invalidated (focus loss, disconnect, dialog or mission change) | integer 0 to 999999 |
| `ms` | bridge wall clock in Unix milliseconds, for diagnostics only | integer, up to 15 digits |
| `buttons` | held gamepad buttons | 0 to 65535 |
| `rx ry lx ly` | sticks | -32768 to 32768 |
| `slot` | XInput slot, or -1 when none | -1 to 3 |
| `pitch yaw roll throttle` | shaped HOTAS flight axes, thousandths | -1000 to 1000 |
| `mask` | which flight axes are valid | 0 to 31 |
| `events` | pending discrete events, comma separated, or empty | see below |
| `crc` | checksum of everything before it | 8 lowercase hex digits |

The checksum is Fletcher-32 over the bytes from `FCI1` up to and including the `|` before the checksum: `a = (a + byte) mod 65535`, `b = (b + a) mod 65535`, shown as `b` then `a` in 4 hex digits each. It detects a torn or damaged record. It is not authentication: any local program can write the file.

### Events

Held state (buttons, sticks, axes) is replaceable: only the latest value matters. Discrete actions are events, so none is lost between two reads.

An event is `id:kind:arg`:

| Kind | Meaning | `arg` |
|---|---|---|
| `T` | D-pad tap that opens or closes a wheel | 1 up, 2 down, 4 left, 8 right |
| `S` | wheel step from an encoder | 1 clockwise, -1 counter-clockwise |

Ids start at 1 for each session and rise by 1. An event stays in every frame until the game acknowledges it, is older than 1.5 s, or the context changes. At most 16 are pending; when full, the oldest is dropped and counted. A record with ids that do not rise, more than 16 events, an unknown kind or a bad `arg` is rejected whole.

The game applies each event once, in order, one per frame, and skips ids it has already applied.

## Receiver rules

The script accepts a frame only if it ends in `\n`, is within the length limit, has exactly 18 fields, every number matches its range, the events are valid and the checksum matches. Anything else is dropped and counted, and the previous input stays until it ages out.

Freshness uses frame progress, not the clock: input older than 0.35 s of game time without a higher `seq` is replaced by neutral input and wheels close. Out-of-order frames (lower `seq`) are ignored.

A new `session` is provisional. Its events are ignored, and its input is not used until a later frame in that session has a higher `seq`. So a file left behind by an earlier bridge run (or a crash) cannot activate controls. The bridge also deletes the input file on a normal exit.

When `ctx` changes, or a dialog opens or a mission starts, events not yet applied are discarded and never replayed.

## Acknowledgement file

Written by the game script when something changed (and at least twice a second while it is reading frames):

```
FCA1|session|ctx|lastEvent|seq|reads|accepted|malformed|badcrc|unsupported|outoforder|dupevents|crc
```

`lastEvent` is the highest event id applied. `session` echoes the frame's session so the bridge ignores an acknowledgement for another session. The counters are totals since the script loaded. The bridge uses `lastEvent` to drop acknowledged events and to time the round trip, and includes the counters in the diagnostic report.

## Write method

The bridge replaces the file whenever the controls change, and at least every 100 ms otherwise (about 10 writes a second when idle). The frame checksum and end marker make any torn read detectable, so a method only has to avoid corrupting the game's read. `docs/IPC-MEASUREMENTS.md` records the measured behaviour of each write method against the real engine.

## Why files

Measured in the shipped engine (FSO_2601SDL3 26.0.1-1): the script's `io` is the game's own object and has no file functions, `os` has only `clock`, `date`, `difftime`, `exit`, `getenv`, `setlocale`, `time`, `tmpname`, and there is no socket library. `cf.openFile` on a game data folder is the only channel. Loading a native DLL with `package.loadlib` is possible but was rejected: native code inside the game process is exactly what antivirus tools flag, and a bug in it would crash the game.

The transport is separate from input acquisition and action handling, so another backend (a Linux helper, or a future engine API) can replace the files without touching the rest.
