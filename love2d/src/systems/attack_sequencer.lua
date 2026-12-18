-- Attack Sequencer
-- Executes attack timelines from CSV data using a delay-based program counter.
-- Each event's time column is a delay *after* the previous executed line,
-- not an absolute timestamp.

local AttackParser = require("src.systems.attack_parser")
local Constants = require("src.core.constants")
local Audio = require("src.systems.audio")
local Bone = require("src.entities.bone")
local GasterBlaster = require("src.entities.gaster_blaster")
local Platform = require("src.entities.platform")
local BoneStab = require("src.entities.bone_stab")
local AttackVM = require("src.systems.attack_vm")

local AttackSequencer = {}
AttackSequencer.__index = AttackSequencer

-- Safety net against malformed CSV programs (0-delay infinite loops)
local MAX_LINES_PER_FRAME = 2000

-- SansShake intensity of a blaster firing (Battle.xml).
local BLAST_SHAKE = 5

-- Width of BoneV and height of BoneH in the original.
local BONE_THICKNESS = 10

-- Repeated spawns are offset *along the travel axis* (matches the original
-- BoneVRepeat/BoneHRepeat/PlatformRepeat: X = StartX - cos(Dir*90)*Spacing*i,
-- Y = StartY - sin(Dir*90)*Spacing*i, with direction 0=right,1=down,2=left,3=up).
local DIR_COS = { [0] = 1, [1] = 0, [2] = -1, [3] = 0 }
local DIR_SIN = { [0] = 0, [1] = 1, [2] = 0, [3] = -1 }
local function repeatOffset(direction, spacing, i)
    local d = direction or 0
    spacing = spacing or 0
    return -(DIR_COS[d] or 0) * spacing * i, -(DIR_SIN[d] or 0) * spacing * i
end

-- Spawn a moving wall of vertical bone pairs leaving a sine-wave gap, matching the
-- original SineBones: fixed 39px gap, sine amplitude 28 at frequency i/3, columns
-- entering from BBoxRight (spacing > 0, moving left) or BBoxLeft (spacing < 0, right).
local function spawnSineBones(seq, count, spacing, speed, height)
    local cz = seq.battle.combatZone
    if not cz then return end

    local zx1, zy1, zx2, zy2 = cz:getBounds()

    local function addBone(x, top, length, direction)
        local bone = Bone.new(x + BONE_THICKNESS / 2, top + length / 2, length, "vertical", 0)
        local vx = (direction == 0) and speed or -speed
        bone:setVelocity(vx, 0)
        -- No lifetime: layout-edge culling is authoritative (BTS has no timer).
        seq.battle:addEntity(bone)
    end

    for i = 0, count - 1 do
        local x, direction
        if spacing < 0 then
            x = zx1 + spacing * i
            direction = 0                                   -- enters from left, moves right
        else
            x = zx2 + spacing * i
            direction = 2                                   -- enters from right, moves left
        end

        local sine = math.floor(math.sin(i / 3) * 28)
        local topY = zy1 + 6
        addBone(x, topY, height + sine, direction)          -- top bone

        local botY = zy1 + 6 + height + sine + 39           -- 39px gap below the top bone
        addBone(x, botY, (zy2 - 5) - botY, direction)       -- bottom bone
    end
end

function AttackSequencer.new(battle)
    local self = setmetatable({}, AttackSequencer)

    self.battle = battle
    self.events = {}
    self.labels = {}
    self.vm = AttackVM.new()
    self.pc = 1
    self.waitTimer = 0
    self.paused = false
    self.tlPaused = false
    self.pendingResumeOnResize = false
    self.running = false
    self.finished = false

    self.handlers = {}
    self.rawHandlers = {}
    self:registerHandlers()

    return self
end

function AttackSequencer:registerHandlers()
    -- End attack
    self.handlers["EndAttack"] = function(params)
        self.finished = true
        self.running = false
    end

    -- Heart mode (0=red, 1=blue)
    self.handlers["HeartMode"] = function(params)
        local mode = params[1] or 0
        if self.battle.playerHeart then
            if mode == 0 then
                self.battle.playerHeart:setMode(Constants.HEARTMODE_RED)
            else
                self.battle.playerHeart:setMode(Constants.HEARTMODE_BLUE)
            end
        end
    end

    -- Heart teleport
    self.handlers["HeartTeleport"] = function(params)
        local x, y = params[1], params[2]
        if self.battle.playerHeart and x and y then
            self.battle.playerHeart:teleport(x, y)
        end
        self.battle.hideHeart = false
    end

    -- Combat zone resize (animated); "TLResume" resumes the timeline
    -- once the resize animation completes
    self.handlers["CombatZoneResize"] = function(params)
        local x1, y1, x2, y2 = params[1], params[2], params[3], params[4]
        local mode = params[5] or ""
        if self.battle.combatZone and x1 and y1 and x2 and y2 then
            self.battle.combatZone:resizeTo(x1, y1, x2, y2)
            if mode == "TLResume" then
                self.pendingResumeOnResize = true
            end
        end
    end

    -- Combat zone resize instant
    self.handlers["CombatZoneResizeInstant"] = function(params)
        local x1, y1, x2, y2 = params[1], params[2], params[3], params[4]
        if self.battle.combatZone and x1 and y1 and x2 and y2 then
            self.battle.combatZone:setSize(x1, y1, x2, y2)
        end
    end

    -- Timeline pause/resume
    self.handlers["TLPause"] = function(params)
        self.tlPaused = true
    end

    self.handlers["TLResume"] = function(params)
        self.tlPaused = false
    end

    -- CSV x,y is the bone's top-left corner (the original 9-patch anchor).
    -- Bone itself positions from its center.
    local function spawnBone(orientation, x, y, length, direction, speed, color)
        local cx, cy
        if orientation == "vertical" then
            cx, cy = x + BONE_THICKNESS / 2, y + length / 2
        else
            cx, cy = x + length / 2, y + BONE_THICKNESS / 2
        end
        local bone = Bone.new(cx, cy, length, orientation, color or 0)

        direction = direction or 0
        speed = speed or 200
        local vx, vy = 0, 0
        if direction == 0 then vx = speed
        elseif direction == 1 then vy = speed
        elseif direction == 2 then vx = -speed
        elseif direction == 3 then vy = -speed end

        bone:setVelocity(vx, vy)
        -- No lifetime: layout-edge culling is authoritative (BTS has no timer).
        self.battle:addEntity(bone)
    end

    -- Vertical bone: x (center), y (top edge), height, direction, speed, color
    self.handlers["BoneV"] = function(params)
        local x, y, length = params[1], params[2], params[3]
        if x and y and length then
            spawnBone("vertical", x, y, length, params[4], params[5], params[6])
        end
    end

    -- Horizontal bone: x (left edge), y (center), width, direction, speed, color
    self.handlers["BoneH"] = function(params)
        local x, y, length = params[1], params[2], params[3]
        if x and y and length then
            spawnBone("horizontal", x, y, length, params[4], params[5], params[6])
        end
    end

    -- Vertical bones repeated across X: startX, y, height, direction, speed, count, spacing
    self.handlers["BoneVRepeat"] = function(params)
        local x, y, length, direction, speed, count, spacing =
            params[1], params[2], params[3], params[4], params[5], params[6], params[7]
        if x and y and length and count then
            for n = 0, count - 1 do
                local dx, dy = repeatOffset(direction, spacing, n)
                spawnBone("vertical", x + dx, y + dy, length, direction, speed)
            end
        end
    end

    -- Horizontal bones repeated down Y: x, startY, width, direction, speed, count, spacing
    self.handlers["BoneHRepeat"] = function(params)
        local x, y, length, direction, speed, count, spacing =
            params[1], params[2], params[3], params[4], params[5], params[6], params[7]
        if x and y and length and count then
            for n = 0, count - 1 do
                local dx, dy = repeatOffset(direction, spacing, n)
                spawnBone("horizontal", x + dx, y + dy, length, direction, speed)
            end
        end
    end

    -- Sound effects
    -- Sound name is the original audio file name; the optional second
    -- parameter is its playback rate.
    self.handlers["Sound"] = function(params)
        local soundName = params[1]
        if soundName and soundName ~= "" then
            local key = soundName:sub(1, 1):lower() .. soundName:sub(2)
            Audio:playSfx(key, nil, tonumber(params[2]))
        end
    end

    -- Gaster Blaster
    -- Params (Battle.xml): Size, StartX, StartY, EndX, EndY, EndAng, Timer(charge), BlastTime(beam hold).
    self.handlers["GasterBlaster"] = function(params)
        local size, startX, startY, endX, endY, endAng, chargeTime, blastTime =
            params[1], params[2], params[3], params[4], params[5], params[6], params[7], params[8]

        if endX and endY then
            local blaster = GasterBlaster.new(
                startX or endX,
                startY or endY,
                endX,
                endY,
                endAng or 0,
                size or 0
            )
            -- charge = WAIT duration, blast = beam hold duration (do not conflate).
            blaster:setTiming(chargeTime or 0, blastTime or 0)
            blaster.onFire = function() self.battle.shake:start(BLAST_SHAKE) end
            self.battle:addEntity(blaster)
        end
    end

    -- Black screen (flash effect)
    self.handlers["BlackScreen"] = function(params)
        local state = params[1]
        if self.battle.setBlackScreen then
            self.battle:setBlackScreen(state == 1)
        end
    end

    -- Sans animations
    self.handlers["SansAnimation"] = function(params)
        if self.battle.sans then self.battle.sans:setAnimation(params[1]) end
    end

    self.handlers["SansHead"] = function(params)
        if self.battle.sans then self.battle.sans:setHead(params[1]) end
    end

    self.handlers["SansBody"] = function(params)
        if self.battle.sans then self.battle.sans:setBody(params[1]) end
    end

    self.handlers["SansTorso"] = function(params)
        if self.battle.sans then self.battle.sans:setTorso(params[1]) end
    end

    self.handlers["SansSweat"] = function(params)
        if self.battle.sans then self.battle.sans:setSweatLevel(params[1]) end
    end

    self.handlers["SansX"] = function(params)
        if self.battle.sans and params[1] then self.battle.sans:moveTo(params[1]) end
    end

    self.handlers["SansRepeat"] = function(params)
        if self.battle.sans then self.battle.sans:startScroll() end
    end

    self.handlers["SansEndRepeat"] = function(params)
        if self.battle.sans then self.battle.sans:stopScroll() end
    end

    self.handlers["SansText"] = function(params)
        self.tlPaused = true
        self.battle:showSansText(params[1] or "", function() self.tlPaused = false end)
    end

    -- Stores the heart position into two variables (raw names, no $)
    self.rawHandlers["GetHeartPos"] = function(params)
        local heart = self.battle.playerHeart
        if heart and params[1] and params[2] then
            self.vm:setVar(params[1], heart.x)
            self.vm:setVar(params[2], heart.y)
        end
    end

    -- Slam direction (Param0) doubles as the gravity direction:
    -- 0=right, 1=down, 2=left, 3=up (C2 Angle = floor(Param0)*90).
    local SLAM_GRAVITY = { [0] = "right", [1] = "down", [2] = "left", [3] = "up" }

    self.handlers["SansSlam"] = function(params)
        if self.battle.playerHeart then
            local dir = params[1] or 1
            -- The original forces blue (gravity) mode before slamming the soul.
            self.battle.playerHeart:setMode(Constants.HEARTMODE_BLUE)
            self.battle.playerHeart:setGravityDirection(SLAM_GRAVITY[dir] or "down")
            self.battle.playerHeart:slam(dir)
        end
    end

    self.handlers["SansSlamDamage"] = function(params)
        if self.battle.playerHeart then
            self.battle.playerHeart:setSlamDamage(params[1] == 1)
        end
    end

    self.handlers["HeartMaxFallSpeed"] = function(params)
        if self.battle.playerHeart and params[1] then
            self.battle.playerHeart:setMaxFallSpeed(params[1])
        end
    end

    self.handlers["CombatZoneSpeed"] = function(params)
        if self.battle.combatZone and params[1] then
            self.battle.combatZone:setSpeed(params[1])
        end
    end

    -- Bone stab: a wall of bones pops from one side after a warning
    self.handlers["BoneStab"] = function(params)
        local direction, distance, warnTime, stayTime =
            params[1], params[2], params[3], params[4]
        if direction and self.battle.combatZone then
            self.battle:addEntity(BoneStab.new(
                self.battle.combatZone, direction, distance, warnTime, stayTime))
        end
    end

    -- Sine bones: a moving wall of vertical bones leaving a sine-wave gap
    self.handlers["SineBones"] = function(params)
        local count, spacing, speed, height =
            params[1], params[2], params[3], params[4]
        if not (count and spacing and speed and height) then return end
        spawnSineBones(self, count, spacing, speed, height)
    end

    -- Platform (blue soul mode): x (left), y (top), width, direction, speed, reverse
    self.handlers["Platform"] = function(params)
        local x, y, width = params[1], params[2], params[3]
        if x and y and width then
            self.battle:addEntity(
                Platform.new(x, y, width, params[4], params[5], params[6],
                    self.battle.combatZone))
        end
    end

    -- Many platforms across X: startX, startY, width, direction, speed, count, spacing
    self.handlers["PlatformRepeat"] = function(params)
        local x, y, width, direction, speed, count, spacing =
            params[1], params[2], params[3], params[4], params[5], params[6], params[7]
        if x and y and width and count then
            for n = 0, count - 1 do
                local dx, dy = repeatOffset(direction, spacing, n)
                self.battle:addEntity(
                    Platform.new(x + dx, y + dy, width, direction, speed, 0,
                        self.battle.combatZone))
            end
        end
    end
end

function AttackSequencer:loadProgram(events, labels)
    self.events = events
    self.labels = labels or {}
    self.vm = AttackVM.new()
    self.pc = 1
    self.waitTimer = 0
    self.paused = false
    self.tlPaused = false
    self.pendingResumeOnResize = false
    self.running = true
    self.finished = false

    -- Reset per-attack heart physics so values don't leak between attacks
    if self.battle.playerHeart and self.battle.playerHeart.resetForAttack then
        self.battle.playerHeart:resetForAttack()
    end

    -- Reset Sans pose/scroll state so a dangling SansRepeat (no SansEndRepeat)
    -- or a held hand pose doesn't leak into the next attack.
    if self.battle.sans and self.battle.sans.resetForAttack then
        self.battle.sans:resetForAttack()
    end
end

function AttackSequencer:loadAttack(name)
    local path = "attacks/" .. name .. ".csv"
    local events, labels = AttackParser.loadFromFile(path)

    if not events then
        print("Failed to load attack: " .. name)
        return false
    end

    self:loadProgram(events, labels)
    return true
end

function AttackSequencer:pause()
    self.paused = true
end

function AttackSequencer:resume()
    self.paused = false
end

function AttackSequencer:stop()
    self.running = false
    self.finished = true
end

function AttackSequencer:update(dt)
    if not self.running or self.paused or self.finished then
        return
    end

    self:checkPendingResume()

    if self.tlPaused then
        return
    end

    local executed = 0
    while self.running and not self.finished and not self.tlPaused do
        local event = self.events[self.pc]

        if not event then
            self.finished = true
            self.running = false
            break
        end

        local delay = tonumber(self.vm:resolve(event.time)) or 0
        if self.waitTimer < delay then
            break
        end

        self.waitTimer = self.waitTimer - delay
        self:executeEvent(event)

        executed = executed + 1
        if executed >= MAX_LINES_PER_FRAME then
            print("AttackSequencer: line budget exceeded, possible infinite loop")
            break
        end
    end

    -- The original Timeline adds dt only after running the lines that are due.
    if not self.tlPaused then
        self.waitTimer = self.waitTimer + dt
    end
end

function AttackSequencer:checkPendingResume()
    if self.pendingResumeOnResize
        and self.battle.combatZone
        and not self.battle.combatZone:isResizing() then
        self.pendingResumeOnResize = false
        self.tlPaused = false
    end
end

function AttackSequencer:executeEvent(event)
    local command = event.command

    -- Labels and blank-line placeholders only consume their delay
    if command == "NOP" or command:sub(1, 1) == ":" then
        self.pc = self.pc + 1
        return
    end

    if self.vm:isOp(command) then
        local jump = self.vm:execute(command, event.params)
        if jump then
            self:applyJump(jump)
        else
            self.pc = self.pc + 1
        end
        return
    end

    local rawHandler = self.rawHandlers and self.rawHandlers[command]
    if rawHandler then
        rawHandler(event.params)
        self.pc = self.pc + 1
        return
    end

    local handler = self.handlers[command]
    if handler then
        handler(self:resolveParams(event.params))
    else
        print("Unknown attack command: " .. command)
    end
    self.pc = self.pc + 1
end

function AttackSequencer:applyJump(jump)
    if jump.type == "rel" then
        self.pc = self.pc + jump.offset
    else
        local target = jump.target
        if type(target) == "number" then
            self.pc = target
        else
            local line = self.labels[target]
            if line then
                self.pc = line
            else
                print("Unknown jump label: " .. tostring(target))
                self.pc = #self.events + 1
            end
        end
    end

    if self.pc < 1 then
        print("AttackSequencer: jump target out of range, stopping program")
        self.pc = #self.events + 1
    end
end

-- Handlers receive concrete values: $vars substituted, empty cells left
-- nil so positional indexing stays aligned with the CSV columns
function AttackSequencer:resolveParams(params)
    local resolved = {}
    for i = 1, #params do
        local value = params[i]
        if value ~= "" then
            resolved[i] = self.vm:resolve(value)
        end
    end
    return resolved
end

function AttackSequencer:isRunning()
    return self.running
end

function AttackSequencer:isFinished()
    return self.finished
end

return AttackSequencer
