-- Sans Character Entity
-- The skeleton boss character. Body poses use the original SansBody animation
-- frames (played once at 15 fps, holding the last frame, caproj loop=0); the
-- skull is pinned to the current frame's "Head" image point, so the head bobs
-- exactly like the original while a pose plays. The FIGHT dodge replicates the
-- BTS SansLegs DodgeState machine (Battle.xml:7290-7445).

local Sans = {}
Sans.__index = Sans

-- Body animations, mirroring the caproj SansBody data: per-frame image files,
-- bottom hotspot x-fraction, and the per-frame "Head" image point.
local ANIMS = {
    HandDown = {
        hotspotX = 0.46875,
        headPoints = {
            { 0.46875, 0.4 }, { 0.46875, 0.385714 },
            { 0.46875, 0.428571 }, { 0.46875, 0.442857 },
        },
    },
    HandUp = {
        hotspotX = 0.46875,
        headPoints = {
            { 0.46875, 0.428571 }, { 0.46875, 0.442857 },
            { 0.46875, 0.4 }, { 0.46875, 0.385714 }, { 0.46875, 0.4 },
        },
    },
    HandRight = {
        hotspotX = 0.34375,
        headPoints = {
            { 0.34375, 0.125 }, { 0.322917, 0.125 }, { 0.3125, 0.125 },
            { 0.375, 0.125 }, { 0.354167, 0.125 },
        },
    },
    HandLeft = {
        hotspotX = 0.34375,
        headPoints = {
            { 0.354167, 0.125 }, { 0.375, 0.125 }, { 0.3125, 0.125 },
            { 0.322917, 0.125 }, { 0.34375, 0.125 },
        },
    },
}

local ANIM_FPS = 15
local DEFAULT_ANIM = "HandDown"

-- Head expressions: 34x32 each, 3 cols x 3 rows
local HEAD_FRAME_W = 34
local HEAD_FRAME_H = 32

-- The original C2 SansBody is displayed at 2x the native sprite size
local SCALE = 2

-- Expression names mapped to grid positions (col, row)
local EXPRESSIONS = {
    neutral = {0, 0},
    wink = {1, 0},
    closed = {2, 0},
    smile = {0, 1},
    serious = {1, 1},
    angry = {2, 1},
    tired = {0, 2},
    sweat = {1, 2},
    dark = {2, 2}
}

-- Map CSV animation names to the port's available sprites
local HEAD_MAP = {
    Default = "neutral", LookLeft = "neutral", Wink = "wink",
    ClosedEyes = "closed", NoEyes = "dark", BlueEye = "wink",
    Tired1 = "tired", Tired2 = "tired",
}

-- self.y is the historical body center of a 64x70 frame at scale 2; the feet
-- (frame bottom, the C2 hotspot) sit 56px below it (Sans.new(320,168) puts
-- them at y=224, the original SansLegs anchor).
local BODY_BOTTOM_DY = 56

-- Idle head sway (BTS composite idle: SansHead.OffsetY = -sin(720*T/1.2)*0.4,
-- degrees), applied once the current pose animation has finished.
local SWAY_PERIOD = 1.2

-- Dodge slide (BTS SansLegs DodgeState): 320 -> 220 over 0.4s (sine ease),
-- hold 1.1s, back over 0.4s (cosine ease). Degrees.
local DODGE_SLIDE_TIME = 0.4
local DODGE_HOLD_TIME = 1.1

-- Horizontal bounds for moveTo / scroll wrap (native combat-area coordinates).
local SANS_X_MIN = -60
local SANS_X_MAX = 700

local function clampX(x)
    if x < SANS_X_MIN then return SANS_X_MIN end
    if x > SANS_X_MAX then return SANS_X_MAX end
    return x
end

-- Shared sprites (loaded once)
local sprites = {
    loaded = false,
    head = nil,
    sweat = nil,
    headQuads = {},
}

local function loadSprites()
    if sprites.loaded then return end

    sprites.head = love.graphics.newImage("assets/sprites/sanshead-sheet0.png")
    sprites.sweat = love.graphics.newImage("assets/sprites/sanssweat-sheet0.png")
    sprites.head:setFilter("nearest", "nearest")
    sprites.sweat:setFilter("nearest", "nearest")

    -- Per-animation frame images (original Animations/SansBody exports)
    for name, anim in pairs(ANIMS) do
        anim.frames = {}
        for i = 1, #anim.headPoints do
            local img = love.graphics.newImage(
                string.format("assets/sprites/sansbody/%s/%03d.png", name, i - 1))
            img:setFilter("nearest", "nearest")
            anim.frames[i] = img
        end
    end

    local headW, headH = sprites.head:getDimensions()
    for name, pos in pairs(EXPRESSIONS) do
        sprites.headQuads[name] = love.graphics.newQuad(
            pos[1] * HEAD_FRAME_W,
            pos[2] * HEAD_FRAME_H,
            HEAD_FRAME_W, HEAD_FRAME_H,
            headW, headH
        )
    end

    sprites.loaded = true
end

function Sans.new(x, y)
    loadSprites()

    local self = setmetatable({}, Sans)

    -- Position
    self.x = x or 320
    self.y = y or 120

    -- Body animation state
    self.bodyAnim = DEFAULT_ANIM
    self.frameIndex = 1
    self.frameTimer = 0
    self.playing = false
    self.expression = "neutral"

    -- Idle head sway clock
    self.swayT = 0

    -- Dodge state (0=idle, 1=slide out, 2=hold, 3=slide back)
    self.dodgeState = 0
    self.dodgeTimer = 0
    self.dodgeBaseX = self.x

    -- State
    self.visible = true
    self.alpha = 1
    self.showSweat = false

    -- Horizontal scroll (SansRepeat)
    self.scrolling = false
    self.scrollSpeed = 120

    return self
end

function Sans:setExpression(expression)
    if EXPRESSIONS[expression] then
        self.expression = expression
    end
end

function Sans:setVisible(visible)
    self.visible = visible
end

function Sans:setSweat(show)
    self.showSweat = show
end

-- CSV-facing animation commands -------------------------------------------

function Sans:setHead(name)
    self.expression = HEAD_MAP[name] or "neutral"
end

-- Play a body pose animation once at 15 fps, holding its last frame
function Sans:setBody(name)
    local anim = ANIMS[name]
    if anim then
        self.bodyAnim = name
        self.frameIndex = 1
        self.frameTimer = 0
        self.playing = (#anim.frames > 1)
    else
        -- Unknown pose: fall back to the resting arms-down frame
        self.bodyAnim = DEFAULT_ANIM
        self.frameIndex = 1
        self.playing = false
    end
end

-- Sweat level 0-3 (the port only has a single sweat sprite)
function Sans:setSweatLevel(level)
    self.showSweat = (tonumber(level) or 0) > 0
end

function Sans:moveTo(x)
    self.x = clampX(tonumber(x) or self.x)
end

-- "Idle" / "" / "HeadBob" / "Tired": return to the resting pose
function Sans:setAnimation(name)
    if name == "Tired" then
        self.expression = "tired"
    end
    self.bodyAnim = DEFAULT_ANIM
    self.frameIndex = 1
    self.playing = false
end

-- Reset transient pose/scroll state so nothing leaks between attacks (e.g. a
-- SansRepeat without a matching SansEndRepeat leaving Sans drifting forever).
function Sans:resetForAttack()
    self.scrolling = false
    self.bodyAnim = DEFAULT_ANIM
    self.frameIndex = 1
    self.frameTimer = 0
    self.playing = false
    self.dodgeState = 0
    self.x = clampX(self.x)
end

function Sans:startScroll()
    self.scrolling = true
end

function Sans:stopScroll()
    self.scrolling = false
end

-- FIGHT swing dodge (BTS DodgeState 1); Sans slides aside and back on his own
function Sans:dodge()
    self.dodgeState = 1
    self.dodgeTimer = 0
    self.dodgeBaseX = self.x
end

function Sans:isDodging()
    return self.dodgeState ~= 0
end

function Sans:update(dt)
    self.swayT = (self.swayT + dt) % SWAY_PERIOD

    -- Advance the one-shot pose animation
    if self.playing then
        self.frameTimer = self.frameTimer + dt
        local frames = ANIMS[self.bodyAnim].frames
        while self.frameTimer >= 1 / ANIM_FPS and self.frameIndex < #frames do
            self.frameTimer = self.frameTimer - 1 / ANIM_FPS
            self.frameIndex = self.frameIndex + 1
        end
        if self.frameIndex >= #frames then
            self.playing = false
        end
    end

    -- Dodge slide (Battle.xml: X = 320 - sin(t*225)*100 out, cos back; degrees)
    if self.dodgeState ~= 0 then
        self.dodgeTimer = self.dodgeTimer + dt
        if self.dodgeState == 1 then
            self.x = self.dodgeBaseX - math.sin(math.rad(self.dodgeTimer * 225)) * 100
            if self.dodgeTimer >= DODGE_SLIDE_TIME then
                self.x = self.dodgeBaseX - 100
                self.dodgeState = 2
                self.dodgeTimer = 0
            end
        elseif self.dodgeState == 2 then
            if self.dodgeTimer >= DODGE_HOLD_TIME then
                self.dodgeState = 3
                self.dodgeTimer = 0
            end
        else
            self.x = self.dodgeBaseX - math.cos(math.rad(self.dodgeTimer * 225)) * 100
            if self.dodgeTimer >= DODGE_SLIDE_TIME then
                self.x = self.dodgeBaseX
                self.dodgeState = 0
                self.dodgeTimer = 0
            end
        end
    end

    -- Scroll horizontally across the screen, wrapping around
    if self.scrolling then
        self.x = self.x + self.scrollSpeed * dt
        if self.x > SANS_X_MAX then self.x = SANS_X_MIN end
    end
end

-- Geometry of the current body frame: image, native size, and the top-left
-- corner of the drawn frame (anchored by its C2 bottom hotspot).
function Sans:frameGeometry()
    local anim = ANIMS[self.bodyAnim]
    local img = anim.frames[self.frameIndex]
    local w, h = img:getDimensions()
    local left = self.x - anim.hotspotX * w * SCALE
    local top = self.y + BODY_BOTTOM_DY - h * SCALE
    return anim, img, w, h, left, top
end

-- Head anchor (bottom-center of the skull) from the current frame's "Head"
-- image point, plus the idle sway once the pose animation has settled.
function Sans:headAnchor()
    local anim, _, w, h, left, top = self:frameGeometry()
    local point = anim.headPoints[self.frameIndex]
    local sway = 0
    if not self.playing then
        sway = -math.sin(math.rad(720 * self.swayT / SWAY_PERIOD)) * 0.4 * SCALE
    end
    return left + point[1] * w * SCALE, top + point[2] * h * SCALE + sway
end

function Sans:draw()
    if not self.visible then return end

    love.graphics.setColor(1, 1, 1, self.alpha)

    local _, img, _, _, left, top = self:frameGeometry()
    love.graphics.draw(img, left, top, 0, SCALE, SCALE)

    -- Sweat drops near the top of the skull (C2 pins SansSweat to the head's
    -- "Sweat" image point at its top edge)
    if self.showSweat then
        local hax, hay = self:headAnchor()
        love.graphics.draw(
            sprites.sweat,
            hax - 20 * SCALE, hay - (HEAD_FRAME_H + 4) * SCALE,
            0,
            SCALE, SCALE
        )
    end
end

function Sans:drawHead(x, y, scale)
    -- Pin the skull's bottom-center to the current body frame's "Head" image
    -- point, like the original (SansHead hotspot is bottom-center).
    if not (x and y) then
        local hax, hay = self:headAnchor()
        x = x or hax
        y = y or hay
    end
    scale = scale or SCALE

    love.graphics.setColor(1, 1, 1, self.alpha)

    local headQuad = sprites.headQuads[self.expression]
    if headQuad then
        love.graphics.draw(
            sprites.head,
            headQuad,
            x, y,
            0,
            scale, scale,
            HEAD_FRAME_W / 2, HEAD_FRAME_H
        )
    end
end

return Sans
