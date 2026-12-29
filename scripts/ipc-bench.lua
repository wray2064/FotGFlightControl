-- Measurement probe for the input transport, run inside the real engine by scripts/IpcBench.ps1.
-- It reads the bridge's input file on every main-menu frame with the shipped strict parser and counts what it sees.
--PARSER--
local counts = { reads = 0, nofile = 0, ok = 0, bad = 0, torn = 0, crc = 0, other = 0, first = nil, last = nil, seen = 0, back = 0 }
local started, written = os.clock(), -1
local function report(force)
    local now = os.clock()
    if not force and now - written < 1 then return end
    written = now
    local file = cf.openFile("fotg-bench.txt", "w", "data/players")
    if file and file:isValid() then
        file:write(string.format("ready=1|t=%.2f|reads=%d|nofile=%d|ok=%d|bad=%d|torn=%d|crc=%d|other=%d|first=%s|last=%s|seen=%d|back=%d\n",
            now - started, counts.reads, counts.nofile, counts.ok, counts.bad, counts.torn, counts.crc, counts.other,
            tostring(counts.first), tostring(counts.last), counts.seen, counts.back))
        file:close()
    end
end
engine.addHook("On Frame", function()
    counts.reads = counts.reads + 1
    local file = cf.openFile("fotg-wheel-input.txt", "r", "data/players")
    if not file or not file:isValid() then counts.nofile = counts.nofile + 1; report(); return end
    local okread, body = pcall(function() return file:read("*a") end)
    file:close()
    if not okread or type(body) ~= "string" then counts.nofile = counts.nofile + 1; report(); return end
    local ok, frame, reason = pcall(ipc_parse, body)
    if ok and frame then
        counts.ok = counts.ok + 1
        if not counts.first then counts.first = frame.seq end
        if counts.last and frame.seq < counts.last then counts.back = counts.back + 1 end
        if frame.seq ~= counts.last then counts.seen = counts.seen + 1 end
        counts.last = frame.seq
    else
        counts.bad = counts.bad + 1
        if reason == "length" or reason == "terminator" or reason == "fields" then counts.torn = counts.torn + 1
        elseif reason == "crc" then counts.crc = counts.crc + 1
        else counts.other = counts.other + 1 end
    end
    report()
end, { State = "GS_STATE_MAIN_MENU" })
report(true)
