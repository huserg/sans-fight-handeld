-- Frame tracer (dev-only, excluded from builds). Loaded by the autopilot when
-- SANS_TRACE is set: writes one JSON object per fixed tick (heart, zone, HP/KR,
-- every entity's scalar fields) plus every sound start, for diffing against a
-- trace of the original C2 game. Tick 0 is the first tick of the attack phase.
--
-- Env:
--   SANS_TRACE          output file path (absolute)
--   SANS_TRACE_INPUTS   "tick:down:key,tick:up:key,..." (ticks from tick 0)
--   SANS_TRACE_GODMODE  1 = refill HP when it drops below 20 (same as the C2 tracer)
--   SANS_TRACE_SEED     1 = replace math.random with the C2 tracer's seeded stream
--   SANS_TRACE_SHOTS    see below

local Game = require("src.core.game")
local Audio = require("src.systems.audio")

local outPath = os.getenv("SANS_TRACE")

-- Traces run unattended: report a crash and quit instead of showing the error screen.
function love.errorhandler(msg)
    io.stderr:write(debug.traceback(tostring(msg), 2), "\n")
end
local godMode = os.getenv("SANS_TRACE_GODMODE") == "1"

-- SANS_TRACE_SHOTS "t1,t2,...": PNGs of those ticks land in the save dir as trace_<t>.png
local shotTicks = {}
for t in (os.getenv("SANS_TRACE_SHOTS") or ""):gmatch("%d+") do shotTicks[tonumber(t)] = true end

local inputs = {}
for tick, act, key in (os.getenv("SANS_TRACE_INPUTS") or ""):gmatch("(%d+):(%a+):(%w+)") do
    table.insert(inputs, { tonumber(tick), act == "down", key })
end

local held = {}
local prevIsDown = love.keyboard.isDown
love.keyboard.isDown = function(...)
    for _, k in ipairs({ ... }) do
        if held[k] then return true end
    end
    return prevIsDown(...)
end

local classNames = {}
for _, name in ipairs({ "bone", "bone_stab", "gaster_blaster", "platform" }) do
    local ok, cls = pcall(require, "src.entities." .. name)
    if ok then classNames[cls] = name end
end

local function encode(v)
    local t = type(v)
    if t == "number" then
        if v ~= v or v == math.huge or v == -math.huge then return "null" end
        return string.format("%.3f", v):gsub("%.?0+$", "")
    elseif t == "boolean" then
        return tostring(v)
    elseif t == "string" then
        return string.format("%q", v):gsub("\\\n", "\\n")
    elseif t == "table" then
        local parts = {}
        if #v > 0 then
            for _, x in ipairs(v) do parts[#parts + 1] = encode(x) end
            return "[" .. table.concat(parts, ",") .. "]"
        end
        for k, x in pairs(v) do parts[#parts + 1] = encode(tostring(k)) .. ":" .. encode(x) end
        return "{" .. table.concat(parts, ",") .. "}"
    end
    return "null"
end

local function scalars(obj)
    local r = {}
    for k, v in pairs(obj) do
        local t = type(v)
        if t == "number" or t == "boolean" or t == "string" then r[k] = v end
    end
    return r
end

local tick = -1
local sounds = {}
local origSfx, origMusic = Audio.playSfx, Audio.playMusic
Audio.playSfx = function(self, name, ...)
    table.insert(sounds, { tick, name, false })
    return origSfx(self, name, ...)
end
Audio.playMusic = function(self, name, loop, ...)
    table.insert(sounds, { tick, name, loop and true or false })
    return origMusic(self, name, loop, ...)
end

local file = assert(io.open(outPath, "w"))
file:write('{"frames":[\n')
local first = true

local innerUpdate = love.update
function love.update(dt)
    if tick >= 0 then
        for _, e in ipairs(inputs) do
            if e[1] == tick then held[e[3]] = e[2] end
        end
    end
    innerUpdate(dt)
    local b = Game.state == "battle" and Game.currentState
    if not b then return end
    if tick < 0 then
        if b.phaseName ~= "attack" then return end
        tick = 0
    else
        tick = tick + 1
    end
    if godMode and Game.hp < 20 then Game.hp = Game.maxHp end
    local h, z = b.playerHeart, b.combatZone
    local ents = {}
    for _, e in ipairs(b.entities or {}) do
        local s = scalars(e)
        s.cls = classNames[getmetatable(e)] or "?"
        s.id = tostring(e):match("0x%x+") or tostring(e)
        if e.getHitbox then s.hb = { e:getHitbox() } end
        if e.getBodyRect then s.body = { e:getBodyRect() } end
        if e.getWarnRect then s.warn = { e:getWarnRect() } end
        local beam = e.getBeamHitbox and e:getBeamHitbox()
        if beam then s.beam = { beam.x1, beam.y1, beam.x2, beam.y2, beam.width } end
        ents[#ents + 1] = s
    end
    local frame = {
        t = tick, hp = Game.hp, kr = b.karma and b.karma.kr or 0, phase = b.phaseName,
        heart = h and scalars(h) or {},
        zone = z and { z.x1, z.y1, z.x2, z.y2 } or {},
        e = ents,
    }
    file:write((first and "" or ",\n") .. encode(frame))
    first = false
    if shotTicks[tick] then
        love.graphics.captureScreenshot(function(img)
            img:encode("png", "trace_" .. tick .. ".png")
        end)
    end
end

local innerQuit = love.quit
function love.quit()
    file:write('\n],"sounds":' .. encode(sounds) .. "}\n")
    file:close()
    if innerQuit then return innerQuit() end
end

-- Same MINSTD stream as the C2 tracer, so RND opcodes draw identical values.
if os.getenv("SANS_TRACE_SEED") then
    local seed = 12345
    math.random = function(a, b)
        seed = (seed * 48271) % 2147483647
        local u = seed / 2147483647
        if not a then return u end
        if not b then a, b = 1, a end
        return a + math.floor(u * (b - a + 1))
    end
end
