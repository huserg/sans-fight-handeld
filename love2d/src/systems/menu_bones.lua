-- Menu bones: bones that attack the player's soul during the player-turn menu.
-- Faithful port of the BTS "MenuBones" event group (Event sheets/Battle.xml,
-- ~lines 6137-6474) and its spawn gates in the EndAttack handler (~1419-1469).
--
-- BTS mechanic (verified from the source, not guessed):
--   * During the player menu the PlayerHeart soul IS the menu cursor: the engine
--     snaps it to the selected button's "Heart" image point (Battle.xml MenuState
--     positioning, ~2657-2752). Navigating FIGHT/ACT/ITEM/MERCY moves the soul to
--     that button. The menu bones threaten the soul at exactly those cursor spots.
--   * MenuBoneLeft  (Battle.xml 6158-6249): created at (-10,270), a vertical bone
--     that oscillates horizontally near the top-left via
--         X = -30 + abs(sin(600*Timer/pi)) * 105    (Y stays 270)
--     i.e. it sweeps across the FIGHT/enemy-select cursor zone. Damage 1.
--   * MenuBoneBottom (Battle.xml 6250-6463): rises from the layout bottom, snaps
--     its X to a button's BBoxRight, then travels left across the bottom button
--     row (the 4 action-button positions) and drops back down. Damage 1.
--
-- Spawn gating (Battle.xml EndAttack, SansLegs.HitAttempts):
--   MenuBoneLeft   : HitAttempts > 13 AND != 16 AND != 17 AND <= 22
--                    => HitAttempts in {14,15,18,19,20,21,22}
--   MenuBoneBottom : HitAttempts > 15 AND <= 22
--                    => HitAttempts in {16,17,18,19,20,21,22}
-- This yields the tester's phase description for the REAL battle: top-left only
-- first, then bottom only (16,17 where Left is excluded), then both (18-22).
--
-- Port progression mapping: turn_manager.index is the HitAttempts equivalent
-- offset by the two pre-menu turns (index 1 = sans_intro, index 2 = first real
-- attack at HitAttempts 0). Therefore HitAttempts = index - 2.

local Bone = require("src.entities.bone")
local Audio = require("src.systems.audio")

local MenuBones = {}
MenuBones.__index = MenuBones

-- Layout reference matches BTS (640x480); coordinates map 1:1.
local LAYOUT_H = 480

-- MenuBoneLeft geometry (Battle.xml 6158-6249).
local LEFT_SPAWN_X   = -10
local LEFT_Y         = 270
local LEFT_OSC_BASE  = -30          -- X = base + abs(sin(600*t/pi)) * amp
local LEFT_OSC_AMP   = 105
local LEFT_LENGTH    = 40           -- vertical bone length (visual)

-- MenuBoneBottom geometry (Battle.xml 6250-6463).
local BOTTOM_RISE_TARGET_Y = 440    -- rises to here, then sweeps left
local BOTTOM_RISE_SPEED    = 300    -- px/s upward (State 0)
local BOTTOM_SWEEP_SPEED   = 150    -- px/s leftward (State 1)
local BOTTOM_DROP_SPEED    = 300    -- px/s downward (State 2)
local BOTTOM_SPAWN_PERIOD  = 0.6    -- BottomBoneTimer wraps every 0.6s
local BOTTOM_LENGTH        = 40

-- The 4 action-button positions in the port (battle_ui BUTTON_X / BUTTONS_Y,
-- frame 110x44). BBoxRight = button left + frame width; BBoxLeft = button left.
local BUTTON_X      = { 32, 184, 344, 496 }
local BUTTON_W      = 110   -- BTS BattleScreen.xml button width
local BUTTON_Y_TOP  = 432

-- Contact-damage gate: matches the per-frame collision cooldown used elsewhere.
local DAMAGE_COOLDOWN = 0.033

-- ---------------------------------------------------------------------------
-- Pure spawn-gating logic (unit-tested in tests/test_menu_bones.lua)
-- ---------------------------------------------------------------------------

-- Translate the turn_manager progression index into the BTS HitAttempts value.
function MenuBones.hitAttemptsFor(index)
    return (index or 0) - 2
end

-- Which menu bones spawn for a given progression index. Returns two booleans:
-- (spawnLeft, spawnBottom). Mirrors the BTS EndAttack spawn gates exactly.
function MenuBones.spawnGate(index)
    local h = MenuBones.hitAttemptsFor(index)
    local left   = (h > 13) and (h ~= 16) and (h ~= 17) and (h <= 22)
    local bottom = (h > 15) and (h <= 22)
    return left, bottom
end

-- ---------------------------------------------------------------------------
-- Lifecycle
-- ---------------------------------------------------------------------------

function MenuBones.new()
    local self = setmetatable({}, MenuBones)
    self:reset()
    return self
end

function MenuBones:reset()
    self.bones      = {}     -- active bone instances
    self.hasLeft    = false  -- a single persistent left sweeper exists
    self.leftBone   = nil    -- cached reference to the left bone
    self.spawnBottom = false -- whether the bottom spawner is running
    self.bottomTimer = 0
    self.bottomAlternate = 0 -- alternates the button pair each spawn wave
    self.leftTimer   = 0
end

-- Configure which bones are active for this player turn, from the progression
-- index. Spawns the persistent MenuBoneLeft immediately; the bottom spawner
-- runs continuously while active. Call once per turn (resets all prior state).
function MenuBones:configure(index)
    self:reset()
    local left, bottom = MenuBones.spawnGate(index)

    if left then
        self.hasLeft = true
        local bone = Bone.new(LEFT_SPAWN_X, LEFT_Y, LEFT_LENGTH, "vertical", 0)
        bone:setDamage(1)
        bone.isMenuBone = true
        bone.menuRole = "left"
        self.leftBone = bone   -- cache direct reference for O(1) update access
        table.insert(self.bones, bone)
    end

    self.spawnBottom = bottom
end

-- Clear all menu bones (BTS MenuBonesOff, called in StartAttack and on turn end).
function MenuBones:clear()
    self:reset()
end

-- True when any menu bone is active for the current turn.
function MenuBones:isActive()
    return self.hasLeft or self.spawnBottom
end

-- ---------------------------------------------------------------------------
-- Update
-- ---------------------------------------------------------------------------

function MenuBones:update(dt)
    -- MenuBoneLeft: horizontal oscillation about the top-left (Battle.xml 6201).
    if self.hasLeft and self.leftBone then
        self.leftTimer = self.leftTimer + dt
        local newX = LEFT_OSC_BASE
            + math.abs(math.sin(600 * self.leftTimer / math.pi)) * LEFT_OSC_AMP
        -- BTS asymmetry (Battle.xml 6201): while bone.X > 64, Timer is decremented
        -- by an extra dt*0.72 each frame, causing the bone to dwell longer on the
        -- left side of its swing.
        if newX > 64 then
            self.leftTimer = self.leftTimer - dt * 0.72
        end
        self.leftBone.x = newX
        -- Y is fixed at LEFT_Y (set at spawn); no per-frame write needed.
    end

    -- MenuBoneBottom spawner: emit a rising bone wave every BOTTOM_SPAWN_PERIOD,
    -- alternating which button pair it targets (BottomBoneAlternate 0/1).
    if self.spawnBottom then
        self.bottomTimer = self.bottomTimer + dt
        if self.bottomTimer >= BOTTOM_SPAWN_PERIOD then
            self.bottomTimer = self.bottomTimer - BOTTOM_SPAWN_PERIOD
            self:spawnBottomWave()
            self.bottomAlternate = (self.bottomAlternate == 0) and 1 or 0
        end
    end

    -- Drive the bottom bones through their rise / sweep / drop state machine.
    for i = #self.bones, 1, -1 do
        local bone = self.bones[i]
        if bone.menuRole == "bottom" then
            self:updateBottomBone(bone, dt)
            if bone.dead then table.remove(self.bones, i) end
        end
    end
end

-- Spawn one wave of bottom bones at two of the four button positions. BTS spawns
-- a pair (Button = BottomBoneAlternate and Button = 2 + BottomBoneAlternate),
-- so the four columns are covered over two consecutive waves.
function MenuBones:spawnBottomWave()
    local cols = { self.bottomAlternate, 2 + self.bottomAlternate }
    for _, col in ipairs(cols) do
        local btnLeft = BUTTON_X[col + 1]
        if btnLeft then
            local bboxRight = btnLeft + BUTTON_W
            local bboxLeft  = btnLeft
            local bone = Bone.new(bboxRight, LAYOUT_H, BOTTOM_LENGTH, "vertical", 0)
            bone:setDamage(1)
            bone.isMenuBone = true
            bone.menuRole = "bottom"
            bone.menuState = 0          -- 0=rise, 1=sweep-left, 2=drop
            bone.sweepStopX = bboxLeft - 14
            -- Menu bones are unclipped overlays on the bottom UI row.
            bone.clipToZone = false
            table.insert(self.bones, bone)
        end
    end
end

-- Bottom-bone state machine (Battle.xml 6383-6463).
function MenuBones:updateBottomBone(bone, dt)
    if bone.menuState == 0 then
        -- Rise from the layout bottom up to BOTTOM_RISE_TARGET_Y.
        bone.y = bone.y - BOTTOM_RISE_SPEED * dt
        if bone.y <= BOTTOM_RISE_TARGET_Y then
            bone.y = BOTTOM_RISE_TARGET_Y
            bone.menuState = 1
        end
    elseif bone.menuState == 1 then
        -- Sweep left across the button row until past the column's left edge.
        bone.x = bone.x - BOTTOM_SWEEP_SPEED * dt
        if bone.x <= bone.sweepStopX then
            bone.x = bone.sweepStopX
            bone.menuState = 2
        end
    else
        -- Drop back down; destroyed once it leaves the layout.
        bone.y = bone.y + BOTTOM_DROP_SPEED * dt
        if bone.y >= LAYOUT_H then
            bone.dead = true
        end
    end
end

-- ---------------------------------------------------------------------------
-- Collision + draw
-- ---------------------------------------------------------------------------

-- AABB hit test of all active menu bones against the soul hitbox. Applies damage
-- through the supplied karma model (same path as in-attack bones). Throttled by
-- the caller's contact-damage gate. Returns true if a hit was applied.
function MenuBones:checkCollision(heart, karma, clock, lastDamageTime)
    if clock - lastDamageTime < DAMAGE_COOLDOWN then return false end
    local hx1, hy1, hx2, hy2 = heart:getHitbox()
    for _, bone in ipairs(self.bones) do
        local ex1, ey1, ex2, ey2 = bone:getHitbox()
        if hx1 < ex2 and hx2 > ex1 and hy1 < ey2 and hy2 > ey1 then
            karma:hit(bone.damage or 1, 0)
            Audio:playSfx("playerDamaged")
            return true
        end
    end
    return false
end

function MenuBones:draw()
    for _, bone in ipairs(self.bones) do
        bone:draw()
    end
    love.graphics.setColor(1, 1, 1, 1)
end

return MenuBones
