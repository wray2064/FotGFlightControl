-- Fate of the Galaxy Gamepad Wheel, for FotG 1.1.0 through 1.1.3 / FSO 26.0.1.
-- Additive HUD/input script. It does not replace FotG's own scripts or tables.

FotGWheel = {
    mode = nil,
    page = 1,
    selected = nil,
    stick_ready = false,
    power_values = nil,
    power_selected = nil,
    power_edit = false,
    power_adjust_time = 0,
    power_adjust_direction = 0,
    power_adjust_armed = false,
    power_nav_ready = false,
    power_pending = nil,
    shield_values = nil,
    shield_selected = nil,
    shield_pending = nil,
    prior_buttons = 0,
    input_sequence = nil,
    ipc = nil,
    hold_elapsed = {},
    hold_fired = {},
    input_age = 10,
    input = { buttons = 0, rx = 0, ry = 0, lx = 0, ly = 0, axis_mask = 0 },
    comm_open_requested = false,
    comm_wait = 0,
    comm_signature = nil,
    pending_actions = {},
    confirm_depart = nil,
    target_mode = "enemy",
    message = nil,
    message_age = 0,
    state = "GS_STATE_MAIN_MENU",
    dialog_depth = 0,
    mission_key = "none",
    mission_key_sequence = 0,
    axes_applied_state = nil,
    telemetry_sequence = 0,
    vr_gauge = nil,
    vr_art = nil,
    vr_image_ok = 0,
    vr_image_fail = 0,
    vr_draws = 0,
    vr_debug_elapsed = 0
}

local W = FotGWheel
local D_UP, D_DOWN, D_LEFT, D_RIGHT = 1, 2, 4, 8
local B_L3, B_R3 = 64, 128
local B_LB, B_RB, B_A, B_B, B_X, B_Y = 256, 512, 4096, 8192, 16384, 32768
-- An encoder (or any pair of buttons) turned either way moves the highlight round an open wheel.
local B_STEP_CW, B_STEP_CCW = 1024, 2048
-- Flight Control's own axis processing ("precision" flight axes): the bridge shapes the axes (calibration, dead zone,
-- curve) and this script steers the ship with the result. The mask says which axes are valid right now.
local A_PITCH, A_YAW, A_ROLL, A_ABS, A_REL = 1, 2, 4, 8, 16
local CM_NORMAL = FLIGHT_CONTROL_NORMAL or NORMAL_CONTROLS
local CM_STEERING = FLIGHT_CONTROL_LUA_STEERING or LUA_STEERING_CONTROLS
local CM_FULL = FLIGHT_CONTROL_LUA_FULL or LUA_FULL_CONTROLS
local HOLD_FLAGS = { A=B_A, B=B_B, X=B_X, LB=B_LB, RB=B_RB, L3=B_L3, R3=B_R3 }
-- Buttons with a configurable quick-press action, in a fixed order.
local TAP_BUTTONS = { { "A", B_A }, { "B", B_B }, { "X", B_X }, { "Y", B_Y },
    { "LB", B_LB }, { "RB", B_RB }, { "L3", B_L3 }, { "R3", B_R3 } }
local PI = math.pi
local SECTORS = 8
local BUTTON_MODE_NORMAL = BUTTON_CONTROL_NORMAL
local BUTTON_MODE_ADDITIVE = BUTTON_CONTROL_LUA_ADDITIVE
local TARGET_ACTIONS = {
    all = "TARGET_NEXT",
    enemy = "TARGET_NEXT_CLOSEST_HOSTILE",
    friend = "TARGET_NEXT_CLOSEST_FRIENDLY"
}
-- Every action a face button, bumper or stick click can run on a quick press or
-- a long press. native: a game control sent through the control system.
-- script: handled by W:execute. run: a function. held: repeats every frame while
-- the button is down (such actions take no long press). The Flight Control
-- Console offers the same ids; anything else in the config is ignored.
local BUTTON_ACTIONS = {
    none = {},
    target_reticle = { native = "TARGET_SHIP_IN_RETICLE" },
    target_attacker = { native = "TARGET_CLOSEST_SHIP_ATTACKING_SELF" },
    target_next = { run = function(self) self:queue_action(TARGET_ACTIONS[self.target_mode] or TARGET_ACTIONS.enemy) end },
    target_nearest_enemy = { script = true },
    target_nearest_friendly = { native = "TARGET_NEXT_CLOSEST_FRIENDLY" },
    target_targets_target = { native = "TARGET_TARGETS_TARGET" },
    target_newest = { native = "TARGET_NEWEST_SHIP" },
    target_next_bomb = { native = "TARGET_NEXT_BOMB" },
    target_clear = { script = true },
    target_subsystem_toggle = { script = true },
    target_subsystem_reticle = { script = true },
    toggle_targeting_computer = { script = true },
    target_next_subsystem = { native = "TARGET_NEXT_SUBOBJECT" },
    toggle_mouse_mode = { run = function(self)
        self.mission_key = "mouse_mode"
        self.mission_key_sequence = self.mission_key_sequence + 1
        self:publish_state()
    end },
    link_guns = { run = function(self)
        self.mission_key = "link_guns"
        self.mission_key_sequence = self.mission_key_sequence + 1
        self:publish_state()
    end },
    link_torpedoes = { run = function(self)
        self.mission_key = "link_torpedoes"
        self.mission_key_sequence = self.mission_key_sequence + 1
        self:publish_state()
    end },
    target_live_turret = { script = true },
    match_speed = { script = true },
    cycle_secondary = { native = "CYCLE_SECONDARY" },
    cycle_primary = { native = "CYCLE_NEXT_PRIMARY" },
    cycle_ship_mode = { run = function(self) self:cycle_ship_mode() end },
    third_gun = { held = true, run = function(self) self:fire_third_bank() end },
    afterburner = { held = true, native = "AFTERBURNER" },
    countermeasure = { native = "LAUNCH_COUNTERMEASURE" },
    shields_max = { script = true },
    weapons_max = { script = true },
    engines_max = { script = true },
    balance_energy = { script = true },
    shield_equalize = { script = true },
    transfer_shields = { script = true },
    transfer_weapons = { script = true },
    increase_weapons = { native = "INCREASE_WEAPON" },
    decrease_weapons = { native = "DECREASE_WEAPON" },
    increase_shields = { native = "INCREASE_SHIELD" },
    decrease_shields = { native = "DECREASE_SHIELD" },
    increase_engines = { native = "INCREASE_ENGINE" },
    decrease_engines = { native = "DECREASE_ENGINE" },
    max_throttle = { native = "MAX_THROTTLE" },
    zero_throttle = { native = "ZERO_THROTTLE" },
    view_chase = { native = "VIEW_CHASE" },
    view_external = { native = "VIEW_EXTERNAL" },
    toggle_hud = { native = "TOGGLE_HUD" },
    radar_range = { native = "RADAR_RANGE_CYCLE" },
    nav_cycle = { native = "NAV_CYCLE" },
    auto_pilot = { native = "AUTO_PILOT_TOGGLE" },
    boarding_task = { script = true }
}
-- Quick-press actions when the config names none: the 1.0 layout.
local TAP_DEFAULTS = {
    A = "target_reticle", B = "target_attacker", X = "target_next", Y = "third_gun",
    LB = "cycle_secondary", RB = "cycle_primary", L3 = "match_speed", R3 = "target_next_subsystem"
}

local function down(buttons, flag)
    return math.floor(buttons / flag) % 2 == 1
end

local function clipped(value, low, high)
    return math.max(low, math.min(high, value))
end

local function player_ship()
    if not FotG or not FotG.GetPlayerShip then return nil end
    local ship = FotG:GetPlayerShip()
    if not ship or not ship:isValid() or ship:getBreedName() ~= "Ship" then return nil end
    if ship:isDying() then return nil end
    return ship
end

local function target_ship(player)
    local target = player and player.Target
    if target and target:isValid() and target:getBreedName() == "Ship"
        and not target:isDying() then return target end
    return nil
end

local function active_subsystem(player)
    local subsystem = player and player.TargetSubsystem
    if subsystem and subsystem:isValid() then return subsystem end
    return nil
end

local function has_targetable_subsystem(ship, turret_only)
    if not ship then return false end
    for subsystem in ship:getSubsystemList() do
        if subsystem and subsystem:isValid() and subsystem.Targetable
            and subsystem.HitpointsLeft > 0
            and (not turret_only or subsystem:isTurret()) then return true end
    end
    return false
end

local function mission_name()
    local ok, name = pcall(mn.getMissionFilename)
    return ok and tostring(name or "") or ""
end

local function is_flight_state(state)
    if state ~= "GS_STATE_GAME_PLAY" then return false end
    local mission = string.lower(mission_name())
    -- FotG's campaign interface missions use the gameplay state but need a cursor.
    if string.find(mission, "_spc__gcw_intro", 1, true)
        or string.find(mission, "_spc__gcw_0", 1, true) then
        return false
    end
    return true
end

local function players_file(name)
    local body
    pcall(function()
        local file = cf.openFile(name, "r", "data/players")
        if file and file:isValid() then body = file:read("*a") end
        if file then file:close() end
    end)
    return type(body) == "string" and body or ""
end

-- True when the Console applied HOTAS game bindings. They live in the "default" preset, so the
-- gamepad presets below must not replace it. The files only change while the game is closed.
function W:hotas_bindings_applied()
    if self.hotas_applied == nil then
        local state = players_file("fotg-hotas-state.hotas")
        self.hotas_applied = state:find('"Active":true', 1, true) ~= nil
            and (state:find('"AppliedSlots":["', 1, true) ~= nil
                or players_file("fotg-hotas-virtual.map"):find('"Flight":{', 1, true) ~= nil)
    end
    return self.hotas_applied
end

function W:ensure_flight_axes()
    local config = FotGWheelConfig or {}
    local presets = { classic = "FotG Classic Native", classic_inverted = "FotG Classic Inverted", custom = "FotG Custom" }
    local preset = presets[config.flight_axes]
    if not preset then return end
    if not ui or not ui.ControlConfig then return end
    if self:hotas_bindings_applied() then preset = "default" end
    -- A Custom preset missing from the control table (for example after a repair that
    -- predates it) falls back to Classic once instead of retrying every frame.
    if preset == "FotG Custom" and self.custom_axes_missing then preset = "FotG Classic Native" end
    -- A saved pilot can still report this preset name while retaining axis
    -- bindings from an earlier build. Apply once on each menu/flight entry.
    if self.axes_applied_state ~= self.state
        or ui.ControlConfig.getCurrentPreset() ~= preset then
        if ui.ControlConfig.usePreset(preset) then
            self.axes_applied_state = self.state
            self:publish_state()
        elseif preset == "FotG Custom" and is_flight_state(self.state) then
            -- usePreset also fails before a pilot is loaded (pilot selection), so only a
            -- failure in flight means the preset is missing from the control table.
            self.custom_axes_missing = true
            self:notice("Custom axes not found: using Classic. Save Wheel in Configure.")
        end
    end
end

function W:publish_state()
    self.telemetry_sequence = self.telemetry_sequence + 1
    local kind = is_flight_state(self.state) and self.dialog_depth == 0 and "FLIGHT" or "MENU"
    local axis_names = {}
    for _, action in ipairs({ "JOY_HEADING_AXIS", "JOY_PITCH_AXIS",
            "JOY_BANK_AXIS", "JOY_REL_THROTTLE_AXIS" }) do
        local binding = io.Keybinding[action]
        local ok, name = pcall(function()
            return binding and binding:getInputName(true) or ""
        end)
        axis_names[#axis_names + 1] = ok and tostring(name or ""):gsub("[|,]", "/") or "?"
    end
    local body = kind .. "|" .. self.state .. "|" .. mission_name()
        .. "|wheel=" .. (self.mode and "1" or "0")
        .. "|" .. tostring(self.telemetry_sequence)
        .. "|dialog=" .. tostring(self.dialog_depth)
        .. "|missionkey=" .. self.mission_key
        .. "|missionseq=" .. tostring(self.mission_key_sequence)
        .. "|preset=" .. tostring(ui and ui.ControlConfig and ui.ControlConfig.getCurrentPreset() or "")
        .. "|axes=" .. (self.axes_applied_state == self.state and "applied" or "pending")
        .. "|binds=" .. table.concat(axis_names, ",")
        .. "|control=" .. tostring(ba.setControlMode())
        .. "|vr=" .. (gr.isVR() and "1" or "0")
        .. "|gauge=" .. (self.vr_gauge and "1" or "0")
        .. "|draws=" .. tostring(self.vr_draws)
        .. "|art=" .. (self.vr_art and tostring(self.vr_art.wheel:getFilename()) or "none")
        .. "|images=" .. tostring(self.vr_image_ok) .. "/" .. tostring(self.vr_image_fail)
    local file = cf.openFile("fotg-wheel-state.txt", "w", "data/players")
    if file and file:isValid() then
        file:write(body)
        file:close()
    end
end

local function wheel_stick(input)
    local rx, ry = input.rx or 0, input.ry or 0
    local lx, ly = input.lx or 0, input.ly or 0
    if lx * lx + ly * ly > rx * rx + ry * ry then
        return lx, ly
    end
    return rx, ry
end

-- ---- Input transport (protocol FCI1; docs/IPC-PROTOCOL.md) ----
-- The bridge program writes one checksummed line per change, and at least every 100 ms. A record is used only if it is
-- complete and valid; anything else is dropped and counted, never read as a shorter record.
-- IPC-PARSER-BEGIN
local IPC_MAGIC, IPC_MAX_LENGTH, IPC_MAX_EVENTS = "FCI1", 640, 16

local function ipc_checksum(text)
    local a, b = 0, 0
    for i = 1, #text do
        a = (a + string.byte(text, i)) % 65535
        b = (b + a) % 65535
    end
    return string.format("%04x%04x", b, a)
end

-- A plain integer of at most 15 digits inside [low, high], or nil.
local function ipc_int(text, low, high)
    local digits = string.match(text, "^%-?(%d+)$")
    if not digits or #digits > 15 then return nil end
    local value = tonumber(text)
    if not value or value < low or value > high then return nil end
    return value
end

local function ipc_split(line, parts)
    local from, out = 1, {}
    while true do
        local at = string.find(line, "|", from, true)
        if not at then out[#out + 1] = string.sub(line, from); break end
        out[#out + 1] = string.sub(line, from, at - 1)
        from = at + 1
        if #out > parts then break end
    end
    return out
end

local function ipc_events(text)
    local events = {}
    if text == "" then return events end
    local previous, count = 0, 0
    local from = 1
    while true do
        local at = string.find(text, ",", from, true)
        local piece = string.sub(text, from, at and at - 1 or #text)
        count = count + 1
        if count > IPC_MAX_EVENTS then return nil end
        local id, kind, arg = string.match(piece, "^(%d+):([TS]):(%-?%d+)$")
        if not id or #id > 9 or #arg > 3 or (string.sub(arg, 1, 1) == "-" and #arg > 3) then return nil end
        id, arg = tonumber(id), tonumber(arg)
        if not id or not arg or id <= previous then return nil end
        if kind == "T" and arg ~= 1 and arg ~= 2 and arg ~= 4 and arg ~= 8 then return nil end
        if kind == "S" and arg ~= 1 and arg ~= -1 then return nil end
        events[#events + 1] = { id = id, kind = kind, arg = arg }
        previous = id
        if not at then break end
        from = at + 1
    end
    return events
end

-- Returns the decoded frame, or nil and the first rule it broke:
-- "length", "terminator", "magic", "version", "fields", "number", "range", "events" or "crc".
local function ipc_parse(text)
    if type(text) ~= "string" or #text == 0 or #text > IPC_MAX_LENGTH then return nil, "length" end
    if string.sub(text, -1) ~= "\n" then return nil, "terminator" end
    local line = string.sub(text, 1, -2)
    if string.find(line, "[\r\n]") then return nil, "terminator" end
    if string.sub(line, 1, 3) ~= "FCI" then return nil, "magic" end
    if string.sub(line, 1, 5) ~= IPC_MAGIC .. "|" then return nil, "version" end
    local f = ipc_split(line, 18)
    if #f ~= 18 then return nil, "fields" end
    if #f[2] ~= 8 or not string.match(f[2], "^[0-9a-f]+$") then return nil, "range" end
    -- seq ctx ms buttons rx ry lx ly slot pitch yaw roll throttle mask
    local low  = { 0, 0, 0, 0, -32768, -32768, -32768, -32768, -1, -1000, -1000, -1000, -1000, 0 }
    local high = { 2147483647, 999999, 999999999999999, 65535, 32768, 32768, 32768, 32768, 3, 1000, 1000, 1000, 1000, 31 }
    local v = {}
    for i = 1, 14 do
        local text_i = f[i + 2]
        if not string.match(text_i, "^%-?%d+$") or #string.gsub(text_i, "^%-", "") > 15 then return nil, "number" end
        v[i] = ipc_int(text_i, low[i], high[i])
        if v[i] == nil then return nil, "range" end
    end
    local events = ipc_events(f[17])
    if not events then return nil, "events" end
    local crc = f[18]
    if #crc ~= 8 or not string.match(crc, "^[0-9a-f]+$") or ipc_checksum(string.sub(line, 1, #line - 8)) ~= crc then return nil, "crc" end
    return { session = f[2], seq = v[1], ctx = v[2], time = v[3], buttons = v[4], rx = v[5], ry = v[6], lx = v[7], ly = v[8],
        slot = v[9], pitch = v[10], yaw = v[11], roll = v[12], throttle = v[13], mask = v[14], events = events }
end
-- IPC-PARSER-END
W.ipc_parse, W.ipc_checksum = ipc_parse, ipc_checksum   -- exposed for the script tests

local function ipc_new()
    return { session = nil, context = 0, provisional = false, resync = false, last_event = 0, queued_to = 0, pending = {},
        reads = 0, accepted = 0, malformed = 0, badcrc = 0, unsupported = 0, outoforder = 0, duplicates = 0,
        dirty = false, ack_age = 0, ack_since_write = 1 }
end

local function read_bridge()
    local file = cf.openFile("fotg-wheel-input.txt", "r", "data/players")
    if not file or not file:isValid() then return nil end
    local ok, body = pcall(function() return file:read("*a") end)
    file:close()
    if not ok or type(body) ~= "string" then return nil end
    return body
end

local function highest_event(events)
    local top = 0
    for _, event in ipairs(events) do if event.id > top then top = event.id end end
    return top
end

-- Events not yet applied are dropped, and so are any that arrive from the moment the game stops reading until it resumes:
-- a command is never replayed in another context (dialog, mission change, a new session).
function W:ipc_invalidate()
    local ipc = self.ipc
    if not ipc then return end
    ipc.pending = {}
    ipc.last_event = ipc.queued_to
    ipc.resync = true
    ipc.dirty = true
end

-- Takes a valid frame. Returns true when it is fresh input for this frame.
function W:ipc_accept(frame)
    local ipc = self.ipc
    ipc.accepted = ipc.accepted + 1
    if frame.session ~= ipc.session then
        -- A new bridge run. A file left behind by an earlier run looks the same, so nothing counts until a later frame
        -- of this session shows progress, and whatever it had queued is ignored.
        ipc.session, ipc.context, ipc.provisional = frame.session, frame.ctx, true
        self.input_sequence = frame.seq
        ipc.pending, ipc.queued_to = {}, highest_event(frame.events)
        ipc.last_event, ipc.resync, ipc.dirty = ipc.queued_to, false, true
        return false
    end
    if frame.seq < (self.input_sequence or -1) then ipc.outoforder = ipc.outoforder + 1; ipc.accepted = ipc.accepted - 1; return false end
    if frame.seq == (self.input_sequence or -1) then ipc.accepted = ipc.accepted - 1; return false end
    self.input_sequence = frame.seq
    ipc.provisional = false
    if frame.ctx ~= ipc.context or ipc.resync then
        ipc.context, ipc.resync = frame.ctx, false
        ipc.pending, ipc.queued_to = {}, math.max(ipc.queued_to, highest_event(frame.events))
        ipc.last_event, ipc.dirty = ipc.queued_to, true
    else
        for _, event in ipairs(frame.events) do
            if event.id > ipc.queued_to then
                ipc.pending[#ipc.pending + 1] = event
                ipc.queued_to = event.id
            else
                ipc.duplicates = ipc.duplicates + 1
            end
        end
    end
    return true
end

-- The next event to apply, one per frame so two presses are two frames. Marks it applied for the acknowledgement.
function W:ipc_next_event()
    local ipc = self.ipc
    if not ipc or #ipc.pending == 0 then return nil end
    local event = table.remove(ipc.pending, 1)
    ipc.last_event = event.id
    ipc.dirty = true
    return event
end

function W:ipc_write_ack(dt)
    local ipc = self.ipc
    if not ipc or not ipc.session then return end
    ipc.ack_age = ipc.ack_age + dt
    ipc.ack_since_write = ipc.ack_since_write + dt
    if not ((ipc.dirty and ipc.ack_since_write >= 0.05) or ipc.ack_age >= 0.5) then return end
    ipc.dirty, ipc.ack_age, ipc.ack_since_write = false, 0, 0
    local body = "FCA1|" .. ipc.session .. "|" .. ipc.context .. "|" .. ipc.last_event .. "|" .. (self.input_sequence or 0) .. "|" .. ipc.reads
        .. "|" .. ipc.accepted .. "|" .. ipc.malformed .. "|" .. ipc.badcrc .. "|" .. ipc.unsupported .. "|" .. ipc.outoforder .. "|" .. ipc.duplicates .. "|"
    local file = cf.openFile("fotg-wheel-ack.txt", "w", "data/players")
    if file and file:isValid() then
        file:write(body .. ipc_checksum(body) .. "\n")
        file:close()
    end
end

function W:poll_input(dt)
    -- The bridge writes at most every 25 ms, so reading the file on every frame of a fast display only repeats work.
    self.poll_dt = (self.poll_dt or 0) + dt
    if self.input and self.poll_dt < 0.016 then return end
    dt, self.poll_dt = self.poll_dt, 0
    if not self.ipc then self.ipc = ipc_new() end
    local ipc = self.ipc
    ipc.reads = ipc.reads + 1
    local body = read_bridge()
    local fresh = false
    if body then
        local ok, frame, reason = pcall(ipc_parse, body)
        if ok and frame then
            local accepted_ok, result = pcall(self.ipc_accept, self, frame)
            fresh = accepted_ok and result
            if fresh then self.input_age, self.input = 0, self.ipc_frame_input(frame) end
        elseif ok and reason == "crc" then ipc.badcrc = ipc.badcrc + 1
        elseif ok and (reason == "version" or reason == "magic") then ipc.unsupported = ipc.unsupported + 1
        else ipc.malformed = ipc.malformed + 1 end
    end
    if not fresh then
        self.input_age = self.input_age + dt
        if self.input_age > 0.35 or ipc.provisional or not self.input then
            self.input = { buttons = 0, rx = 0, ry = 0, lx = 0, ly = 0, axis_mask = 0 }
        end
    end
    self:ipc_write_ack(dt)
end

function W.ipc_frame_input(frame)
    local value = { buttons = frame.buttons, rx = frame.rx, ry = frame.ry, lx = frame.lx, ly = frame.ly, axis_mask = frame.mask }
    if frame.mask ~= 0 then
        value.axis_pitch, value.axis_yaw, value.axis_roll, value.axis_throttle = frame.pitch, frame.yaw, frame.roll, frame.throttle
    end
    return value
end

function W:notice(message)
    self.message = message
    self.message_age = 2.8
end

function W:queue_action(action)
    self.pending_actions[#self.pending_actions + 1] = action
end

function W:run_action(action)
    local spec = BUTTON_ACTIONS[action]
    if not spec or action == "none" then return end
    if spec.run then spec.run(self)
    elseif spec.native then self:queue_action(spec.native)
    elseif spec.script then
        local ok, message = self:execute(action)
        if not ok then self:notice(message or "Action unavailable") end
    end
end

-- The quick-press action configured for a button, or its 1.0 default.
function W:tap_action(name)
    local config = FotGWheelConfig or {}
    local taps = type(config.tap_bindings) == "table" and config.tap_bindings or {}
    local action = taps[name]
    if action == nil or not BUTTON_ACTIONS[action] then action = TAP_DEFAULTS[name] end
    return action
end

-- A long press can run any one-shot action; held actions have no long press.
local function is_hold_action(action)
    local spec = action and BUTTON_ACTIONS[action]
    return spec ~= nil and action ~= "none" and not spec.held
end

function W:hold_button(name, flag, buttons, previous, dt, base)
    local config = FotGWheelConfig or {}
    local bindings = type(config.hold_bindings) == "table" and config.hold_bindings or {}
    local action = config.hold_enabled and bindings[name] or nil
    -- R3 holds the tutorial's N key by default, independently of the optional
    -- second hold layer. An explicitly configured R3 hold takes precedence.
    if name == "R3" and not is_hold_action(action) and config.r3_mouse_hold_enabled ~= false then
        action = "toggle_mouse_mode"
    end
    if name == "RB" and not is_hold_action(action) and config.rb_mode_hold_enabled ~= false then
        action = "cycle_ship_mode"
    end
    if name == "L3" and not is_hold_action(action) and config.l3_gun_hold_enabled ~= false then
        action = "link_guns"
    end
    if name == "LB" and not is_hold_action(action) and config.lb_torpedo_hold_enabled ~= false then
        action = "link_torpedoes"
    end
    if not is_hold_action(action) then
        self.hold_elapsed[name], self.hold_fired[name] = nil, nil
        if down(buttons, flag) and not down(previous, flag) and base then base() end
        return
    end
    local now_down, was_down = down(buttons, flag), down(previous, flag)
    if now_down and not was_down then self.hold_elapsed[name], self.hold_fired[name] = 0, false end
    if now_down then
        self.hold_elapsed[name] = (self.hold_elapsed[name] or 0) + dt
        local threshold = clipped(tonumber(config.hold_ms) or 450, 250, 1000) / 1000
        if self.hold_elapsed[name] >= threshold and not self.hold_fired[name] then
            self.hold_fired[name] = true
            self:run_action(action)
        end
    elseif was_down then
        if not self.hold_fired[name] and base then base() end
        self.hold_elapsed[name], self.hold_fired[name] = nil, nil
    end
end

function W:flush_action()
    -- In ADDITIVE mode, Lua button bits are merged with native button bits.
    -- Clearing here avoids replaying a previous one-shot action next frame.
    local ci = ba.getControlInfo()
    ci:clearLuaButtonInfo()
    for _, action in ipairs(self.pending_actions) do
        -- FSO's control_info function expects the action number as its first
        -- Lua argument; this binding is called with a dot, not a colon.
        ci.useButtonControl(-1, action)
    end
    self.pending_actions = {}
end

function W:fire_third_bank()
    local ship = player_ship()
    if not ship then return end
    local class = string.filterInvisible(ship.Class.Name)
    if class ~= "ASF-01 B-wing" and class ~= "T-Blade Bomber" then return end
    local banks = ship.PrimaryBanks
    if not banks or not banks:isValid() or #banks < 3 then return end
    local selected = nil
    for i = 1, #banks do
        if banks[i].Armed then selected = i; break end
    end
    if selected ~= 3 then banks[3].Armed = true end
    local ok = pcall(function() ship:firePrimary() end)
    if selected and selected ~= 3 then banks[selected].Armed = true
    elseif not selected then banks[3].Armed = false end
    if not ok then self:notice("Third weapon unavailable") end
end

function W:cycle_ship_mode()
    local ship = player_ship()
    if not ship then return end
    local name = ship.Class.Name
    if Falcon_Guns and Falcon_Guns:ValidPly(ship) then
        self:queue_action("CYCLE_NEXT_PRIMARY")
    elseif TIE_Burst and TIE_Burst:ClassValid(name) then
        self:queue_action("CYCLE_PRIMARY_WEAPON_SEQUENCE")
    elseif Sfoils and Sfoils:ShipEquipped(name) then
        self:queue_action("CUSTOM_CONTROL_3")
    elseif ship.SecondaryBanks and ship.SecondaryBanks:isValid()
        and #ship.SecondaryBanks > 0 then
        self:queue_action("CUSTOM_CONTROL_1")
    else
        self:notice("No ship mode available")
    end
end

function W:close_panel(close_native)
    if close_native and self.mode == "commands" and hu.isCommMenuOpen() then
        self:queue_action("SQUADMSG_MENU")
    end
    if self.mode then
        self.mode = nil
        self.power_values, self.power_selected, self.power_edit = nil, nil, false
        self.power_saved = nil
        self.shield_values, self.shield_selected = nil, nil
        self.page = 1
        self.selected = nil
        self.stick_ready = false
        self.comm_open_requested = false
        self.comm_wait = 0
        self.comm_signature = nil
        self.confirm_depart = nil
        self:publish_state()
    end
end

-- System popups run their own loop without entering a new game state. In VR
-- the simulation hook can stop altogether, so publish from dialog hooks too.
function W:dialog_open()
    self:precision_release()
    self.dialog_depth = self.dialog_depth + 1
    self:close_panel(false)
    self.pending_actions = {}
    self.hold_elapsed, self.hold_fired = {}, {}
    self:publish_state()
end

function W:dialog_frame()
    -- Refresh visibility after the underlying game's frame scripts. FSO owns
    -- the cursor status stack and restores the previous state after close.
    io.setCursorHidden(false, false)
end

function W:dialog_close()
    self.dialog_depth = math.max(0, self.dialog_depth - 1)
    self.input_age = 10
    self:ipc_invalidate()
    self.prior_buttons = 0
    self:publish_state()
end

function W:open_panel(mode)
    if self.mode == "commands" and mode ~= "commands" and hu.isCommMenuOpen() then
        self:queue_action("SQUADMSG_MENU")
    end
    self.mode = mode
    self.power_values, self.power_selected, self.power_edit = nil, nil, false
    self.power_saved = nil
    self.shield_values, self.shield_selected = nil, nil
    self.page = 1
    self.selected = nil
    self.stick_ready = false
    self.comm_signature = nil
    self.comm_root_signature = nil
    self.comm_submenu = false
    self.confirm_depart = nil
    self.comm_wait = 0
    self.comm_open_requested = false
    if mode == "targeting" then
        -- Reopening the panel highlights the class that X will cycle.
        local wanted = self.target_mode == "all" and "target_all"
            or (self.target_mode == "friend" and "target_friend" or "target_enemy")
        local configured = type(FotGWheelConfig) == "table" and FotGWheelConfig.layouts or nil
        local order = type(configured) == "table" and configured.targeting or nil
        local source = wanted == "target_all" and 1 or (wanted == "target_friend" and 7 or 3)
        if type(order) == "table" and #order == 7 then
            local seen, valid = {}, true
            for i = 1, 7 do
                local n = tonumber(order[i])
                if not n or n < 1 or n > 7 or n ~= math.floor(n) or seen[n] then valid = false; break end
                seen[n] = true
            end
            if valid then for i = 1, 7 do if tonumber(order[i]) == source then self.selected = i; break end end end
        end
        if not self.selected then self.selected = source end
    end
    if mode == "commands" and not hu.isCommMenuOpen() then
        self:queue_action("SQUADMSG_MENU")
        self.comm_open_requested = true
    end
    self:publish_state()
end

local function read_power(ship)
    if not ship then return nil end
    local ok, e, s, w = pcall(function()
        return tonumber(ship.EtsEngineIndex), tonumber(ship.EtsShieldIndex),
            tonumber(ship.EtsWeaponIndex)
    end)
    if not ok or not e or not s or not w then return nil end
    e, s, w = math.floor(e + 0.5), math.floor(s + 0.5), math.floor(w + 0.5)
    if e < 0 or s < 0 or w < 0 or e > 12 or s > 12 or w > 12
        or e + s + w ~= 12 then return nil end
    -- ETS order: shields (inner), engines (middle), weapons/lasers (outer).
    return { s, e, w }
end

function W:open_power()
    if self.power_pending then self:notice("Power allocation applying"); return end
    if ba.MultiplayerMode then self:notice("Manual power is single-player only"); return end
    local values = read_power(player_ship())
    if not values then self:notice("Power allocation unavailable on this ship"); return end
    self.mode, self.power_values, self.power_selected = "power", values, 3
    self.power_saved = { values[1], values[2], values[3] }
    self.power_edit, self.power_adjust_direction, self.power_adjust_time = false, 0, 0
    self.power_adjust_armed, self.power_nav_ready = false, false
    self:publish_state()
end

-- Keep the three ETS indexes within 0..12 and their required total of 12.
-- Raising a bar takes from the richer remaining bar; lowering it gives to
-- the poorer remaining bar. Each step is reversible before confirmation.
function W:power_shift(direction)
    local values, selected = self.power_values, self.power_selected
    if not values or not selected or direction == 0 then return false end
    local a, b = selected % 3 + 1, (selected + 1) % 3 + 1
    if direction > 0 then
        if values[selected] == 12 then return false end
        local donor = values[a] >= values[b] and a or b
        if values[donor] == 0 then return false end
        values[donor], values[selected] = values[donor] - 1, values[selected] + 1
    else
        if values[selected] == 0 then return false end
        local receiver = values[a] <= values[b] and a or b
        values[receiver], values[selected] = values[receiver] + 1, values[selected] - 1
    end
    return true
end

function W:power_frame(buttons, pressed, dt)
    if pressed(B_Y) or pressed(B_B) then self:close_panel(false); return end
    if pressed(B_X) then
        for i = 1, 3 do self.power_values[i] = i == self.power_selected and 12 or 0 end
        return
    end
    if pressed(B_A) then
        local ship, values = player_ship(), self.power_values
        if not ship or ba.MultiplayerMode then self:notice("Power unavailable"); return end
        local live = read_power(ship)
        if not live or live[1] ~= self.power_saved[1]
            or live[2] ~= self.power_saved[2]
            or live[3] ~= self.power_saved[3] then
            self:notice("Power changed; cancel and try again")
            return
        end
        if string.find(string.lower(mission_name()), "_spc_r_exc_m01", 1, true) then
            -- The Excoriator tutorial requires both physical ETS keys. Send
            -- them through the bridge, then restore the chosen preview after
            -- native controls have processed those keys.
            self.power_pending = { values = { values[1], values[2], values[3] },
                mission = mission_name(), delay = 0.7 }
            self.mission_key = ({ "power_shields", "power_engines", "power_lasers" })[self.power_selected]
            self.mission_key_sequence = self.mission_key_sequence + 1
            self:close_panel(false)
            self:publish_state()
            return
        end
        local ok, result = pcall(function()
            return ship:EtsSetIndexes(values[2], values[1], values[3])
        end)
        if not ok or not result then self:notice("Ship rejected power allocation"); return end
        self:close_panel(false)
        return
    end
    local raw_x, raw_y = wheel_stick(self.input)
    local x, y = raw_x / 32768, raw_y / 32768
    if math.abs(y) < 0.28 then self.power_nav_ready = true
    elseif self.power_nav_ready and y > 0.58 then
        self.power_selected = math.min(3, self.power_selected + 1)
        self.power_nav_ready = false
    elseif self.power_nav_ready and y < -0.58 then
        self.power_selected = math.max(1, self.power_selected - 1)
        self.power_nav_ready = false
    end
    if math.abs(y) < 0.45 then
        local direction = x > 0.58 and 1 or (x < -0.58 and -1 or 0)
        if direction == 0 then
            self.power_adjust_armed = true
            self.power_adjust_direction, self.power_adjust_time = 0, 0
        elseif not self.power_adjust_armed then
            return
        elseif direction ~= self.power_adjust_direction then
            self.power_adjust_direction, self.power_adjust_time = direction, 0.35
            self:power_shift(direction)
        else
            self.power_adjust_time = self.power_adjust_time - dt
            if self.power_adjust_time <= 0 then
                self:power_shift(direction)
                self.power_adjust_time = 0.12
            end
        end
    else
        self.power_adjust_armed = false
    end
end

-- FotG fighters normally have front/rear shields. Standard four-quadrant
-- ships use front/right/rear/left in the same order as the FSO shield handle.
local function read_shields(ship)
    if not ship then return nil end
    local ok, values, maximum = pcall(function()
        local handle = ship.Shields
        if not handle or not handle:isValid() then return nil end
        local count = #handle
        if count ~= 2 and count ~= 4 then return nil end
        local max = tonumber(handle.CombinedMax)
        if not max or max <= 0 then return nil end
        local result = {}
        for i = 1, count do
            result[i] = tonumber(handle[i])
            if not result[i] or result[i] < 0 then return nil end
        end
        return result, max
    end)
    if not ok or not values then return nil end
    return values, maximum
end

function W:open_shields()
    if ba.MultiplayerMode then self:notice("Shield allocation is single-player only"); return end
    local values, maximum = read_shields(player_ship())
    if not values then self:notice("Shield allocation unavailable on this ship"); return end
    self.mode, self.shield_values, self.shield_max = "shields", values, maximum
    self.shield_selected = 1
    self.shield_nav_ready, self.shield_adjust_armed = false, false
    self.shield_adjust_direction, self.shield_adjust_time = 0, 0
    self:publish_state()
end

function W:shield_shift(direction)
    local values, selected = self.shield_values, self.shield_selected
    if not values or not selected or direction == 0 then return false end
    local cap = self.shield_max * 2 / #values
    local other
    for i = 1, #values do
        if i ~= selected and (not other or
            (direction > 0 and values[i] > values[other]) or
            (direction < 0 and values[i] < values[other])) then other = i end
    end
    if not other then return false end
    local step = cap / 12
    local amount
    if direction > 0 then amount = math.min(step, cap - values[selected], values[other])
    else amount = math.min(step, values[selected], cap - values[other]) end
    if amount <= 0.0001 then return false end
    values[selected] = values[selected] + amount * direction
    values[other] = values[other] - amount * direction
    return true
end

function W:shield_max_selected()
    local values, selected = self.shield_values, self.shield_selected
    local room = self.shield_max * 2 / #values - values[selected]
    for i = 1, #values do
        if i ~= selected and room > 0 then
            local amount = math.min(room, values[i])
            values[i], values[selected] = values[i] - amount, values[selected] + amount
            room = room - amount
        end
    end
end

-- Rebase the chosen proportions on the current total: combat damage and
-- recharge can occur while the preview is open. Never mint shield hitpoints.
function W:apply_shields(preview, expected_mission)
    if ba.MultiplayerMode or (expected_mission and mission_name() ~= expected_mission) then return false end
    local ship = player_ship()
    local live, maximum = read_shields(ship)
    if not live or #live ~= #preview then return false end
    local live_total, preview_total = 0, 0
    for i = 1, #live do
        live_total, preview_total = live_total + live[i], preview_total + preview[i]
    end
    if preview_total <= 0 or live_total <= 0 then return false end
    local cap, result, remainder = maximum * 2 / #live, {}, live_total
    for i = 1, #live do
        result[i] = math.min(cap, live_total * preview[i] / preview_total)
        remainder = remainder - result[i]
    end
    for i = 1, #live do
        local extra = math.min(math.max(0, remainder), math.max(0, cap - result[i]))
        result[i], remainder = result[i] + extra, remainder - extra
    end
    local ok = pcall(function()
        for i = 1, #live do
            if result[i] < live[i] then ship.Shields[i] = result[i] end
        end
        for i = 1, #live do
            if result[i] >= live[i] then ship.Shields[i] = result[i] end
        end
    end)
    return ok
end

function W:shield_frame(buttons, pressed, dt)
    if pressed(B_B) or pressed(B_Y) then self:close_panel(false); return end
    if pressed(B_X) then self:shield_max_selected(); return end
    if pressed(B_A) then
        local preview, selected = self.shield_values, self.shield_selected
        if selected == 1 then
            -- Excoriator's tutorial checks the physical Alt-W key event.
            self.shield_pending = { values = preview, mission = mission_name(), delay = 0.45 }
            self.mission_key, self.mission_key_sequence = "shield_front", self.mission_key_sequence + 1
            self:close_panel(false)
            self:publish_state()
        else
            if not self:apply_shields(preview) then self:notice("Shield allocation unavailable"); return end
            self:close_panel(false)
        end
        return
    end
    local raw_x, raw_y = wheel_stick(self.input)
    local x, y = raw_x / 32768, raw_y / 32768
    if math.abs(y) < 0.28 then self.shield_nav_ready = true
    elseif self.shield_nav_ready and y > 0.58 then
        self.shield_selected = math.max(1, self.shield_selected - 1)
        self.shield_nav_ready = false
    elseif self.shield_nav_ready and y < -0.58 then
        self.shield_selected = math.min(#self.shield_values, self.shield_selected + 1)
        self.shield_nav_ready = false
    end
    if math.abs(y) < 0.45 then
        local direction = x > 0.58 and 1 or (x < -0.58 and -1 or 0)
        if direction == 0 then
            self.shield_adjust_armed = true
            self.shield_adjust_direction, self.shield_adjust_time = 0, 0
        elseif self.shield_adjust_armed then
            if direction ~= self.shield_adjust_direction then
                self.shield_adjust_direction, self.shield_adjust_time = direction, 0.35
                self:shield_shift(direction)
            else
                self.shield_adjust_time = self.shield_adjust_time - dt
                if self.shield_adjust_time <= 0 then
                    self:shield_shift(direction)
                    self.shield_adjust_time = 0.12
                end
            end
        end
    else self.shield_adjust_armed = false end
end

local function available_comm_items()
    local count = #mn.CommItems
    local entries = {}
    local title = "COMMANDS"
    for index = 1, count do
        local item = mn.CommItems[index]
        if item and item:isValid() then
            if index == 1 then title = tostring(item:getMenuTitle() or title) end
            entries[#entries + 1] = {
                name = tostring(item.Name or ""), active = item.Active,
                native_index = index
            }
        end
    end
    if ASL and ASL.enabled and ASL.dynamic and not ASL.dynamic.finished then
        entries[#entries + 1] = { name = "Cycle boarding party task", action = "boarding_task", active = true }
    end
    return title, entries
end

local function static_entries(mode)
    if mode == "systems" then
        return "SHIP SYSTEMS", {
            { name = "All energy: shields", action = "shields_max" },
            { name = "All energy: weapons", action = "weapons_max" },
            { name = "All energy: engines", action = "engines_max" },
            { name = "Balance energy", action = "balance_energy" },
            { name = "Equalize shields", action = "shield_equalize" },
            { name = "Match target speed", action = "match_speed" },
            { name = "Transfer to shields", action = "transfer_shields" },
            { name = "Transfer to lasers", action = "transfer_weapons" }
        }
    elseif mode == "targeting" then
        local player = player_ship()
        local target = target_ship(player)
        local has_subsystems = has_targetable_subsystem(target, false)
        local subsystem_on = active_subsystem(player) ~= nil
        return "TARGETING: " .. string.upper(W.target_mode), {
            { name = "All ships", action = "target_all", sector = 1 },
            { name = subsystem_on and "Target hull" or "Target subsystem",
                action = "target_subsystem_toggle", sector = 2,
                active = subsystem_on or has_subsystems },
            { name = "Enemies", action = "target_enemy", sector = 3 },
            { name = "Next live turret", action = "target_live_turret", sector = 4,
                active = has_targetable_subsystem(target, true) },
            { name = "Clear target", action = "target_clear", sector = 5 },
            { name = AutoAim and AutoAim.SecondaryAutoAimOn and
                "Computer: ON" or "Computer: OFF", action = "toggle_targeting_computer",
                sector = 6 },
            { name = "Friendlies", action = "target_friend", sector = 7 },
            { name = "Next subsystem", action = "target_next_subsystem", sector = 8,
                active = has_subsystems }
        }
    elseif mode == "macros" then
        local defaults = {
            { label = "Shields maximum", action = "shields_max" },
            { label = "Nearest enemy", action = "target_nearest_enemy" },
            { label = "Enemy engines", action = "target_enemy_subsystem", argument = "engines" },
            { label = "Balance energy", action = "balance_energy" }
        }
        local cfg = type(FotGWheelConfig) == "table" and FotGWheelConfig.macros or nil
        local entries = {}
        for i = 1, 4 do
            local value = type(cfg) == "table" and cfg[i] or nil
            if type(value) ~= "table" then value = defaults[i] end
            entries[#entries + 1] = {
                name = tostring(value.label or ("Macro " .. i)),
                action = tostring(value.action or ""),
                argument = tostring(value.argument or ""),
                sector = (i - 1) * 2 + 1
            }
        end
        entries[#entries + 1] = { name = "Responses 1-5", action = "mission_panel", argument = "mission_1_5", sector = 8 }
        entries[#entries + 1] = { name = "Responses 6-0", action = "mission_panel", argument = "mission_6_0", sector = 2 }
        entries[#entries + 1] = { name = "Dock / nav", action = "mission_panel", argument = "mission_dock", sector = 6 }
        entries[#entries + 1] = { name = "Other mission", action = "mission_panel", argument = "mission_other", sector = 4 }
        return "MACROS / MISSION", entries
    end
    return "", {}
end

function W:wheel_hint()
    if string.sub(self.mode or "", 1, 8) == "mission_" then return "B  Back to macros" end
    if self.mode == "macros" then return "Diagonals: mission commands" end
    return "Either stick: choose"
end

-- A layout is a permutation of visible choices, never executable profile code.
-- Squad layouts affect the first communications page only; later pages and
-- native follow-on menus retain their engine order.
local function arrange_entries(mode, entries, count)
    local config = FotGWheelConfig or {}
    local layouts = type(config.layouts) == "table" and config.layouts or {}
    local order = type(layouts[mode]) == "table" and layouts[mode] or nil
    local expected = mode == "commands" and 6 or count
    if not order or #order ~= expected then return entries end
    local seen, arranged = {}, {}
    for position = 1, expected do
        local source = tonumber(order[position])
        if not source or source < 1 or source > expected or source ~= math.floor(source) or seen[source] then
            return entries
        end
        seen[source] = true
    end
    local position = 0
    for i = 1, expected do
        local source = tonumber(order[i])
        if source <= count then position = position + 1; arranged[position] = entries[source] end
    end
    for position = count + 1, #entries do arranged[position] = entries[position] end
    for position = 1, count do
        if arranged[position] then
            arranged[position].sector = mode == "macros" and ((position - 1) * 2 + 1) or position
        end
    end
    return arranged
end

function W:view()
    if self.mode == "mission_1_5" or self.mode == "mission_6_0" then
        local entries = {}
        local first = self.mode == "mission_1_5" and 1 or 6
        for i = 1, 5 do
            local number = (first + i - 1) % 10
            entries[i] = { sector = i, name = "Response " .. number,
                action = "mission_key", argument = tostring(number) }
        end
        return first == 1 and "RESPONSES 1-5" or "RESPONSES 6-0", entries, 1, 1
    elseif self.mode == "mission_dock" then
        return "DOCK / NAV", {
            { sector = 1, name = "Dock / confirm (Enter)", action = "mission_key", argument = "enter" },
            { sector = 3, name = "Next nav point", action = "mission_native", argument = "NAV_CYCLE" },
            { sector = 5, name = "Autopilot", action = "mission_native", argument = "AUTO_PILOT_TOGGLE" }
        }, 1, 1
    elseif self.mode == "mission_other" then
        return "MISSION COMMANDS", {
            { sector = 1, name = "Mission log (F4)", action = "mission_key", argument = "log" },
            { sector = 3, name = "Fleet info (F11)", action = "mission_key", argument = "fleet" },
            { sector = 5, name = "Fleet page (Space)", action = "mission_key", argument = "fleet_page" }
        }, 1, 1
    end
    local title, all
    if self.mode == "commands" then
        title, all = available_comm_items()
    else
        title, all = static_entries(self.mode)
    end
    if #all <= SECTORS then
        self.page = 1
        if self.mode == "systems" then all = arrange_entries("systems", all, 8)
        elseif self.mode == "targeting" then all = arrange_entries("targeting", all, 7)
        elseif self.mode == "macros" then all = arrange_entries("macros", all, 4)
        elseif self.mode == "commands" and not self.comm_submenu then all = arrange_entries("commands", all, math.min(6, #all)) end
        for i, entry in ipairs(all) do entry.sector = entry.sector or i end
        return title, all, 1, 1
    end
    local page_size = 6
    local pages = math.ceil(#all / page_size)
    self.page = clipped(self.page, 1, pages)
    local visible = {}
    local first = (self.page - 1) * page_size + 1
    for i = first, math.min(#all, first + page_size - 1) do
        local entry = all[i]
        entry.sector = #visible + 1
        visible[#visible + 1] = entry
    end
    if self.mode == "commands" and not self.comm_submenu and self.page == 1 and #visible == 6 then
        visible = arrange_entries("commands", visible, 6)
    end
    visible[#visible + 1] = {
        sector = 7, name = "Previous page", action = "page_prev",
        active = self.page > 1
    }
    visible[#visible + 1] = {
        sector = 8, name = "Next page", action = "page_next",
        active = self.page < pages
    }
    return title, visible, self.page, pages
end

function W:refresh_comm()
    if self.mode ~= "commands" then return end
    if not hu.isCommMenuOpen() then
        if self.comm_open_requested then
            self.comm_wait = self.comm_wait + ba.getRealFrametime()
            if self.comm_wait > 0.8 then
                self:notice("Communications unavailable")
                self:close_panel(false)
            end
        else
            self:close_panel(false)
        end
        return
    end
    self.comm_open_requested = false
    self.comm_wait = 0
    local title, entries = available_comm_items()
    local parts = { title, tostring(#entries) }
    for _, entry in ipairs(entries) do parts[#parts + 1] = entry.name end
    local signature = table.concat(parts, "\31")
    if not self.comm_root_signature then self.comm_root_signature = signature
    elseif signature ~= self.comm_root_signature then self.comm_submenu = true end
    if self.comm_signature and self.comm_signature ~= signature then
        self.page = 1
        self.selected = nil
        self.stick_ready = false
        self.confirm_depart = nil
    end
    self.comm_signature = signature
end

local subsystem_names = {
    engines = { "engine" },
    weapons = { "weapon", "gun", "laser", "turret" },
    shields = { "shield" },
    navigation = { "navigation", "nav" },
    turrets = { "turret" },
    sensors = { "sensor", "radar" }
}

local function is_targetable_enemy(player, candidate)
    if not candidate or not candidate:isValid() or candidate:isPlayer()
        or candidate:isDying() or candidate:isDepartingWarp()
        or candidate:isArrivingWarp() or candidate.Stealthed
        or candidate.HiddenFromSensors then return false end
    if not player.Team:attacks(candidate.Team) then return false end
    return candidate:checkVisibility(player) == 2
end

local function find_matching_subsystem(candidate, alias)
    local patterns = subsystem_names[alias]
    if not patterns then return nil end
    for sub in candidate:getSubsystemList() do
        if sub and sub:isValid() and sub.Targetable and sub.HitpointsLeft > 0 then
            local name = string.lower(tostring(sub.CanonicalName or ""))
            for _, pattern in ipairs(patterns) do
                if string.find(name, pattern, 1, true) then return sub end
            end
        end
    end
    return nil
end

local function target_enemy_subsystem(alias)
    if ba.MultiplayerMode then return false, "Subsystem macro is single-player only" end
    alias = string.lower(tostring(alias or ""))
    if not subsystem_names[alias] then return false, "Unknown subsystem type" end
    local player = player_ship()
    if not player then return false, "No controllable ship" end
    local best, best_sub, best_distance
    local current = player.Target
    if current and current:isValid() and current:getBreedName() == "Ship"
        and is_targetable_enemy(player, current) then
        local sub = find_matching_subsystem(current, alias)
        if sub then best, best_sub = current, sub end
    end
    if not best then
        for candidate in mn.getShipList() do
            if is_targetable_enemy(player, candidate) then
                local sub = find_matching_subsystem(candidate, alias)
                if sub then
                    local distance = player.Position:getDistanceSquared(candidate.Position)
                    if not best_distance or distance < best_distance then
                        best, best_sub, best_distance = candidate, sub, distance
                    end
                end
            end
        end
    end
    if not best or not best_sub then return false, "No visible enemy " .. alias end
    -- FotG itself sets these properties for scripted targeting in missions-sct.lua.
    player.Target = best
    player.TargetSubsystem = best_sub
    return true, "Targeting " .. alias
end

function W:execute(action, argument)
    local player = player_ship()
    if not player then return false, "No controllable ship" end
    if action == "target_all" or action == "target_enemy" or action == "target_friend" then
        self.target_mode = action == "target_all" and "all"
            or (action == "target_friend" and "friend" or "enemy")
        return true, "X cycles " .. self.target_mode .. " ships"
    end
    if action == "target_subsystem_toggle" then
        if active_subsystem(player) then
            self:queue_action("STOP_TARGETING_SUBSYSTEM")
            return true, "Targeting ship hull"
        end
        if not has_targetable_subsystem(target_ship(player), false) then
            return false, "No targetable subsystem"
        end
        self:queue_action("TARGET_NEXT_SUBOBJECT")
        return true, "Targeting next subsystem"
    end
    if action == "target_live_turret" then
        if not has_targetable_subsystem(target_ship(player), true) then
            return false, "No live turret on target"
        end
        self:queue_action("TARGET_NEXT_LIVE_TURRET")
        return true, "Targeting next live turret"
    end
    if action == "target_subsystem_reticle" then
        if not has_targetable_subsystem(target_ship(player), false) then
            return false, "No targetable subsystem"
        end
        self:queue_action("TARGET_SUBOBJECT_IN_RETICLE")
        return true, "Targeting subsystem in sight"
    end
    if action == "toggle_targeting_computer" then
        -- FotG binds Custom Control 1 to Z. The Excoriator tutorial also
        -- checks the physical Z key, so relay it through the focused bridge.
        self.mission_key = "targeting_computer"
        self.mission_key_sequence = self.mission_key_sequence + 1
        return true, "Targeting computer requested"
    end
    if action == "shields_max" or action == "weapons_max"
        or action == "engines_max" or action == "balance_energy" then
        if ba.MultiplayerMode then return false, "Energy macro is single-player only" end
        local indexes = {
            shields_max = { 0, 12, 0 },
            weapons_max = { 0, 0, 12 },
            engines_max = { 12, 0, 0 },
            balance_energy = { 4, 4, 4 }
        }
        local v = indexes[action]
        if not player:EtsSetIndexes(v[1], v[2], v[3]) then
            return false, "Energy transfer unavailable on this ship"
        end
        return true, "Energy updated"
    elseif action == "target_enemy_subsystem" then
        return target_enemy_subsystem(argument)
    end
    local native = {
        target_clear = "STOP_TARGETING_SHIP",
        target_next_subsystem = "TARGET_NEXT_SUBOBJECT",
        target_nearest_enemy = "TARGET_NEXT_CLOSEST_HOSTILE",
        match_speed = "MATCH_TARGET_SPEED",
        shield_equalize = "SHIELD_EQUALIZE",
        transfer_shields = "XFER_SHIELD",
        transfer_weapons = "XFER_LASER",
        boarding_task = "MULTI_MESSAGE_TARGET"
    }
    if not native[action] then return false, "Macro action unavailable" end
    if action == "boarding_task" and (not ASL or not ASL.enabled or not ASL.dynamic or ASL.dynamic.finished) then
        return false, "Boarding parties unavailable"
    end
    if action == "match_speed" then
        local target = player.Target
        if not target or not target:isValid() then return false, "Target a ship first" end
    end
    self:queue_action(native[action])
    return true, "Action requested"
end

-- Moves the highlighted entry one place round the wheel, skipping empty sectors and wrapping at the ends.
function W:step_selection(direction)
    local _, entries = self:view()
    if not entries then return end
    local filled = {}
    for _, entry in ipairs(entries) do
        local sector = entry.sector
        if sector and sector >= 1 and sector <= SECTORS then filled[sector] = true end
    end
    local current = self.selected or (direction > 0 and 0 or 1)
    for _ = 1, SECTORS do
        current = (current - 1 + direction) % SECTORS + 1
        if filled[current] then self.selected = current; return end
    end
end

function W:confirm()
    local _, entries = self:view()
    local chosen
    for _, entry in ipairs(entries) do
        if entry.sector == self.selected then chosen = entry; break end
    end
    if not chosen then return end
    if chosen.active == false then
        self:notice("Unavailable now")
        return
    end
    if chosen.action == "mission_panel" and self.mode == "macros" then
        self.mode = chosen.argument
        self.selected, self.stick_ready = nil, false
        self:publish_state()
        return
    end
    if chosen.action == "mission_key" and string.sub(self.mode or "", 1, 8) == "mission_" then
        self.mission_key = chosen.argument
        self.mission_key_sequence = self.mission_key_sequence + 1
        self:close_panel(false)
        return
    end
    if chosen.action == "mission_native" and string.sub(self.mode or "", 1, 8) == "mission_" then
        if chosen.argument == "NAV_CYCLE" or chosen.argument == "AUTO_PILOT_TOGGLE" then
            self:queue_action(chosen.argument)
            self:close_panel(true)
        end
        return
    end
    if chosen.action == "page_next" or chosen.action == "page_prev" then
        self.page = self.page + (chosen.action == "page_next" and 1 or -1)
        self.selected = nil
        self.stick_ready = false
        self.confirm_depart = nil
        return
    end
    if self.mode == "commands" then
        if chosen.action == "boarding_task" then
            if not ASL or not ASL.enabled or not ASL.dynamic or ASL.dynamic.finished then
                self:notice("Boarding parties unavailable"); return
            end
            self:queue_action("MULTI_MESSAGE_TARGET")
            self:close_panel(true)
            return
        end
        if not hu.isCommMenuOpen() or not chosen.native_index then return end
        local item = mn.CommItems[chosen.native_index]
        if not item or not item:isValid() or not item.Active
            or tostring(item.Name) ~= chosen.name then
            self:notice("Order changed; select again")
            self.selected = nil
            return
        end
        local dangerous = string.find(string.lower(chosen.name), "depart", 1, true)
            or string.find(string.lower(chosen.name), "warp", 1, true)
        if dangerous and self.confirm_depart ~= chosen.native_index then
            self.confirm_depart = chosen.native_index
            self:notice("Press A again to confirm " .. chosen.name)
            return
        end
        self.confirm_depart = nil
        local ok, selected = pcall(function() return item:selectItem() end)
        if not ok or not selected then self:notice("Order unavailable"); return end
        self.selected = nil
        self.stick_ready = false
        return
    end
    local ok, success, message = pcall(function()
        return self:execute(chosen.action, chosen.argument)
    end)
    if not ok then self:notice("Action failed"); return end
    self:notice(message or (success and "Action requested" or "Unavailable"))
    if success then self:close_panel(false) end
end

local function sector_from_stick(rx, ry)
    local x, y = rx / 32768, ry / 32768
    local magnitude = math.sqrt(x * x + y * y)
    if magnitude < 0.26 then return nil, magnitude end
    if magnitude < 0.52 then return 0, magnitude end
    local angle
    if y == 0 then
        angle = x >= 0 and PI / 2 or 3 * PI / 2
    elseif y > 0 then
        angle = math.atan(x / y)
    else
        angle = math.atan(x / y) + PI
    end
    if angle < 0 then angle = angle + PI * 2 end
    return math.floor((angle + PI / 8) / (PI / 4)) % 8 + 1, magnitude
end

local function has_axis(mask, flag)
    return math.floor(mask / flag) % 2 == 1
end

-- Hands steering back to the engine. Safe to call at any time.
function W:precision_release()
    if self.precision_mode and CM_NORMAL then
        pcall(function() ba.setControlMode(CM_NORMAL) end)
    end
    self.precision_mode = nil
    self.precision_throttle = nil
end

-- One step of precision flight axes. Pitch, heading and bank come straight from the shaped axes; with a throttle axis the
-- script also owns the throttle, taking the engine's own result each frame (keys, match speed) unless the lever moved.
-- The signs and the bank factor follow the game's own joystick handling.
function W:precision_step(dt)
    local input = self.input or {}
    local mask = input.axis_mask or 0
    local throttle_axis = has_axis(mask, A_ABS) or has_axis(mask, A_REL)
    local wanted = throttle_axis and CM_FULL or CM_STEERING
    if not wanted or not CM_NORMAL then return false end
    if self.precision_mode ~= wanted then
        ba.setControlMode(wanted)
        self.precision_mode = wanted
    end
    local ci = ba.getControlInfo()
    if not ci then return false end
    if has_axis(mask, A_PITCH) then ci.Pitch = -(input.axis_pitch or 0) / 1000 end
    if has_axis(mask, A_YAW) then ci.Heading = (input.axis_yaw or 0) / 1000 end
    if has_axis(mask, A_ROLL) then ci.Bank = -(input.axis_roll or 0) / 1000 * 1.5 end
    if throttle_axis then
        local engine_value = ci.ForwardCruise or 0
        local value = engine_value
        if has_axis(mask, A_ABS) then
            local target = (input.axis_throttle or 0) / 10
            -- Like the game's own absolute throttle: the lever wins only when it has moved.
            if self.precision_throttle == nil or math.abs(target - self.precision_throttle) > 1.5 then
                value = target
                self.precision_throttle = target
            end
        else
            value = engine_value + (input.axis_throttle or 0) / 1000 * 100 * dt
            self.precision_throttle = nil
        end
        ci.ForwardCruise = clipped(value, 0, 100)
    end
    return true
end

function W:precision_frame(dt)
    local mask = self.input and self.input.axis_mask or 0
    if self.precision_failed or mask == 0 or not is_flight_state(self.state)
        or self.dialog_depth > 0 or self.input_age > 0.35 then
        self:precision_release()
        return
    end
    local ok = pcall(self.precision_step, self, dt)
    if not ok then
        -- Never leave the player without control: give steering back and stay off for this mission.
        self.precision_failed = true
        self:precision_release()
        self:notice("Precision axes unavailable")
    end
end

-- Diagnostic mode (WheelBridge.exe --diagnose creates players/fotg-diag-on.txt). Every tenth of a second it records what the
-- game and this script see (the throttle the ship really has, the throttle the script was given, the game's own joystick
-- bindings) into small chunk files that the bridge collects when the session ends. Inert unless that file exists.
local DIAG_ACTIONS = { "JOY_HEADING_AXIS", "JOY_PITCH_AXIS", "JOY_BANK_AXIS", "JOY_ABS_THROTTLE_AXIS", "JOY_REL_THROTTLE_AXIS" }

function W:diag_flush()
    if not self.diag_lines or #self.diag_lines == 0 then return end
    self.diag_part = (self.diag_part or 0) + 1
    local ok = pcall(function()
        local file = cf.openFile(string.format("fotg-diag-%03d.csv", self.diag_part), "w", "data/players")
        if file and file:isValid() then
            file:write(table.concat(self.diag_lines, "\n") .. "\n")
            file:close()
        end
    end)
    self.diag_lines = {}
    self.diag_age = 0
    return ok
end

function W:diag_bindings()
    local ok_preset, preset = pcall(function() return ui.ControlConfig.getCurrentPreset() end)
    self.diag_lines[#self.diag_lines + 1] = "P|" .. (ok_preset and tostring(preset or ""):gsub("[|\r\n]", "/") or "unavailable")
    for _, action in ipairs(DIAG_ACTIONS) do
        local ok, name = pcall(function()
            local binding = io.Keybinding[action]
            return binding and binding:getInputName(true) or "none"
        end)
        self.diag_lines[#self.diag_lines + 1] = "B|" .. action .. "|" .. (ok and tostring(name or ""):gsub("[|\r\n]", "/") or "unavailable")
    end
end

function W:diag_sample()
    local cruise, thrust, speed
    pcall(function()
        local ci = ba.getControlInfo()
        if ci then cruise = ci.ForwardCruise end
    end)
    pcall(function()
        local ship = player_ship()
        if ship then
            local physics = ship.Physics
            if physics then
                pcall(function() thrust = physics.ForwardThrust end)
                pcall(function() speed = physics:getSpeed() end)
            end
        end
    end)
    local mode = "?"
    pcall(function() mode = tostring(ba.setControlMode()) end)
    local input = self.input or {}
    local function n(value) return value ~= nil and string.format("%.3f", value) or "" end
    self.diag_lines[#self.diag_lines + 1] = table.concat({
        "S", tostring(input.sequence or -1), n(self.diag_clock), tostring(self.state), mode, tostring(input.axis_mask or 0),
        tostring(input.axis_throttle or ""), n(cruise), n(self.precision_throttle), n(speed), n(thrust) }, "|")
end

function W:diag_frame(dt)
    self.diag_check = (self.diag_check or 0) - dt
    if self.diag_check <= 0 then
        self.diag_check = 2
        local on = false
        pcall(function()
            local file = cf.openFile("fotg-diag-on.txt", "r", "data/players")
            if file and file:isValid() then on = true end
            if file then file:close() end
        end)
        if on and not self.diag_on then
            self.diag_on, self.diag_lines, self.diag_part, self.diag_age, self.diag_sample_age, self.diag_clock = true, {}, 0, 0, 0, 0
            self:diag_bindings()
        elseif not on and self.diag_on then
            self:diag_flush()
            self.diag_on = false
        end
    end
    if not self.diag_on then return end
    self.diag_clock = self.diag_clock + dt
    self.diag_sample_age = self.diag_sample_age + dt
    self.diag_age = self.diag_age + dt
    if self.diag_sample_age >= 0.1 then
        self.diag_sample_age = 0
        if is_flight_state(self.state) then self:diag_sample() end
    end
    if self.diag_age >= 1 then self:diag_flush() end
end

function W:frame()
    if self.dialog_depth > 0 then return end
    local dt = clipped(ba.getRealFrametime() or 0.016, 0, 0.2)
    if gr.isVR() then
        self.vr_debug_elapsed = self.vr_debug_elapsed + dt
        if self.vr_debug_elapsed >= 1 then
            self.vr_debug_elapsed = 0
            self:publish_state()
        end
    end
    if self.message_age > 0 then self.message_age = self.message_age - dt end
    if not is_flight_state(self.state) then
        self.shield_pending = nil
        self.power_pending = nil
        self:close_panel(true)
        self.prior_buttons = 0
        self:precision_release()
        self:flush_action()
        return
    end
    if self.shield_pending then
        self.shield_pending.delay = self.shield_pending.delay - dt
        if self.shield_pending.delay <= 0 then
            local pending = self.shield_pending
            self.shield_pending = nil
            if not self:apply_shields(pending.values, pending.mission) then
                self:notice("Shield allocation unavailable")
            end
        end
    end
    if self.power_pending then
        self.power_pending.delay = self.power_pending.delay - dt
        if self.power_pending.delay <= 0 then
            local pending = self.power_pending
            self.power_pending = nil
            local ship = player_ship()
            if ship and not ba.MultiplayerMode and mission_name() == pending.mission then
                local values = pending.values
                local ok, result = pcall(function()
                    return ship:EtsSetIndexes(values[2], values[1], values[3])
                end)
                if not ok or not result then self:notice("Power allocation unavailable") end
            end
        end
    end
    self:poll_input(dt)
    self:precision_frame(dt)
    self:diag_frame(dt)
    if self.input_age > 0.35 then self:close_panel(true) end
    self:refresh_comm()
    local buttons = self.input.buttons or 0
    local previous = self.prior_buttons
    local function pressed(flag)
        return down(buttons, flag) and not down(previous, flag)
    end
    local wheel_was_open = self.mode ~= nil
    local changed_category = false
    -- Discrete actions arrive as events, one per frame, so none is lost between two reads.
    local tap_direction, step = 0, 0
    local event = self.input_age <= 0.35 and self:ipc_next_event() or nil
    if event and event.kind == "T" then tap_direction = event.arg
    elseif event and event.kind == "S" then step = event.arg end
    local category = tap_direction == D_DOWN and "commands"
        or tap_direction == D_UP and "systems"
        or tap_direction == D_LEFT and "targeting"
        or tap_direction == D_RIGHT and "macros"
    if category and player_ship() then
        changed_category = true
        if self.mode == category or (category == "macros" and string.sub(self.mode or "", 1, 8) == "mission_") then self:close_panel(true)
        else self:open_panel(category) end
    end
    if self.mode and not changed_category then
        if self.mode == "power" then
            self:power_frame(buttons, pressed, dt)
        elseif self.mode == "shields" then
            self:shield_frame(buttons, pressed, dt)
        elseif self.mode == "systems" and pressed(B_Y) then
            self:open_power()
        elseif self.mode == "systems" and pressed(B_X) then
            self:open_shields()
        else
            local sector = sector_from_stick(wheel_stick(self.input))
            if sector == nil then
                self.stick_ready = true
            elseif sector ~= 0 and self.stick_ready then
                self.selected = sector
            end
            -- Wrapped so a fault here can never take the wheel down with it.
            if step ~= 0 then pcall(self.step_selection, self, step) end
            if pressed(B_B) and string.sub(self.mode or "", 1, 8) == "mission_" then
                self.mode = "macros"
                self.selected, self.stick_ready = nil, false
                self:publish_state()
            elseif pressed(B_B) then
                if self.confirm_depart then self.confirm_depart = nil
                else self:close_panel(true) end
            elseif pressed(B_A) then
                self:confirm()
            end
        end
    end
    if not self.mode and not wheel_was_open then
        for _, entry in ipairs(TAP_BUTTONS) do
            local name, flag = entry[1], entry[2]
            local action = self:tap_action(name)
            if BUTTON_ACTIONS[action].held then
                -- Held actions repeat every frame and never wait for a long press.
                self.hold_elapsed[name], self.hold_fired[name] = nil, nil
                if down(buttons, flag) then self:run_action(action) end
            else
                self:hold_button(name, flag, buttons, previous, dt,
                    action ~= "none" and function() self:run_action(action) end or nil)
            end
        end
    else
        self.hold_elapsed, self.hold_fired = {}, {}
        -- A wheel confirmation or cancel must not become a delayed short
        -- press when that same button is released after the wheel closes.
        for name, flag in pairs(HOLD_FLAGS) do
            if down(buttons, flag) then self.hold_fired[name] = true end
        end
    end
    self.prior_buttons = buttons
    self:flush_action()
end

local function short_label(value)
    value = tostring(value or "")
    if #value > 20 then return string.sub(value, 1, 19) .. "..." end
    return value
end

local POWER_LABELS = { "SHIELDS", "ENGINES", "LASERS" }
local POWER_RADII = { 105, 150, 195 }
local SHIELD_LABELS_2 = { "FRONT", "REAR" }
local SHIELD_LABELS_4 = { "FRONT", "RIGHT", "REAR", "LEFT" }
local SHIELD_ARCS_2 = { -174, 6 }
local SHIELD_ARCS_4 = { -132, -42, 48, 138 }

local function shield_label(values, max, index)
    local names = #values == 2 and SHIELD_LABELS_2 or SHIELD_LABELS_4
    local percent = math.floor(100 * values[index] / (max / #values) + 0.5)
    return names[index] .. "  " .. tostring(percent) .. "%"
end

function W:draw_shields()
    local values = self.shield_values
    if not values then return end
    local width, height = gr.getScreenWidth(), gr.getScreenHeight()
    local scale = clipped(height / 1080, 0.72, 1.3)
    local cx, cy = math.floor(width * 0.5), math.floor(height * 0.5)
    local radius = 175 * scale
    gr.setColor(2, 10, 19, 237)
    gr.drawCircle(math.floor(218 * scale), cx, cy, true)
    local starts = #values == 2 and SHIELD_ARCS_2 or SHIELD_ARCS_4
    local step = #values == 2 and 14 or 7
    local span = #values == 2 and 10 or 5
    local cap = self.shield_max * 2 / #values
    for i = 1, #values do
        local lit = math.floor(12 * values[i] / cap + 0.5)
        for segment = 1, 12 do
            if segment <= lit then
                if self.shield_selected == i then gr.setColor(255, 205, 92, 255)
                else gr.setColor(77, 225, 255, 255) end
            else gr.setColor(35, 75, 95, 255) end
            local a = (starts[i] + (segment - 1) * step) * PI / 180
            local b = a + span * PI / 180
            for stroke = -2, 2 do
                local r = radius + stroke * scale
                local x1, y1 = cx + math.cos(a) * r, cy + math.sin(a) * r
                for part = 1, 3 do
                    local angle = a + (b - a) * part / 3
                    local x2, y2 = cx + math.cos(angle) * r, cy + math.sin(angle) * r
                    gr.drawLine(math.floor(x1), math.floor(y1), math.floor(x2), math.floor(y2))
                    x1, y1 = x2, y2
                end
            end
        end
        local label = shield_label(values, self.shield_max, i)
        local lx = cx + ((#values == 4 and i == 2) and 108 * scale or
            (#values == 4 and i == 4) and -108 * scale or 0)
        local ly = cy + ((i == 1) and -125 * scale or
            (i == 3 or (#values == 2 and i == 2)) and 112 * scale or -65 * scale)
        if self.shield_selected == i then gr.setColor(255, 225, 145, 255)
        else gr.setColor(242, 249, 252, 255) end
        gr.drawString(label, math.floor(lx - gr.getStringWidth(label) * 0.5), math.floor(ly))
    end
    gr.setColor(255, 196, 89, 255)
    local title = "SHIELD ALLOCATION"
    gr.drawString(title, cx - math.floor(gr.getStringWidth(title) * 0.5), cy - math.floor(17 * scale))
    gr.setColor(223, 243, 250, 255)
    for _, row in ipairs({ { "UP/DOWN SELECT", 15 },
            { "LEFT/RIGHT MOVE", 43 },
            { "A APPLY   B CANCEL   X MAX", 75 } }) do
        gr.drawString(row[1], cx - math.floor(gr.getStringWidth(row[1]) * 0.5),
            cy + math.floor(row[2] * scale))
    end
end

function W:draw_power()
    local values = self.power_values
    if not values then return end
    local width, height = gr.getScreenWidth(), gr.getScreenHeight()
    local scale = clipped(height / 1080, 0.72, 1.3)
    local cx, cy = math.floor(width * 0.5), math.floor(height * 0.50)
    local arc_y = cy + math.floor(30 * scale)
    gr.setColor(2, 10, 19, 237)
    gr.drawCircle(math.floor(218 * scale), cx, cy, true)
    for index = 1, 3 do
        local selected = self.power_selected == index
        local arc_radius = POWER_RADII[index] * scale
        for level = 1, 12 do
            if level <= values[index] then
                if selected then gr.setColor(255, 205, 92, 255)
                else gr.setColor(77, 225, 255, 255) end
            else gr.setColor(35, 75, 95, 255) end
            local start_angle = (-178 + (level - 1) * 15) * PI / 180
            local end_angle = (start_angle * 180 / PI + 11) * PI / 180
            for stroke = -2, 2 do
                local r = arc_radius + stroke * scale
                local x1, y1 = cx + math.cos(start_angle) * r, arc_y + math.sin(start_angle) * r
                for part = 1, 4 do
                    local angle = start_angle + (end_angle - start_angle) * part / 4
                    local x2, y2 = cx + math.cos(angle) * r, arc_y + math.sin(angle) * r
                    gr.drawLine(math.floor(x1), math.floor(y1), math.floor(x2), math.floor(y2))
                    x1, y1 = x2, y2
                end
            end
        end
        local label = POWER_LABELS[index] .. "  " .. tostring(values[index]) .. "/12"
        local x = math.floor(cx - gr.getStringWidth(label) * 0.5)
        local y = math.floor(arc_y - arc_radius + 13 * scale)
        if selected then gr.setColor(255, 225, 145, 255)
        else gr.setColor(242, 249, 252, 255) end
        gr.drawString(label, x, y)
    end
    gr.setColor(255, 196, 89, 255)
    local title = "MANUAL POWER"
    gr.drawString(title, cx - math.floor(gr.getStringWidth(title) * 0.5), cy + math.floor(57 * scale))
    gr.setColor(223, 243, 250, 255)
    local hint = "UP/DOWN SELECT   LEFT/RIGHT ADJUST"
    gr.drawString(hint, cx - math.floor(gr.getStringWidth(hint) * 0.5), cy + math.floor(89 * scale))
    hint = "A APPLY & CLOSE   B CANCEL   X MAX"
    gr.drawString(hint, cx - math.floor(gr.getStringWidth(hint) * 0.5), cy + math.floor(119 * scale))
    if self.message and self.message_age > 0 then
        gr.setColor(255, 196, 89, 255)
        gr.drawString(self.message, cx - math.floor(gr.getStringWidth(self.message) * 0.5),
            cy + math.floor(165 * scale))
    end
end

function W:draw()
    if self.dialog_depth > 0 or gr.isVR() then return end
    local previous_font = gr.CurrentFont
    local config = FotGWheelConfig or {}
    local font_name = (config.font_bold == false and "font_" or "font_bold_")
        .. (config.font_size == "large" and "large" or "medium")
    gr.CurrentFont = gr.Fonts[font_name]
    if self.mode == "power" then
        self:draw_power()
        gr.CurrentFont = previous_font
        return
    end
    if self.mode == "shields" then
        self:draw_shields()
        gr.CurrentFont = previous_font
        return
    end
    if not self.mode then
        if self.message and self.message_age > 0 then
            local mx = math.floor(gr.getScreenWidth() * 0.5 - gr.getStringWidth(self.message) * 0.5)
            local my = math.floor(gr.getScreenHeight() * 0.72)
            gr.setColor(3, 12, 22, 244)
            gr.drawRectangle(mx - 14, my - 9, mx + gr.getStringWidth(self.message) + 14,
                my + gr.CurrentFont.Height + 9, true)
            gr.setColor(255, 219, 123, 255)
            gr.drawString(self.message, mx, my)
        end
        gr.CurrentFont = previous_font
        return
    end
    local title, entries, page, pages = self:view()
    local width, height = gr.getScreenWidth(), gr.getScreenHeight()
    local scale = clipped(height / 1080, 0.72, 1.3)
    local cx, cy = math.floor(width * 0.5), math.floor(height * 0.50)
    local radius = math.floor((config.font_size == "large" and 185 or 166) * scale)
    -- The labels need their own backing: the former dark center left them over
    -- explosions, laser bloom and the bright parts of the HUD.
    gr.setColor(2, 10, 19, 236)
    gr.drawCircle(math.floor(radius * 1.19), cx, cy, true)
    gr.setColor(4, 18, 30, 250)
    gr.drawCircle(math.floor(radius * 0.73), cx, cy, true)
    gr.setColor(58, 221, 255, 255)
    gr.drawCircle(radius, cx, cy, false)
    gr.drawCircle(math.floor(radius * 0.73), cx, cy, false)
    for sector = 1, SECTORS do
        local theta = -PI / 2 + (sector - 1) * PI / 4
        local x1 = cx + math.cos(theta) * radius * 0.72
        local y1 = cy + math.sin(theta) * radius * 0.72
        local x2 = cx + math.cos(theta) * radius
        local y2 = cy + math.sin(theta) * radius
        gr.setColor(87, 172, 207, 245)
        gr.drawLine(math.floor(x1), math.floor(y1), math.floor(x2), math.floor(y2))
    end
    for _, entry in ipairs(entries) do
        local theta = -PI / 2 + (entry.sector - 1) * PI / 4
        local x = cx + math.cos(theta) * radius * 1.10
        local y = cy + math.sin(theta) * radius * 1.10
        local label = short_label(entry.name)
        local selected = self.selected == entry.sector
        local label_width = gr.getStringWidth(label)
        local label_height = gr.CurrentFont.Height
        local offset = math.cos(theta) > 0.3 and 8 or
            (math.cos(theta) < -0.3 and -label_width - 8 or -label_width * 0.5)
        local tx, ty = math.floor(x + offset), math.floor(y - label_height * 0.5)
        gr.setColor(2, 9, 17, 249)
        gr.drawRectangle(tx - 9, ty - 5, tx + label_width + 9, ty + label_height + 5, true)
        if selected then
            gr.setColor(255, 203, 82, 255)
            gr.drawRectangle(tx - 9, ty - 5, tx + label_width + 9, ty + label_height + 5, false)
        end
        if entry.active == false then gr.setColor(139, 158, 168, 255)
        elseif selected then gr.setColor(255, 225, 145, 255)
        else gr.setColor(242, 249, 252, 255) end
        gr.drawString(label, tx, ty)
    end
    gr.setColor(255, 196, 89, 255)
    gr.drawString(title, cx - math.floor(gr.getStringWidth(title) * 0.5), cy - math.floor(30 * scale))
    local detail = self.mode == "systems" and "Y Manual power   X Shield allocation"
        or self.comm_open_requested and "Opening communications..."
        or ((self.mode == "macros" or string.sub(self.mode or "", 1, 8) == "mission_") and self:wheel_hint()
            or (pages > 1 and ("Page " .. page .. "/" .. pages) or "Either stick: choose"))
    gr.setColor(223, 243, 250, 255)
    gr.drawString(detail, cx - math.floor(gr.getStringWidth(detail) * 0.5), cy + math.floor(2 * scale))
    local hint = "A  Confirm    B  Cancel"
    gr.drawString(hint, cx - math.floor(gr.getStringWidth(hint) * 0.5), cy + math.floor(29 * scale))
    if self.message and self.message_age > 0 then
        local mw = gr.getStringWidth(self.message)
        local mx = cx - math.floor(mw * 0.5)
        local my = cy + radius + math.floor(76 * scale)
        gr.setColor(2, 9, 17, 249)
        gr.drawRectangle(mx - 10, my - 5, mx + mw + 10, my + gr.CurrentFont.Height + 5, true)
        gr.setColor(255, 196, 89, 255)
        gr.drawString(self.message, mx, my)
    end
    gr.CurrentFont = previous_font
end

-- A scripted HUD gauge is rendered by FSO in each eye's HUD space. Direct gr
-- drawing at fixed screen pixels produces doubled, blurry text in OpenXR.
function W:draw_power_vr(draw, layer)
    local values = self.power_values
    if not values then return end
    local art = self.vr_art
    if layer == "back" and art then
        draw:drawImage(art.power_base, -224, -224)
        for i = 1, 3 do
            draw:drawImage(art.power_bars[i][values[i]], -224, -224)
        end
        if self.power_selected then
            draw:drawImage(art.power_selected[self.power_selected], -224, -224)
        end
    elseif layer == "text" then
        for i = 3, 1, -1 do
            local label = POWER_LABELS[i] .. "  " .. tostring(values[i]) .. "/12"
            draw:drawString(label, -math.floor(gr.getStringWidth(label) * 0.5),
                30 - POWER_RADII[i] + 13)
        end
        local title = "MANUAL POWER"
        draw:drawString(title, -math.floor(gr.getStringWidth(title) * 0.5), 57)
        local hint = "UP / DOWN SELECT   LEFT / RIGHT ADJUST"
        draw:drawString(hint, -math.floor(gr.getStringWidth(hint) * 0.5), 89)
        hint = "A APPLY & CLOSE   B CANCEL   X MAX"
        draw:drawString(hint, -math.floor(gr.getStringWidth(hint) * 0.5), 119)
        if self.message and self.message_age > 0 then
            draw:drawString(self.message, -math.floor(gr.getStringWidth(self.message) * 0.5), 165)
        end
    end
end

function W:draw_shields_vr(draw, layer)
    local values, art = self.shield_values, self.vr_art
    if not values then return end
    local count = #values
    if layer == "back" and art then
        draw:drawImage(art.shield_base, -224, -224)
        for i = 1, count do
            local level = clipped(math.floor(12 * values[i] / (self.shield_max * 2 / count) + 0.5), 0, 12)
            draw:drawImage(art.shield_bars[count][i][level], -224, -224)
        end
        draw:drawImage(art.shield_selected[count][self.shield_selected], -224, -224)
    elseif layer == "text" then
        for i = 1, count do
            local label = shield_label(values, self.shield_max, i)
            local x = count == 4 and (i == 2 and 108 or i == 4 and -108 or 0) or 0
            local y = i == 1 and -125 or
                (i == 3 or (count == 2 and i == 2)) and 112 or -65
            draw:drawString(label, math.floor(x - gr.getStringWidth(label) * 0.5), y)
        end
        for _, row in ipairs({ { "SHIELD ALLOCATION", -17 },
                { "UP/DOWN SELECT", 15 },
                { "LEFT/RIGHT MOVE", 43 },
                { "A APPLY   B CANCEL   X MAX", 75 } }) do
            draw:drawString(row[1], -math.floor(gr.getStringWidth(row[1]) * 0.5), row[2])
        end
    end
end

function W:draw_vr(draw, layer)
    if self.dialog_depth > 0 or not gr.isVR() or not self.vr_gauge then return end
    if layer == "text" then self.vr_draws = self.vr_draws + 1 end
    local previous_font = gr.CurrentFont
    gr.CurrentFont = gr.Fonts["font_bold_medium"]
    if self.mode == "power" then
        self:draw_power_vr(draw, layer)
        gr.CurrentFont = previous_font
        return
    end
    if self.mode == "shields" then
        self:draw_shields_vr(draw, layer)
        gr.CurrentFont = previous_font
        return
    end
    -- HUD draw primitives ignore Lua color state. Precolored textures keep
    -- the backdrop and selection plates legible in both OpenXR eyes.
    if not self.mode then
        if self.message and self.message_age > 0 then
            local width = gr.getStringWidth(self.message)
            local height = gr.CurrentFont.Height
            if layer == "back" and self.vr_art then
                local plate_width = self:vr_plate_width(width + 24)
                draw:drawImage(self.vr_art.labels[plate_width], -plate_width / 2, 190)
            elseif layer == "text" then
                draw:drawString(self.message, -width / 2, 196)
            end
        end
        gr.CurrentFont = previous_font
        return
    end
    local title, entries, page, pages = self:view()
    local radius = 220
    local function centered(message, y)
        draw:drawString(message, -math.floor(gr.getStringWidth(message) * 0.5), y)
    end
    if layer == "back" and self.vr_art then
        if draw:drawImage(self.vr_art.wheel, -224, -224) then
            self.vr_image_ok = self.vr_image_ok + 1
        else
            self.vr_image_fail = self.vr_image_fail + 1
        end
    end
    for _, entry in ipairs(entries) do
        local theta = -PI / 2 + (entry.sector - 1) * PI / 4
        local x = math.cos(theta) * radius * 1.25
        local y = math.sin(theta) * radius * 1.25
        local label = short_label(entry.name)
        local width, height = gr.getStringWidth(label), gr.CurrentFont.Height
        local offset = math.cos(theta) > 0.3 and 8 or
            (math.cos(theta) < -0.3 and -width - 8 or -width * 0.5)
        local tx, ty = math.floor(x + offset), math.floor(y - height * 0.5)
        if layer == "back" and self.vr_art then
            local plate_width = self:vr_plate_width(width + 24)
            local plates = self.selected == entry.sector and self.vr_art.selected or self.vr_art.labels
            draw:drawImage(plates[plate_width],
                tx + math.floor((width - plate_width) * 0.5),
                ty + math.floor((height - 48) * 0.5))
        elseif layer == "text" then
            draw:drawString(label, tx, ty)
        end
    end
    if layer == "text" then
        centered(title, -28)
        centered(self.mode == "systems" and "Y Manual power   X Shield allocation"
            or self.comm_open_requested and "Opening communications..."
            or ((self.mode == "macros" or string.sub(self.mode or "", 1, 8) == "mission_") and self:wheel_hint()
                or (pages > 1 and ("Page " .. page .. "/" .. pages) or "Either stick: choose")), 4)
        centered("A  Confirm    B  Cancel", 32)
    end
    gr.CurrentFont = previous_font
end

function W:vr_plate_width(width)
    for _, candidate in ipairs({ 128, 192, 256, 320, 384, 448, 512, 640 }) do
        if width <= candidate then return candidate end
    end
    return 640
end

function W:ensure_vr_art()
    if self.vr_art then return end
    local art = { labels = {}, selected = {}, power_bars = {}, power_selected = {},
        shield_bars = {}, shield_selected = {} }
    art.wheel = gr.loadTexture("fotg_vr_wheel")
    art.power_base = gr.loadTexture("fotg_vr_power_base")
    for i = 1, 3 do
        art.power_bars[i] = {}
        art.power_selected[i] = gr.loadTexture("fotg_vr_power_selected_" .. i)
        for level = 0, 12 do
            art.power_bars[i][level] = gr.loadTexture("fotg_vr_power_" .. i .. "_" .. level)
        end
    end
    art.shield_base = gr.loadTexture("fotg_vr_shield_base")
    for _, count in ipairs({ 2, 4 }) do
        art.shield_bars[count], art.shield_selected[count] = {}, {}
        for i = 1, count do
            art.shield_bars[count][i] = {}
            art.shield_selected[count][i] = gr.loadTexture("fotg_vr_shield_selected_" .. count .. "_" .. i)
            for level = 0, 12 do
                art.shield_bars[count][i][level] = gr.loadTexture(
                    "fotg_vr_shield_" .. count .. "_" .. i .. "_" .. level)
            end
        end
    end
    for _, width in ipairs({ 128, 192, 256, 320, 384, 448, 512, 640 }) do
        art.labels[width] = gr.loadTexture("fotg_vr_label_" .. width)
        art.selected[width] = gr.loadTexture("fotg_vr_selected_" .. width)
    end
    self.vr_art = art
end

function W:ensure_vr_gauge()
    if not gr.isVR() or self.vr_gauge then return end
    -- This gauge is attached to the active ship HUD; FSO can look it up by
    -- Name: there. A default scripted gauge would not render for FotG ships.
    local gauges = {}
    for _, layer in ipairs({ "back", "lines", "text" }) do
        local gauge = hu.getHUDGaugeHandle("FotG VR " .. layer)
        if not gauge then return end
        gauges[layer] = gauge
    end
    self.vr_gauge = gauges
    self:ensure_vr_art()
    for layer, gauge in pairs(gauges) do
        local this_layer = layer
        gauge.RenderFunction = function(draw) W:draw_vr(draw, this_layer) end
    end
end

function W:mission_start()
    self.state = "GS_STATE_GAME_PLAY"
    ba.setButtonControlMode(BUTTON_MODE_ADDITIVE)
    self:close_panel(false)
    self.shield_pending = nil
    self.power_pending = nil
    self.prior_buttons = 0
    self:ipc_invalidate()
    self.hold_elapsed, self.hold_fired = {}, {}
    self.input_age = 10
    self.vr_gauge = nil
    self:ensure_vr_gauge()
    self:publish_state()
end

function W:mission_end()
    self:precision_release()
    self.precision_failed = nil
    self:close_panel(false)
    self.shield_pending = nil
    self.power_pending = nil
    self.pending_actions = {}
    self.vr_gauge = nil
    -- FotG's stock scripts do not set button-control mode; restore the engine
    -- default when a mission ends so the addon has no menu-side control state.
    ba.setButtonControlMode(BUTTON_MODE_NORMAL)
    self.state = "GS_STATE_MAIN_MENU"
    self:publish_state()
end

if not IS_STANDALONE then
    engine.addHook("On Dialog Init", function() W:dialog_open() end)
    engine.addHook("On Dialog Frame", function() W:dialog_frame() end)
    engine.addHook("On Dialog Close", function() W:dialog_close() end)
    -- The bridge reads the stick for selection. Suppress flight actions while a
    -- wheel is visible, even if the pilot also bound that physical stick here.
    for _, action in ipairs({ "JOY_HEADING_AXIS", "JOY_PITCH_AXIS", "JOY_BANK_AXIS",
            "JOY_REL_THROTTLE_AXIS", "JOY_ABS_THROTTLE_AXIS" }) do
        local binding = io.Keybinding[action]
        if binding then
            binding:registerHook(function() return W.mode ~= nil end, true, true)
        end
    end
    -- A is reserved by the wheel profile, but catch a leftover primary-fire
    -- binding as a second line of defense while a panel is open.
    local primary = io.Keybinding["FIRE_PRIMARY"]
    if primary then
        primary:registerHook(function() return W.mode ~= nil end, true, true)
    end
    engine.addHook("On State Start", function()
        W.state = tostring(hv.NewState)
        W:publish_state()
    end)
    engine.addHook("On Frame", function() W:ensure_flight_axes() end,
        { State = "GS_STATE_MAIN_MENU" })
    engine.addHook("On Gameplay Start", function() W:mission_start() end)
    engine.addHook("On Mission About To End", function() W:mission_end() end)
    engine.addHook("On Frame", function()
        if not gr.isVR() then W:ensure_flight_axes(); W:frame() end
    end,
        { State = "GS_STATE_GAME_PLAY" })
    -- In OpenXR, On Frame runs once per eye. Input and timers must run once per
    -- simulation step or held actions can fire twice.
    engine.addHook("On Simulation", function()
        if gr.isVR() then W:ensure_vr_gauge(); W:ensure_flight_axes(); W:frame() end
    end,
        { State = "GS_STATE_GAME_PLAY" })
    engine.addHook("On HUD Draw", function() W:draw() end,
        { State = "GS_STATE_GAME_PLAY" })
end
