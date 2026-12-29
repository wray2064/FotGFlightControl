// Run: node scripts/test-ipc.cjs <path-to-fengari-package> [path-to-WheelBridge.exe]
// The input transport (protocol FCI1): the Lua receiver against the frames the C# writer produces, and its session,
// freshness and event rules. See docs/IPC-PROTOCOL.md.
const fs = require('fs');
const os = require('os');
const path = require('path');
const { spawnSync } = require('child_process');
const { run } = require('./test-dialog.cjs');
const { encode, checksum } = require('./ipc-frame.cjs');

const exe = process.argv[3] || process.env.FC_BRIDGE || path.join(__dirname, '..', 'bridge', 'WheelBridge.exe');
const fixturePath = path.join(os.tmpdir(), 'fc-ipc-fixtures-' + process.pid + '.json');
const made = spawnSync(exe, ['--ipc-fixtures', fixturePath]);
if (made.status !== 0 || !fs.existsSync(fixturePath)) throw new Error('could not export the test frames from ' + exe);
const fixtures = JSON.parse(fs.readFileSync(fixturePath, 'utf8'));
fs.unlinkSync(fixturePath);

// The JS builder and the C# writer must produce the same text, so every other test can build frames in JS.
let parity = 0;
for (const f of fixtures.filter(x => x.valid)) {
  const again = encode({ session: f.session, seq: f.seq, ctx: f.ctx, time: f.time, buttons: f.buttons, rx: f.rx, ry: f.ry, lx: f.lx, ly: f.ly, slot: f.slot,
    pitch: f.pitch, yaw: f.yaw, roll: f.roll, throttle: f.throttle, mask: f.mask, events: f.events });
  if (again !== f.text) throw new Error('JS and C# frames differ for "' + f.name + '"');
  parity++;
}

function lua(v) {
  if (Array.isArray(v)) return '{' + v.map(lua).join(',') + '}';
  if (v !== null && typeof v === 'object') return '{' + Object.keys(v).map(k => '[' + JSON.stringify(k) + ']=' + lua(v[k])).join(',') + '}';
  return JSON.stringify(v);
}
const F = o => JSON.stringify(encode(o));

run(`
  local w = FotGWheel
  -- 1. Every shared frame decodes to the values the C# writer put in it, and every damaged one is rejected for the right rule.
  local fixtures = ${lua(fixtures)}
  local valid_count, invalid_count = 0, 0
  for _, fx in ipairs(fixtures) do
    local frame, reason = w.ipc_parse(fx.text)
    if fx.valid then
      assert(frame, fx.name .. ": rejected as " .. tostring(reason))
      assert(frame.session == fx.session and frame.seq == fx.seq and frame.ctx == fx.ctx and frame.time == fx.time, fx.name .. ": header")
      assert(frame.buttons == fx.buttons and frame.rx == fx.rx and frame.ry == fx.ry and frame.lx == fx.lx and frame.ly == fx.ly and frame.slot == fx.slot, fx.name .. ": controls")
      assert(frame.pitch == fx.pitch and frame.yaw == fx.yaw and frame.roll == fx.roll and frame.throttle == fx.throttle and frame.mask == fx.mask, fx.name .. ": axes")
      assert(#frame.events == #fx.events, fx.name .. ": event count")
      for i, e in ipairs(fx.events) do
        assert(frame.events[i].id == e[1] and frame.events[i].kind == e[2] and frame.events[i].arg == e[3], fx.name .. ": event " .. i)
      end
      valid_count = valid_count + 1
    else
      assert(frame == nil, fx.name .. ": accepted")
      assert(reason == fx.reason, fx.name .. ": rejected as " .. tostring(reason) .. ", expected " .. fx.reason)
      invalid_count = invalid_count + 1
    end
  end
  assert(valid_count >= 4 and invalid_count > 100)

  -- 2. No single changed byte of a valid frame is accepted (the checksum catches it), and nothing raises an error.
  local good = ${F({ session: '0a1b2c3d', seq: 77, ctx: 2, time: 1798000000000, buttons: 4096, rx: -1200, ry: 900, pitch: 500, mask: 3, events: [[1, 'T', 4], [2, 'S', -1]] })}
  assert(w.ipc_parse(good))
  for i = 1, #good - 1 do
    local original = string.sub(good, i, i)
    local replacement = original == "7" and "8" or "7"
    local damaged = string.sub(good, 1, i - 1) .. replacement .. string.sub(good, i + 1)
    assert(not w.ipc_parse(damaged), "damaged byte " .. i .. " was accepted")
  end

  -- 3. Session, freshness and events, through the same path the game uses each frame.
  local body, ack
  local state_writes = 0
  cf.openFile = function(name)
    if name == "fotg-wheel-input.txt" then
      return { isValid = function() return true end, read = function() return body end, close = function() end }
    elseif name == "fotg-wheel-ack.txt" then
      return { isValid = function() return true end, write = function(_, text) ack = text end, close = function() end }
    end
    return { isValid = function() return true end, write = function() state_writes = state_writes + 1 end, close = function() end }
  end
  local function fresh_game()
    w.ipc, w.input_sequence, w.input_age, w.poll_dt = nil, nil, 10, 0
    w.input = { buttons = 0, rx = 0, ry = 0, lx = 0, ly = 0, axis_mask = 0 }
    body, ack = nil, nil
  end
  local function feed(text, dt)
    body = text
    w.poll_dt = 0
    w:poll_input(dt or 0.016)
  end
  local function ids(list) local out = {} for _, e in ipairs(list) do out[#out + 1] = e.id end return table.concat(out, ",") end

  -- A file left behind by an earlier run is not input, however many times it is read.
  fresh_game()
  for i = 1, 12 do
    feed(${F({ session: 'aaaaaaaa', seq: 50, buttons: 4096 })})
    assert(w.input.buttons == 0, "a leftover file became input")
  end
  assert(w.input_age > 0.19)
  -- Once the same session shows progress, input is live.
  feed(${F({ session: 'aaaaaaaa', seq: 51, buttons: 4096, rx: 1000 })})
  assert(w.input.buttons == 4096 and w.input.rx == 1000 and w.input_age == 0)
  -- An older frame is ignored; the same frame again is no progress and ages out after 0.35 s.
  feed(${F({ session: 'aaaaaaaa', seq: 40, buttons: 8192 })})
  assert(w.input.buttons == 4096 and w.ipc.outoforder == 1, w.input.buttons .. " ooo=" .. w.ipc.outoforder .. " seq=" .. tostring(w.input_sequence) .. " age=" .. w.input_age)
  for i = 1, 4 do feed(${F({ session: 'aaaaaaaa', seq: 51, buttons: 4096, rx: 1000 })}, 0.1) end
  assert(w.input_age > 0.35 and w.input.buttons == 0 and w.input.rx == 0, "stale input stayed live")
  feed(${F({ session: 'aaaaaaaa', seq: 52, buttons: 16384 })})
  assert(w.input.buttons == 16384 and w.input_age == 0, "input did not recover")
  -- A different bridge run starts over: nothing counts until it shows progress.
  feed(${F({ session: 'cccccccc', seq: 1, buttons: 1 })})
  assert(w.input.buttons == 0 and w.ipc.session == "cccccccc")
  feed(${F({ session: 'cccccccc', seq: 2, buttons: 1 })})
  assert(w.input.buttons == 1)
  -- Missing, torn and unsupported records are counted and never used.
  local ok_frame = ${F({ session: 'cccccccc', seq: 3, buttons: 2 })}
  feed(nil)
  feed(string.sub(ok_frame, 1, #ok_frame - 6))
  feed(string.sub(ok_frame, 1, 20))
  feed((string.gsub(ok_frame, "FCI1", "FCI2")))
  local last = string.sub(ok_frame, #ok_frame - 1, #ok_frame - 1)
  feed(string.sub(ok_frame, 1, #ok_frame - 2) .. (last == "0" and "1" or "0") .. "\\n")   -- checksum no longer matches
  assert(w.ipc.malformed == 2 and w.ipc.unsupported == 1 and w.ipc.badcrc == 1, w.ipc.malformed .. "/" .. w.ipc.unsupported .. "/" .. w.ipc.badcrc)
  assert(w.input.buttons == 1, "a bad record replaced good input")
  feed(ok_frame)
  assert(w.input.buttons == 2)

  -- Events: ordered, one per frame, each applied once, however often the bridge repeats it.
  fresh_game()
  feed(${F({ session: 'bbbbbbbb', seq: 1, events: [[1, 'T', 2]] })})   -- first sight of a session: its queue is ignored
  assert(#w.ipc.pending == 0 and w.ipc.last_event == 1)
  feed(${F({ session: 'bbbbbbbb', seq: 2, events: [[1, 'T', 2], [2, 'S', 1], [3, 'S', -1]] })})
  assert(ids(w.ipc.pending) == "2,3", ids(w.ipc.pending))
  local e = w:ipc_next_event()
  assert(e.id == 2 and e.kind == "S" and e.arg == 1)
  feed(${F({ session: 'bbbbbbbb', seq: 3, events: [[2, 'S', 1], [3, 'S', -1], [4, 'T', 4]] })})   -- repeats of 2 and 3 are not queued again
  assert(ids(w.ipc.pending) == "3,4", ids(w.ipc.pending))
  e = w:ipc_next_event(); assert(e.id == 3 and e.arg == -1)
  e = w:ipc_next_event(); assert(e.id == 4 and e.kind == "T" and e.arg == 4)
  assert(w:ipc_next_event() == nil and w.ipc.last_event == 4)
  -- The acknowledgement names the session and the last event, and carries a valid checksum.
  w.ipc.ack_since_write = 1
  w:ipc_write_ack(0.1)
  assert(ack and string.sub(ack, -1) == "\\n")
  local fields = {}
  for part in string.gmatch(string.sub(ack, 1, -2), "([^|]*)|?") do fields[#fields + 1] = part end
  assert(fields[1] == "FCA1" and fields[2] == "bbbbbbbb" and fields[4] == "4", ack)
  assert(w.ipc_checksum(string.sub(ack, 1, #ack - 9)) == string.sub(ack, #ack - 8, #ack - 1), "acknowledgement checksum")
  -- A context change throws away what was pending: no replay across contexts.
  feed(${F({ session: 'bbbbbbbb', seq: 4, ctx: 1, events: [[4, 'T', 4], [5, 'S', 1]] })})
  assert(#w.ipc.pending == 0 and w.ipc.last_event == 5 and w.ipc.context == 1)
  feed(${F({ session: 'bbbbbbbb', seq: 5, ctx: 1, events: [[5, 'S', 1], [6, 'S', -1]] })})
  assert(ids(w.ipc.pending) == "6")
  -- Dialogs and mission changes drop pending events and everything that was queued while the game was not reading.
  w:ipc_invalidate()
  assert(#w.ipc.pending == 0)
  feed(${F({ session: 'bbbbbbbb', seq: 6, ctx: 1, events: [[6, 'S', -1], [7, 'T', 1], [8, 'S', 1]] })})
  assert(#w.ipc.pending == 0 and w.ipc.last_event == 8, "events from before the resume were replayed")
  feed(${F({ session: 'bbbbbbbb', seq: 7, ctx: 1, events: [[8, 'S', 1], [9, 'T', 8]] })})
  assert(ids(w.ipc.pending) == "9")

  -- 4. In the frame loop: a tap opens its wheel once, an encoder step moves the highlight once, one event per frame.
  fresh_game()
  mn.getMissionFilename = function() return "practice" end
  w.state = "GS_STATE_GAME_PLAY"
  gr.isVR = function() return false end
  ba.getRealFrametime = function() return 0.025 end
  w.flush_action = function() end
  w.poll_input = function() end
  w.mode, w.dialog_depth, w.input_age, w.prior_buttons = nil, 0, 0, 0
  w.input = { buttons = 0, rx = 0, ry = 0, lx = 0, ly = 0, axis_mask = 0 }
  w.ipc = { session = "dddddddd", context = 0, last_event = 0, queued_to = 2, resync = false, dirty = false, ack_age = 0, ack_since_write = 0,
    reads = 0, accepted = 0, malformed = 0, badcrc = 0, unsupported = 0, outoforder = 0, duplicates = 0,
    pending = { { id = 1, kind = "T", arg = 2 }, { id = 2, kind = "T", arg = 2 } } }
  w:frame()
  local opened = w.mode
  assert(#w.ipc.pending == 1 and w.ipc.last_event == 1, "more than one event ran in a frame")
  w:frame()   -- the second tap on the same direction closes it again
  assert(#w.ipc.pending == 0 and w.ipc.last_event == 2)
  assert(opened == "commands" or opened == nil)
`, 'ipc-transport');

console.log('IPC transport checks passed (' + parity + ' frames identical in C# and JS, ' + fixtures.length + ' shared frames).');
