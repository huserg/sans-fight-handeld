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

local MenuBone = require("src.entities.menu_bone")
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

-- MenuBoneBottom geometry (Battle.xml 6250-6463).
local BOTTOM_RISE_TARGET_Y = 440    -- rises to here, then sweeps left
local BOTTOM_RISE_SPEED    = 300    -- px/s upward (State 0)
local BOTTOM_SWEEP_SPEED   = 150    -- px/s leftward (State 1)
local BOTTOM_DROP_SPEED    = 300    -- px/s downward (State 2)
local BOTTOM_SPAWN_PERIOD  = 0.6    -- BottomBoneTimer wraps every 0.6s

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

-- Which menu bones spawn for a HitAttempts value: (spawnLeft, spawnBottom).
function MenuBones.spawnGate(h)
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
    self.leftLeaving = false
end

-- Configure which bones are active for this player turn, from HitAttempts.
-- Spawns the persistent MenuBoneLeft immediately; the bottom spawner
-- runs continuously while active. Call once per turn (resets all prior state).
function MenuBones:configure(hitAttempts)
    self:reset()
    local left, bottom = MenuBones.spawnGate(hitAttempts)

    if left then
        self.hasLeft = true
        local bone = MenuBone.new(LEFT_SPAWN_X, LEFT_Y)
        bone:setDamage(1)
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

-- MenuBonesOff: no more bottom waves, and the left bone goes once it swings back past x -8.
function MenuBones:stop()
    self.spawnBottom = false
    self.leftLeaving = true
end

-- True while any menu bone exists or will spawn.
function MenuBones:isActive()
    return self.hasLeft or self.spawnBottom or #self.bones > 0
end

-- ---------------------------------------------------------------------------
-- Update
-- ---------------------------------------------------------------------------

function MenuBones:update(dt)
    -- MenuBoneLeft: horizontal oscillation about the top-left (Battle.xml 6201).
    if self.hasLeft and self.leftBone then
        self.leftTimer = self.leftTimer + dt
        local newX = LEFT_OSC_BASE
            + math.abs(math.sin(math.rad(600 * self.leftTimer / math.pi))) * LEFT_OSC_AMP
        -- BTS asymmetry (Battle.xml 6201): while bone.X > 64, Timer is decremented
        -- by an extra dt*0.72 each frame, causing the bone to dwell longer on the
        -- left side of its swing.
        if newX > 64 then
            self.leftTimer = self.leftTimer - dt * 0.72
        end
        self.leftBone.x = newX
        if self.leftLeaving and newX <= -8 then
            for i, bone in ipairs(self.bones) do
                if bone == self.leftBone then table.remove(self.bones, i) break end
            end
            self.hasLeft = false
            self.leftBone = nil
        end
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
            local bone = MenuBone.new(bboxRight, LAYOUT_H)
            bone:setDamage(1)
            bone.menuRole = "bottom"
            bone.menuState = 0          -- 0=rise, 1=sweep-left, 2=drop
            bone.sweepStopX = bboxLeft - 14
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

-- AABB hit test of all active menu bones against the soul hitbox. Only a visible
-- soul is hit, and a menu bone never takes the last HP (Battle.xml PlayerDamage).
-- Returns true if a hit was applied.
function MenuBones:checkCollision(heart, karma, clock, lastDamageTime, heartVisible)
    if not heartVisible or clock - lastDamageTime < DAMAGE_COOLDOWN then return false end
    local hx1, hy1, hx2, hy2 = heart:getHitbox()
    for _, bone in ipairs(self.bones) do
        local ex1, ey1, ex2, ey2 = bone:getHitbox()
        if hx1 < ex2 and hx2 > ex1 and hy1 < ey2 and hy2 > ey1 then
            karma:hit(bone.damage or 1, 0)
            if karma.hp <= 0 then karma.hp = 1 end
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
