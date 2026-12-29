using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text;
using System.Text.RegularExpressions;

// Input transport between the controller bridge and the Flight Control script in the game (protocol FCI1,
// see docs/IPC-PROTOCOL.md). Nothing here knows about gamepads or game actions: it frames, publishes and
// tracks what the game acknowledged, so the files can later be replaced by another channel.

struct IpcEvent {
    public int Id;
    public char Kind;      // 'T' D-pad tap that opens a wheel, 'S' encoder step
    public int Arg;
    public long IssuedAt;  // bridge clock, milliseconds
}

// The held state of the controls at one moment.
sealed class IpcSnapshot {
    public int Buttons, RightX, RightY, LeftX, LeftY, Slot = -1, Pitch, Yaw, Roll, Throttle, Mask;
    public IpcSnapshot Copy() { return (IpcSnapshot)MemberwiseClone(); }
}

sealed class IpcFrame {
    public string Session;
    public long Sequence, TimeMs;
    public int Context;
    public IpcSnapshot State = new IpcSnapshot();
    public List<IpcEvent> Events = new List<IpcEvent>();
}

static class IpcProtocol {
    public const string Magic = "FCI1";
    public const int MaxLength = 640, MaxEvents = 16, FieldCount = 18;
    public const int DpadMask = 1 | 2 | 4 | 8, StepCw = 1024, StepCcw = 2048;

    public static string Checksum(string text) {
        uint a = 0, b = 0;
        foreach (char c in text) { a = (a + (uint)(c & 0xFF)) % 65535; b = (b + a) % 65535; }
        return b.ToString("x4", CultureInfo.InvariantCulture) + a.ToString("x4", CultureInfo.InvariantCulture);
    }

    static string N(long value) { return value.ToString(CultureInfo.InvariantCulture); }

    public static string EncodeEvents(IList<IpcEvent> events) {
        return String.Join(",", events.Select(e => N(e.Id) + ":" + e.Kind + ":" + N(e.Arg)));
    }

    public static string Encode(string session, long sequence, int context, long timeMs, IpcSnapshot s, IList<IpcEvent> events) {
        string body = String.Join("|", new[] { Magic, session, N(sequence), N(context), N(timeMs), N(s.Buttons), N(s.RightX), N(s.RightY),
            N(s.LeftX), N(s.LeftY), N(s.Slot), N(s.Pitch), N(s.Yaw), N(s.Roll), N(s.Throttle), N(s.Mask), EncodeEvents(events) }) + "|";
        return body + Checksum(body) + "\n";
    }

    static readonly Regex Integer = new Regex(@"^-?[0-9]{1,15}$", RegexOptions.Compiled);
    static readonly Regex SessionId = new Regex(@"^[0-9a-f]{8}$", RegexOptions.Compiled);
    static readonly Regex Crc = new Regex(@"^[0-9a-f]{8}$", RegexOptions.Compiled);
    static readonly Regex EventText = new Regex(@"^([0-9]{1,9}):([TS]):(-?[0-9]{1,2})$", RegexOptions.Compiled);

    static bool Number(string text, long min, long max, out long value) {
        value = 0;
        return Integer.IsMatch(text) && Int64.TryParse(text, NumberStyles.AllowLeadingSign, CultureInfo.InvariantCulture, out value) && value >= min && value <= max;
    }

    public static bool TryParseEvents(string text, out List<IpcEvent> events) {
        events = new List<IpcEvent>();
        if (text.Length == 0) return true;
        string[] parts = text.Split(',');
        if (parts.Length > MaxEvents) return false;
        int previous = 0;
        foreach (string part in parts) {
            Match m = EventText.Match(part);
            if (!m.Success) return false;
            int id = Int32.Parse(m.Groups[1].Value, CultureInfo.InvariantCulture), arg = Int32.Parse(m.Groups[3].Value, CultureInfo.InvariantCulture);
            char kind = m.Groups[2].Value[0];
            if (id <= previous) return false;
            if (kind == 'T' && arg != 1 && arg != 2 && arg != 4 && arg != 8) return false;
            if (kind == 'S' && arg != 1 && arg != -1) return false;
            events.Add(new IpcEvent { Id = id, Kind = kind, Arg = arg });
            previous = id;
        }
        return true;
    }

    // reason: the first rule the record broke ("length", "terminator", "magic", "version", "fields", "number", "range", "events", "crc").
    public static bool TryParse(string text, out IpcFrame frame, out string reason) {
        frame = null; reason = null;
        if (text == null || text.Length == 0 || text.Length > MaxLength) { reason = "length"; return false; }
        if (text[text.Length - 1] != '\n') { reason = "terminator"; return false; }
        string line = text.Substring(0, text.Length - 1);
        if (line.IndexOf('\n') >= 0 || line.IndexOf('\r') >= 0) { reason = "terminator"; return false; }
        if (!line.StartsWith("FCI", StringComparison.Ordinal)) { reason = "magic"; return false; }
        if (!line.StartsWith(Magic + "|", StringComparison.Ordinal)) { reason = "version"; return false; }
        string[] f = line.Split('|');
        if (f.Length != FieldCount) { reason = "fields"; return false; }
        long[] v = new long[FieldCount];
        // seq ctx ms buttons rx ry lx ly slot pitch yaw roll throttle mask
        int[] index = { 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15 };
        long[] low = { 0, 0, 0, 0, -32768, -32768, -32768, -32768, -1, -1000, -1000, -1000, -1000, 0 };
        long[] high = { 2147483647L, 999999, 999999999999999L, 65535, 32768, 32768, 32768, 32768, 3, 1000, 1000, 1000, 1000, 31 };
        if (!SessionId.IsMatch(f[1])) { reason = "range"; return false; }
        for (int i = 0; i < index.Length; i++) {
            if (!Integer.IsMatch(f[index[i]])) { reason = "number"; return false; }
            if (!Number(f[index[i]], low[i], high[i], out v[index[i]])) { reason = "range"; return false; }
        }
        List<IpcEvent> events;
        if (!TryParseEvents(f[16], out events)) { reason = "events"; return false; }
        if (!Crc.IsMatch(f[17]) || Checksum(line.Substring(0, line.Length - f[17].Length)) != f[17]) { reason = "crc"; return false; }
        frame = new IpcFrame {
            Session = f[1], Sequence = v[2], Context = (int)v[3], TimeMs = v[4], Events = events,
            State = new IpcSnapshot { Buttons = (int)v[5], RightX = (int)v[6], RightY = (int)v[7], LeftX = (int)v[8], LeftY = (int)v[9], Slot = (int)v[10],
                Pitch = (int)v[11], Yaw = (int)v[12], Roll = (int)v[13], Throttle = (int)v[14], Mask = (int)v[15] }
        };
        return true;
    }
}

// What the game script reports back (fotg-wheel-ack.txt).
sealed class IpcReceiverStats {
    public string Session = "";
    public int Context, LastEvent;
    public long Sequence, Reads, Accepted, Malformed, BadCrc, Unsupported, OutOfOrder, DuplicateEvents;

    public static string Encode(IpcReceiverStats s) {
        string body = String.Join("|", new[] { "FCA1", s.Session, s.Context.ToString(CultureInfo.InvariantCulture), s.LastEvent.ToString(CultureInfo.InvariantCulture),
            s.Sequence.ToString(CultureInfo.InvariantCulture), s.Reads.ToString(CultureInfo.InvariantCulture), s.Accepted.ToString(CultureInfo.InvariantCulture),
            s.Malformed.ToString(CultureInfo.InvariantCulture), s.BadCrc.ToString(CultureInfo.InvariantCulture), s.Unsupported.ToString(CultureInfo.InvariantCulture),
            s.OutOfOrder.ToString(CultureInfo.InvariantCulture), s.DuplicateEvents.ToString(CultureInfo.InvariantCulture) }) + "|";
        return body + IpcProtocol.Checksum(body) + "\n";
    }
    public static bool TryParse(string text, out IpcReceiverStats stats) {
        stats = null;
        if (text == null || text.Length == 0 || text.Length > 300 || text[text.Length - 1] != '\n') return false;
        string line = text.Substring(0, text.Length - 1);
        string[] f = line.Split('|');
        if (f.Length != 13 || f[0] != "FCA1" || !Regex.IsMatch(f[1], "^[0-9a-f]{8}$") || !Regex.IsMatch(f[12], "^[0-9a-f]{8}$")) return false;
        if (IpcProtocol.Checksum(line.Substring(0, line.Length - f[12].Length)) != f[12]) return false;
        var n = new long[12];
        for (int i = 2; i < 12; i++) if (!Regex.IsMatch(f[i], "^[0-9]{1,15}$") || !Int64.TryParse(f[i], out n[i])) return false;
        stats = new IpcReceiverStats { Session = f[1], Context = (int)n[2], LastEvent = (int)n[3], Sequence = n[4], Reads = n[5], Accepted = n[6], Malformed = n[7],
            BadCrc = n[8], Unsupported = n[9], OutOfOrder = n[10], DuplicateEvents = n[11] };
        return true;
    }
}

enum IpcWriteMode { Direct, InPlace, Replace }

static class IpcWriter {
    // True when the frame was written. Never throws: a busy file only costs this attempt.
    public static bool Write(string path, string text, IpcWriteMode mode) {
        try {
            byte[] bytes = new UTF8Encoding(false).GetBytes(text);
            switch (mode) {
                case IpcWriteMode.Direct:
                    File.WriteAllBytes(path, bytes);
                    return true;
                case IpcWriteMode.InPlace:
                    using (var fs = new FileStream(path, FileMode.OpenOrCreate, FileAccess.Write, FileShare.ReadWrite | FileShare.Delete)) {
                        fs.Write(bytes, 0, bytes.Length);
                        fs.SetLength(bytes.Length);
                    }
                    return true;
                default: {
                    string temp = path + ".tmp";
                    File.WriteAllBytes(temp, bytes);
                    if (File.Exists(path)) File.Replace(temp, path, null);
                    else File.Move(temp, path);
                    return true;
                }
            }
        } catch (IOException) { return false; } catch (UnauthorizedAccessException) { return false; }
    }
}

sealed class IpcMetrics {
    public long Attempts, Written, Skipped, Failures, Retries, EventsIssued, EventsAcked, EventsExpired, EventsOverflow, EventsInvalidated, AckReads, AckRejected;
    readonly List<double> roundTrips = new List<double>();
    public void AddRoundTrip(double ms) { roundTrips.Add(ms); if (roundTrips.Count > 512) roundTrips.RemoveAt(0); }
    public double Percentile(double p) {
        if (roundTrips.Count == 0) return -1;
        var sorted = roundTrips.OrderBy(x => x).ToList();
        return sorted[Math.Min(sorted.Count - 1, (int)Math.Floor(p * sorted.Count))];
    }
    public int RoundTrips { get { return roundTrips.Count; } }
}

sealed class InputTransport {
    public const int HeartbeatMs = 100, EventLifetimeMs = 1500;
    public readonly string Session;
    public readonly IpcMetrics Metrics = new IpcMetrics();
    public IpcReceiverStats Receiver = new IpcReceiverStats();
    public IpcWriteMode Mode;
    public int Context { get; private set; }
    public long Sequence { get; private set; }
    readonly string inputPath, ackPath;
    readonly List<IpcEvent> pending = new List<IpcEvent>();
    int nextEventId = 1, previousSteps;
    string lastKey = "";
    long lastWriteAt = -1000000;
    DateTime ackWritten = DateTime.MinValue;
    readonly Func<long> unixMs;

    public InputTransport(string inputPath, string ackPath, IpcWriteMode mode, string session = null, Func<long> unixMs = null) {
        this.inputPath = inputPath; this.ackPath = ackPath; Mode = mode;
        Session = session ?? Guid.NewGuid().ToString("N").Substring(0, 8);
        this.unixMs = unixMs ?? (() => DateTimeOffset.UtcNow.ToUnixTimeMilliseconds());
    }

    public IList<IpcEvent> Pending { get { return pending; } }

    public void Enqueue(char kind, int arg, long now) {
        if (pending.Count >= IpcProtocol.MaxEvents) { pending.RemoveAt(0); Metrics.EventsOverflow++; }
        pending.Add(new IpcEvent { Id = nextEventId++, Kind = kind, Arg = arg, IssuedAt = now });
        Metrics.EventsIssued++;
    }

    // Focus lost, controller gone, dialog or mission changed: nothing pending may fire later in another context.
    public void Invalidate() {
        Metrics.EventsInvalidated += pending.Count;
        pending.Clear();
        Context = (Context + 1) % 1000000;
        previousSteps = 0;
        lastKey = "";   // the next tick writes at once
    }

    // Publishes the controls if they changed, or as a heartbeat. Returns true when a frame was written.
    public bool Publish(IpcSnapshot raw, long now) {
        IpcSnapshot s = raw.Copy();
        // Encoder steps arrive as button bits; they are events, so none is lost between two reads.
        int steps = s.Buttons & (IpcProtocol.StepCw | IpcProtocol.StepCcw);
        int rising = steps & ~previousSteps;
        if ((rising & IpcProtocol.StepCw) != 0) Enqueue('S', 1, now);
        if ((rising & IpcProtocol.StepCcw) != 0) Enqueue('S', -1, now);
        previousSteps = steps;
        s.Buttons &= ~(IpcProtocol.StepCw | IpcProtocol.StepCcw);
        for (int i = pending.Count - 1; i >= 0; i--)
            if (now - pending[i].IssuedAt > EventLifetimeMs) { pending.RemoveAt(i); Metrics.EventsExpired++; }
        string key = String.Join("|", new[] { s.Buttons, s.RightX, s.RightY, s.LeftX, s.LeftY, s.Slot, s.Pitch, s.Yaw, s.Roll, s.Throttle, s.Mask }.Select(x => x.ToString(CultureInfo.InvariantCulture)))
            + "#" + Context + "#" + IpcProtocol.EncodeEvents(pending);
        if (key == lastKey && now - lastWriteAt < HeartbeatMs) { Metrics.Skipped++; return false; }
        string frame = IpcProtocol.Encode(Session, ++Sequence, Context, unixMs(), s, pending);
        Metrics.Attempts++;
        bool ok = IpcWriter.Write(inputPath, frame, Mode);
        if (!ok) { Metrics.Retries++; ok = IpcWriter.Write(inputPath, frame, Mode); }
        if (!ok) { Metrics.Failures++; return false; }
        Metrics.Written++;
        lastKey = key; lastWriteAt = now;
        return true;
    }

    // Reads the game's acknowledgement; acknowledged events leave the queue and their round trip is recorded.
    public void ReadAck(long now) {
        try {
            if (!File.Exists(ackPath)) return;
            DateTime written = File.GetLastWriteTimeUtc(ackPath);
            if (written == ackWritten) return;
            string text;
            using (var fs = new FileStream(ackPath, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete))
            using (var reader = new StreamReader(fs, Encoding.ASCII)) text = reader.ReadToEnd();
            ackWritten = written;
            Metrics.AckReads++;
            IpcReceiverStats stats;
            if (!IpcReceiverStats.TryParse(text, out stats)) { Metrics.AckRejected++; return; }
            if (stats.Session != Session) return;
            Receiver = stats;
            if (stats.Context != Context) return;
            for (int i = pending.Count - 1; i >= 0; i--)
                if (pending[i].Id <= stats.LastEvent) { Metrics.AddRoundTrip(now - pending[i].IssuedAt); pending.RemoveAt(i); Metrics.EventsAcked++; }
        } catch (IOException) { } catch (UnauthorizedAccessException) { }
    }

    public string Summary() {
        IpcMetrics m = Metrics;
        return "session " + Session + ", mode " + Mode + ": frames " + m.Written + " written / " + m.Attempts + " attempted / " + m.Skipped + " skipped, "
            + m.Retries + " retries, " + m.Failures + " failed; events " + m.EventsIssued + " issued, " + m.EventsAcked + " acknowledged, " + m.EventsExpired + " expired, "
            + m.EventsOverflow + " overflowed, " + m.EventsInvalidated + " invalidated; ack round trip median " + Fmt(m.Percentile(.5)) + " ms, p95 " + Fmt(m.Percentile(.95)) + " ms (" + m.RoundTrips + " samples); "
            + "game: reads " + Receiver.Reads + ", accepted " + Receiver.Accepted + ", malformed " + Receiver.Malformed + ", bad checksum " + Receiver.BadCrc + ", unsupported " + Receiver.Unsupported
            + ", out of order " + Receiver.OutOfOrder + ", duplicate events " + Receiver.DuplicateEvents;
    }
    static string Fmt(double v) { return v < 0 ? "n/a" : v.ToString("0.0", CultureInfo.InvariantCulture); }

    // Removes this session's files when the bridge exits normally, so a later game start cannot read a leftover.
    public void Close() {
        try { if (File.Exists(inputPath)) File.Delete(inputPath); } catch (IOException) { } catch (UnauthorizedAccessException) { }
        try { if (File.Exists(inputPath + ".tmp")) File.Delete(inputPath + ".tmp"); } catch (IOException) { } catch (UnauthorizedAccessException) { }
    }
}

// Canonical frames shared with the Lua tests (scripts/test-ipc.cjs): valid ones with the values they must decode to,
// and invalid ones with the rule they must be rejected for.
static class IpcFixtures {
    sealed class Item { public string Name, Text, Reason; public bool Valid; public IpcFrame Frame; }

    static string Fix(string frame, int field, string value) {
        string[] f = frame.TrimEnd('\n').Split('|');
        f[field] = value;
        string body = String.Join("|", f.Take(17)) + "|";
        return body + IpcProtocol.Checksum(body) + "\n";
    }
    static string Json(string s) { return "\"" + s.Replace("\\", "\\\\").Replace("\"", "\\\"").Replace("\n", "\\n").Replace("\r", "\\r") + "\""; }

    static List<Item> Build() {
        var items = new List<Item>();
        var snap = new IpcSnapshot { Buttons = 4096, RightX = -32768, RightY = 32768, LeftX = 123, LeftY = -456, Slot = 2, Pitch = 500, Yaw = -250, Roll = 1000, Throttle = -1000, Mask = 15 };
        var events = new List<IpcEvent> { new IpcEvent { Id = 5, Kind = 'T', Arg = 4 }, new IpcEvent { Id = 6, Kind = 'S', Arg = -1 }, new IpcEvent { Id = 9, Kind = 'S', Arg = 1 } };
        string full = IpcProtocol.Encode("0a1b2c3d", 41, 7, 1798000000000L, snap, events);
        IpcFrame parsed; string why;
        Action<string, string> valid = (name, text) => { if (!IpcProtocol.TryParse(text, out parsed, out why)) throw new InvalidOperationException(name + ": " + why); items.Add(new Item { Name = name, Text = text, Valid = true, Frame = parsed }); };
        Action<string, string, string> invalid = (name, text, reason) => {
            if (IpcProtocol.TryParse(text, out parsed, out why) || why != reason) throw new InvalidOperationException(name + ": expected " + reason + ", got " + why);
            items.Add(new Item { Name = name, Text = text, Reason = reason });
        };
        valid("full frame with events", full);
        valid("idle frame", IpcProtocol.Encode("ffffffff", 0, 0, 0, new IpcSnapshot(), new IpcEvent[0]));
        valid("extreme values", IpcProtocol.Encode("00000000", 2147483647L, 999999, 999999999999999L, new IpcSnapshot { Buttons = 65535, RightX = 32768, RightY = -32768, LeftX = 32768, LeftY = -32768, Slot = 3, Pitch = -1000, Yaw = 1000, Roll = -1000, Throttle = 1000, Mask = 31 }, new IpcEvent[0]));
        var sixteen = Enumerable.Range(1, 16).Select(i => new IpcEvent { Id = i, Kind = 'T', Arg = 1 }).ToList();
        valid("sixteen events", IpcProtocol.Encode("12345678", 3, 0, 5, new IpcSnapshot(), sixteen));
        for (int cut = 0; cut < full.Length; cut++) invalid("truncated at byte " + cut, full.Substring(0, cut), cut == 0 ? "length" : "terminator");
        invalid("no terminator", full.TrimEnd('\n'), "terminator");
        invalid("carriage return", full.TrimEnd('\n') + "\r\n", "terminator");
        invalid("two records", full + full, "terminator");
        invalid("older unversioned record", "12|4096|0|0|0|0|0|1798000000000|3|0\n", "magic");
        invalid("newer version", full.Replace("FCI1", "FCI2"), "version");
        invalid("extra field", full.TrimEnd('\n') + "|0\n", "fields");
        invalid("missing field", new Regex(@"\|0\|").Replace(Fix(full, 15, "0"), "|", 1), "fields");
        invalid("oversized", "FCI1|" + new string('9', 700) + "\n", "length");
        invalid("negative sequence", Fix(full, 2, "-1"), "range");
        invalid("buttons too large", Fix(full, 5, "65536"), "range");
        invalid("axis too large", Fix(full, 11, "1001"), "range");
        invalid("mask too large", Fix(full, 15, "32"), "range");
        invalid("slot too large", Fix(full, 10, "4"), "range");
        invalid("session not hex", Fix(full, 1, "0a1b2c3z"), "range");
        invalid("number with letters", Fix(full, 6, "12x"), "number");
        invalid("number with decimal", Fix(full, 6, "1.5"), "number");
        invalid("empty number", Fix(full, 8, ""), "number");
        invalid("number with plus sign", Fix(full, 8, "+5"), "number");
        invalid("event unknown kind", Fix(full, 16, "1:X:1"), "events");
        invalid("event bad direction", Fix(full, 16, "1:T:3"), "events");
        invalid("event bad step", Fix(full, 16, "1:S:2"), "events");
        invalid("event ids not rising", Fix(full, 16, "4:T:1,4:T:2"), "events");
        invalid("event id zero", Fix(full, 16, "0:T:1"), "events");
        invalid("seventeen events", Fix(full, 16, String.Join(",", Enumerable.Range(1, 17).Select(i => i + ":T:1"))), "events");
        string changed = full.Replace("|500|", "|501|");
        invalid("changed value, old checksum", changed, "crc");
        invalid("changed checksum", full.Substring(0, full.Length - 2) + (full[full.Length - 2] == '0' ? "1" : "0") + "\n", "crc");
        return items;
    }

    public static string ToJson() {
        var sb = new StringBuilder("[\n");
        var items = Build();
        for (int i = 0; i < items.Count; i++) {
            Item it = items[i];
            sb.Append("  {\"name\":" + Json(it.Name) + ",\"text\":" + Json(it.Text) + ",\"valid\":" + (it.Valid ? "true" : "false"));
            if (it.Valid) {
                IpcFrame f = it.Frame; IpcSnapshot s = f.State;
                sb.Append(",\"session\":" + Json(f.Session) + ",\"seq\":" + f.Sequence + ",\"ctx\":" + f.Context + ",\"time\":" + f.TimeMs + ",\"buttons\":" + s.Buttons + ",\"rx\":" + s.RightX + ",\"ry\":" + s.RightY
                    + ",\"lx\":" + s.LeftX + ",\"ly\":" + s.LeftY + ",\"slot\":" + s.Slot + ",\"pitch\":" + s.Pitch + ",\"yaw\":" + s.Yaw + ",\"roll\":" + s.Roll + ",\"throttle\":" + s.Throttle + ",\"mask\":" + s.Mask
                    + ",\"events\":[" + String.Join(",", f.Events.Select(e => "[" + e.Id + "," + Json(e.Kind.ToString()) + "," + e.Arg + "]")) + "]");
            } else sb.Append(",\"reason\":" + Json(it.Reason));
            sb.Append(i + 1 < items.Count ? "},\n" : "}\n");
        }
        return sb.Append("]\n").ToString();
    }
}

static class IpcSelfTest {
    static bool Fail(string what, out string detail) { detail = what; return false; }

    public static bool Run(out string detail) {
        detail = null;
        string temp = Path.Combine(Path.GetTempPath(), "fc-ipc-selftest-" + Guid.NewGuid().ToString("N"));
        Directory.CreateDirectory(temp);
        try {
            IpcFixtures.ToJson();   // builds every fixture and checks each against the C# parser
            string input = Path.Combine(temp, "in.txt"), ack = Path.Combine(temp, "ack.txt");
            long fakeNow = 1000;

            // Round trip, and every write method leaves exactly the frame it was given.
            foreach (IpcWriteMode mode in new[] { IpcWriteMode.Direct, IpcWriteMode.InPlace, IpcWriteMode.Replace }) {
                var t = new InputTransport(input, ack, mode, "0a0b0c0d", () => 42);
                if (!t.Publish(new IpcSnapshot { Buttons = 4096 }, 0) || !t.Publish(new IpcSnapshot { Buttons = 8192, Pitch = 10, Mask = 1 }, 25)) return Fail("publish wrote nothing (" + mode + ")", out detail);
                IpcFrame f; string why;
                if (!IpcProtocol.TryParse(File.ReadAllText(input), out f, out why) || f.State.Buttons != 8192 || f.State.Pitch != 10 || f.Sequence != 2 || f.TimeMs != 42)
                    return Fail("round trip failed (" + mode + "): " + why, out detail);
                if (File.Exists(input + ".tmp")) return Fail("temp file left behind (" + mode + ")", out detail);
                t.Close();
                if (File.Exists(input)) return Fail("input file not removed on close", out detail);
            }

            // Publication policy: idle is a heartbeat every 100 ms, a change is written at once.
            var p = new InputTransport(input, ack, IpcWriteMode.Direct, "0a0b0c0d");
            var idle = new IpcSnapshot();
            int writes = 0;
            for (long now = 0; now < 1000; now += 25) if (p.Publish(idle, now)) writes++;
            if (writes != 10) return Fail("idle publication was " + writes + " frames per second, expected 10", out detail);
            long before = p.Sequence;
            if (!p.Publish(new IpcSnapshot { Buttons = 4096 }, 1000)) return Fail("a change was not written at once", out detail);
            if (p.Sequence != before + 1) return Fail("sequence did not rise by one", out detail);
            if (!p.Publish(idle, 1025) || p.Publish(idle, 1050)) return Fail("changes and returning to idle are not written once each", out detail);

            // Events: tap and encoder steps are ordered, stay until acknowledged, and step bits never reach the held mask.
            var e = new InputTransport(input, ack, IpcWriteMode.Direct, "0a0b0c0d");
            e.Publish(idle, 0);
            e.Enqueue('T', 4, 10);
            e.Publish(new IpcSnapshot { Buttons = IpcProtocol.StepCw }, 25);
            e.Publish(new IpcSnapshot(), 50);
            e.Publish(new IpcSnapshot { Buttons = IpcProtocol.StepCcw }, 75);
            IpcFrame frame; string reason;
            if (!IpcProtocol.TryParse(File.ReadAllText(input), out frame, out reason)) return Fail("event frame invalid: " + reason, out detail);
            if (frame.State.Buttons != 0 || String.Join(",", frame.Events.Select(x => x.Id + x.Kind.ToString() + x.Arg)) != "1T4,2S1,3S-1") return Fail("events wrong: " + IpcProtocol.EncodeEvents(frame.Events), out detail);
            e.Publish(new IpcSnapshot { Buttons = IpcProtocol.StepCcw }, 100);   // still held: no second step
            if (e.Pending.Count != 3) return Fail("a held encoder bit made a second step", out detail);
            // Acknowledge the first two; a different session's acknowledgement is ignored.
            File.WriteAllText(ack, IpcReceiverStats.Encode(new IpcReceiverStats { Session = "99999999", Context = 0, LastEvent = 3 }));
            e.ReadAck(200);
            if (e.Pending.Count != 3) return Fail("another session's acknowledgement was used", out detail);
            File.WriteAllText(ack, IpcReceiverStats.Encode(new IpcReceiverStats { Session = "0a0b0c0d", Context = 0, LastEvent = 2 }));
            File.SetLastWriteTimeUtc(ack, DateTime.UtcNow.AddSeconds(5));
            e.ReadAck(300);
            if (e.Pending.Count != 1 || e.Pending[0].Id != 3 || e.Metrics.EventsAcked != 2) return Fail("acknowledged events were not retired", out detail);
            // Expiry, overflow and invalidation.
            e.Publish(new IpcSnapshot(), 5000);
            if (e.Pending.Count != 0 || e.Metrics.EventsExpired != 1) return Fail("an old event was not expired", out detail);
            for (int i = 0; i < 20; i++) e.Enqueue('S', 1, 6000);
            if (e.Pending.Count != IpcProtocol.MaxEvents || e.Metrics.EventsOverflow != 4) return Fail("event queue is not bounded", out detail);
            int context = e.Context;
            e.Invalidate();
            if (e.Pending.Count != 0 || e.Context != context + 1) return Fail("invalidate kept events or the context", out detail);
            if (!e.Publish(new IpcSnapshot(), 6025)) return Fail("invalidate did not publish at once", out detail);

            // Unreadable acknowledgements and a locked input file never throw or hang.
            File.WriteAllText(ack, "garbage");
            File.SetLastWriteTimeUtc(ack, DateTime.UtcNow.AddSeconds(9));
            e.ReadAck(7000);
            if (e.Metrics.AckRejected != 1) return Fail("a bad acknowledgement was not counted", out detail);
            using (var locked = new FileStream(input, FileMode.OpenOrCreate, FileAccess.ReadWrite, FileShare.None)) {
                long fails = e.Metrics.Failures;
                if (e.Publish(new IpcSnapshot { Buttons = 1 }, 8000) || e.Metrics.Failures != fails + 1) return Fail("a locked file was not reported as a failure", out detail);
            }
            if (!e.Publish(new IpcSnapshot { Buttons = 1 }, 8025)) return Fail("publishing did not recover after the lock", out detail);

            // Acknowledgement round trip.
            var s = new IpcReceiverStats { Session = "0a0b0c0d", Context = 3, LastEvent = 12, Sequence = 99, Reads = 5, Accepted = 4, Malformed = 1 };
            IpcReceiverStats back;
            if (!IpcReceiverStats.TryParse(IpcReceiverStats.Encode(s), out back) || back.LastEvent != 12 || back.Malformed != 1) return Fail("acknowledgement record did not round trip", out detail);
            if (IpcReceiverStats.TryParse(IpcReceiverStats.Encode(s).Replace("|99|", "|98|"), out back)) return Fail("a damaged acknowledgement was accepted", out detail);
            return true;
        } catch (Exception ex) { detail = ex.GetType().Name + ": " + ex.Message; return false; }
        finally { try { Directory.Delete(temp, true); } catch { } }
    }
}
