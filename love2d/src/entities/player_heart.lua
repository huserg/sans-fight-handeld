-- Player Heart Entity
-- The player's soul that moves and takes damage

local Constants = require("src.core.constants")
local AssetsConfig = require("src.core.assets_config")
local Input = require("src.systems.input")

local PlayerHeart = {}
PlayerHeart.__index = PlayerHeart

-- Movement constants (match the C2 Battle sheet "PlayerMovement", lines 3037-4481)
-- Heart speed matches the original (HeartSpeed = 150)
local MOVE_SPEED = 150
-- Additive upward impulse applied on jump (HEART_JUMP_STRENGTH = 180)
local JUMP_STRENGTH = 180
-- Releasing jump while rising clamps the away-from-gravity speed to this
-- magnitude, giving variable jump height (HEART_JUMPHOLD_CUTOFF = 30).
local JUMP_HOLD_CUTOFF = 30
-- Max speed along the gravity axis (MaxFallSpeed = 750)
local MAX_FALL_SPEED = 750

-- Gravity magnitude curve from the original, keyed on downSpeed (the signed
-- velocity component along the gravity axis, positive = falling).
local function gravityFor(downSpeed)
    if downSpeed < 240 and downSpeed > 15 then
        return 540
    elseif downSpeed <= 15 and downSpeed > -30 then
        return 180
    elseif downSpeed <= -30 and downSpeed > -120 then
        return 450
    else -- downSpeed <= -120 (and the downSpeed >= 240 fall-through)
        return 180
    end
end

function PlayerHeart.new(combatZone)
    local self = setmetatable({}, PlayerHeart)

    -- Load sprite
    local cfg = AssetsConfig.sprites.playerHeart
    self.image = love.graphics.newImage(cfg.path)
    self.image:setFilter("nearest", "nearest")
    self.originX = cfg.originX
    self.originY = cfg.originY
    self.width = cfg.width
    self.height = cfg.height

    -- Reference to combat zone for bounds
    self.combatZone = combatZone

    -- Position (center of heart)
    local cx, cy = combatZone:getCenter()
    self.x = cx
    self.y = cy

    -- Velocity
    self.vx = 0
    self.vy = 0

    -- Real per-frame motion flag (any source: input, gravity, slam, platform).
    -- Drives blue/orange bone gating; recomputed at the end of update().
    self.moved = false

    -- Heart mode (red = free movement, blue = gravity)
    self.mode = Constants.HEARTMODE_RED

    -- Blue mode state
    self.grounded = false
    self.gravityDirection = "down"

    -- Platforms the heart can land on (set by the battle each frame)
    self.platforms = {}
    self.ridingPlatform = nil

    -- Max fall speed (adjustable per attack via HeartMaxFallSpeed)
    self.maxFallSpeed = MAX_FALL_SPEED

    -- Slam attack state. A slam is just an initial velocity along the gravity
    -- axis plus an impact flag: normal blue-mode physics keeps running, so the
    -- soul still falls, jumps and steers perpendicular while it travels (matches
    -- the C2 original, where SansSlam only sets the gravity-axis speed). The
    -- flag is consumed on wall impact to apply the hit.
    self.slammed = false
    self.slamDamage = false
    self.pendingSlamDamage = false

    -- Invincibility frames
    self.invincible = false
    self.invincibleTimer = 0
    self.invincibleDuration = 1.0
    self.flashTimer = 0

    -- Karma (KR) display mirror; the battle owns the karma model and keeps
    -- this field in sync each frame for the HP bar.
    self.karma = 0

    return self
end

function PlayerHeart:setMode(mode)
    self.mode = mode
    if mode == Constants.HEARTMODE_RED then
        self.vy = 0
        self.grounded = false
    end
end

function PlayerHeart:setGravityDirection(direction)
    self.gravityDirection = direction
end

function PlayerHeart:setMaxFallSpeed(speed)
    self.maxFallSpeed = speed or self.maxFallSpeed
end

function PlayerHeart:setSlamDamage(enabled)
    self.slamDamage = enabled
end

-- Reset per-attack physics state so values do not leak between attacks
function PlayerHeart:resetForAttack()
    self.maxFallSpeed = MAX_FALL_SPEED -- 750, matching the original default
    self.vx, self.vy = 0, 0
    self.grounded = false
    self.gravityDirection = "down"
    self.ridingPlatform = nil
    self.slammed = false
    self.slamDamage = false
    self.pendingSlamDamage = false
end

-- Cardinal gravity unit vectors (right/down/left/up). The original keys these
-- off PlayerHeart.Angle (0/90/180/270); here the matching unit vectors.
local GRAVITY_UNIT = {
    down  = { 0,  1 },
    up    = { 0, -1 },
    left  = { -1, 0 },
    right = { 1,  0 },
}

-- Jump is triggered by the d-pad direction OPPOSITE gravity (BTS HeartJump,
-- Battle.xml lines 3823-4017). Confirm/Z is menu-only in the original.
local JUMP_KEY = { down = "up", up = "down", left = "right", right = "left" }

-- Slam direction to the gravity direction it establishes (0=right, 1=down,
-- 2=left, 3=up). C2 Angle = floor(Param0)*90.
local SLAM_DIRECTION = { [0] = "right", [1] = "down", [2] = "left", [3] = "up" }

-- Slam the soul toward a wall (direction 0=right, 1=down, 2=left, 3=up).
-- Faithful to the C2 original (Battle.xml "SansSlam"): this sets gravity along
-- that direction and launches the soul at MaxFallSpeed, then returns control to
-- the normal blue-mode update. It deliberately does NOT take over the loop, so
-- gravity, jumping and perpendicular steering keep working while the soul flies,
-- so the player can still dodge mid-slam. A negative/zero MaxFallSpeed simply
-- launches away from / not at all toward the wall (the "soul lifted" effect).
-- The `slammed` flag is consumed on wall impact (see checkGroundCollision).
function PlayerHeart:slam(direction)
    local dir = direction or 1
    self.gravityDirection = SLAM_DIRECTION[dir] or "down"
    local unit = GRAVITY_UNIT[self.gravityDirection]
    self.vx = unit[1] * self.maxFallSpeed
    self.vy = unit[2] * self.maxFallSpeed
    self.slammed = true
    self.grounded = false
end

function PlayerHeart:teleport(x, y)
    self.x = x
    self.y = y
    self.vx = 0
    self.vy = 0
end

function PlayerHeart:damage(amount)
    if self.invincible then
        return false
    end

    self.invincible = true
    self.invincibleTimer = self.invincibleDuration

    return true
end

-- Squared distance below which the soul is considered stationary this frame.
local MOVED_EPS_SQ = 0.01

function PlayerHeart:update(dt)
    -- Capture the pre-update position to measure real motion from every source.
    local prevX, prevY = self.x, self.y

    -- Handle invincibility
    if self.invincible then
        self.invincibleTimer = self.invincibleTimer - dt
        self.flashTimer = self.flashTimer + dt
        if self.invincibleTimer <= 0 then
            self.invincible = false
            self.invincibleTimer = 0
        end
    end

    -- Get input
    local moveX, moveY = Input:getMovement()

    if self.mode == Constants.HEARTMODE_RED then
        self:updateRedMode(dt, moveX, moveY)
    else
        self:updateBlueMode(dt, moveX, moveY)
    end

    -- Clamp to combat zone
    self.x, self.y = self.combatZone:clampPosition(self.x, self.y, self.originX)

    -- Real motion this frame, measured against the captured start position so it
    -- captures input, gravity, slam and platform carry (vx/vy alone is unreliable
    -- because red mode moves x/y directly without touching velocity).
    local dx, dy = self.x - prevX, self.y - prevY
    self.moved = (dx * dx + dy * dy) > MOVED_EPS_SQ
end

function PlayerHeart:updateRedMode(dt, moveX, moveY)
    -- Free 4-directional movement
    self.x = self.x + moveX * MOVE_SPEED * dt
    self.y = self.y + moveY * MOVE_SPEED * dt
end

-- Sprite rotation per gravity direction. The art's natural orientation points
-- right (east), so the rotation equals the C2 Angle the gravity maps to and the
-- soul's point visibly faces along gravity (down keeps the prior baseline).
local GRAVITY_ANGLE = {
    right = 0,
    down  = math.pi / 2,
    left  = math.pi,
    up    = 3 * math.pi / 2,
}

function PlayerHeart:updateBlueMode(dt, moveX, moveY)
    local unit = GRAVITY_UNIT[self.gravityDirection] or GRAVITY_UNIT.down
    local gx, gy = unit[1], unit[2]

    -- Signed velocity component along the gravity axis (positive = falling)
    local downSpeed = self.vx * gx + self.vy * gy

    -- Jump key is the d-pad direction opposite gravity (BTS HeartJump).
    local jumpKey = JUMP_KEY[self.gravityDirection] or "up"

    -- Jump: ADDITIVE impulse opposite gravity, only when grounded
    if self.grounded and Input:justPressed(jumpKey) then
        self.vx = self.vx - gx * JUMP_STRENGTH
        self.vy = self.vy - gy * JUMP_STRENGTH
        self.grounded = false
        downSpeed = self.vx * gx + self.vy * gy
    end

    -- Variable jump cut: releasing jump while still rising clamps the
    -- away-from-gravity speed magnitude to JUMP_HOLD_CUTOFF (not a multiply).
    if Input:justReleased(jumpKey) then
        if downSpeed < -JUMP_HOLD_CUTOFF then
            -- Currently rising faster than the cutoff: clamp to exactly 30.
            self.vx = self.vx - gx * (downSpeed + JUMP_HOLD_CUTOFF)
            self.vy = self.vy - gy * (downSpeed + JUMP_HOLD_CUTOFF)
            downSpeed = -JUMP_HOLD_CUTOFF
        end
    end

    -- Apply the gravity curve while airborne
    if not self.grounded then
        local g = gravityFor(downSpeed)
        self.vx = self.vx + gx * g * dt
        self.vy = self.vy + gy * g * dt
        downSpeed = downSpeed + g * dt
    end

    -- Clamp the along-gravity speed to MaxFallSpeed
    if downSpeed > self.maxFallSpeed then
        local excess = downSpeed - self.maxFallSpeed
        self.vx = self.vx - gx * excess
        self.vy = self.vy - gy * excess
    end

    -- Perpendicular axis: zeroed each tick and driven directly by player input.
    -- For down/up gravity the player controls X; for left/right they control Y.
    if gx == 0 then
        self.vx = moveX * MOVE_SPEED
    else
        self.vy = moveY * MOVE_SPEED
    end

    -- Apply velocity
    self.x = self.x + self.vx * dt
    self.y = self.y + self.vy * dt

    -- Check ground collision
    self:checkGroundCollision()
    self:checkPlatforms(dt)
end

-- Land on and ride moving platforms (downward gravity only)
function PlayerHeart:checkPlatforms(dt)
    if self.gravityDirection ~= "down" then
        self.ridingPlatform = nil
        return
    end

    -- Jumping up: release any platform and let the jump play out
    if self.vy < 0 then
        self.ridingPlatform = nil
        return
    end

    -- Keep riding the current platform, carrying its horizontal motion
    local riding = self.ridingPlatform
    if riding and not riding.dead
        and self.x >= riding.x and self.x <= riding.x + riding.width then
        self.x = self.x + riding.vx * dt
        self.y = riding.y - self.originY
        self.vy = 0
        self.grounded = true
        return
    end
    self.ridingPlatform = nil

    -- Land when the heart's bottom crosses a platform top this frame
    local bottom = self.y + self.originY
    local prevBottom = bottom - self.vy * dt
    for _, p in ipairs(self.platforms) do
        if not p.dead and self.x >= p.x and self.x <= p.x + p.width
            and bottom >= p.y and prevBottom <= p.y + 6 then
            self.y = p.y - self.originY
            self.vy = 0
            self.grounded = true
            self.ridingPlatform = p
            return
        end
    end
end

function PlayerHeart:checkGroundCollision()
    local ix1, iy1, ix2, iy2 = self.combatZone:getInnerBounds()
    local margin = self.originY

    self.grounded = false

    if self.gravityDirection == "down" then
        if self.y + margin >= iy2 then
            self.y = iy2 - margin
            self.vy = 0
            self.grounded = true
        end
    elseif self.gravityDirection == "up" then
        if self.y - margin <= iy1 then
            self.y = iy1 + margin
            self.vy = 0
            self.grounded = true
        end
    elseif self.gravityDirection == "left" then
        if self.x - margin <= ix1 then
            self.x = ix1 + margin
            self.vx = 0
            self.grounded = true
        end
    elseif self.gravityDirection == "right" then
        if self.x + margin >= ix2 then
            self.x = ix2 - margin
            self.vx = 0
            self.grounded = true
        end
    end

    -- A slam resolves the moment the soul reaches the wall it was launched at:
    -- it pins there and (when SansSlamDamage is on) the battle applies the hit.
    if self.grounded and self.slammed then
        self.slammed = false
        if self.slamDamage then self.pendingSlamDamage = true end
    end
end

function PlayerHeart:getHitbox()
    -- Return hitbox for collision detection (smaller than visual)
    local hitboxSize = 4
    return self.x - hitboxSize, self.y - hitboxSize,
           self.x + hitboxSize, self.y + hitboxSize
end

function PlayerHeart:draw()
    -- Skip drawing during invincibility flash
    if self.invincible then
        if math.floor(self.flashTimer * 10) % 2 == 0 then
            return
        end
    end

    -- Set color and rotation based on mode. Red mode has no gravity and keeps
    -- its original point-down look; blue mode rotates the soul along gravity.
    local rotation
    if self.mode == Constants.HEARTMODE_RED then
        love.graphics.setColor(1, 0, 0)
        rotation = math.pi / 2
    else
        love.graphics.setColor(0, 0, 1)
        rotation = GRAVITY_ANGLE[self.gravityDirection] or math.pi / 2
    end

    love.graphics.draw(
        self.image,
        self.x, self.y,
        rotation,
        1, 1,
        self.originX, self.originY
    )
end

return PlayerHeart
