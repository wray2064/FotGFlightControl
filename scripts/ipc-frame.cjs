// Builds protocol FCI1 frames for the script tests, the same way bridge/InputTransport.cs does.
// scripts/test-ipc.cjs checks that this and the C# encoder produce identical text.
function checksum(text) {
  let a = 0, b = 0;
  for (let i = 0; i < text.length; i++) { a = (a + text.charCodeAt(i)) % 65535; b = (b + a) % 65535; }
  return b.toString(16).padStart(4, '0') + a.toString(16).padStart(4, '0');
}
// f: session, seq, ctx, time, buttons, rx, ry, lx, ly, slot, pitch, yaw, roll, throttle, mask, events [[id, kind, arg]]
function encode(f) {
  const d = { session: '0a0b0c0d', seq: 1, ctx: 0, time: 0, buttons: 0, rx: 0, ry: 0, lx: 0, ly: 0, slot: 0, pitch: 0, yaw: 0, roll: 0, throttle: 0, mask: 0, events: [] };
  const v = Object.assign(d, f);
  const events = v.events.map(e => e[0] + ':' + e[1] + ':' + e[2]).join(',');
  const body = ['FCI1', v.session, v.seq, v.ctx, v.time, v.buttons, v.rx, v.ry, v.lx, v.ly, v.slot, v.pitch, v.yaw, v.roll, v.throttle, v.mask, events].join('|') + '|';
  return body + checksum(body) + '\n';
}
module.exports = { checksum, encode };
