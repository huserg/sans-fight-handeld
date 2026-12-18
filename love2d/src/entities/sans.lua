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

-- Resting composite (Battle.xml SansAnimation): SansLegs, SansTorso pinned to the
-- legs "Torso" point, SansHead pinned to the torso "Head" point. Rects from data.js.
local LEGS = { rect = { 1, 1, 44, 23 }, hotspotX = 0.477273 }
local TORSOS = {
    Default = { rect = { 1, 27, 54, 25 }, head = { 0.5, 0.24 } },
    Shrug   = { rect = { 1, 1, 72, 24 }, head = { 0.5, 0.208333 } },
}

-- SansAnimation bobs: period, then torso and head offsets (layout px) for a phase t.
local BOBS = {
    Idle = { 1.2, function(t)
        return math.sin(math.rad(360 * t / 1.2)), math.sin(math.rad(720 * t / 1.2)),
               0, -math.sin(math.rad(720 * t / 1.2)) * 0.4
    end },
    HeadBob = { 1.1, function(t)
        return 0, 0, math.sin(math.rad(360 * t / 1.1)), math.sin(math.rad(720 * t / 1.1))
    end },
    Tired = { 3.8, function(t)
        local y = math.sin(math.rad(360 * t / 3.8))
        return 0, y, 0, y
    end },
}

-- Battle.xml: SansLegs.Y = CombatZone.TargetTop - 16.
local FEET_ABOVE_ZONE = 16

-- The original C2 SansBody is displayed at 2x the native sprite size
local SCALE = 2

-- Head animations from the original SansHead: 32x30 frames on a 34x32 grid
-- (1px padding), hotspot bottom centre. BlueEye flickers between two frames.
local HEAD_W, HEAD_H = 32, 30
local SWEAT_W, SWEAT_H = 32, 9
local HEADS = {
    Default = { { 0, 0 } }, LookLeft = { { 1, 0 } }, Wink = { { 2, 0 } },
    ClosedEyes = { { 0, 1 } }, NoEyes = { { 1, 1 } },
    BlueEye = { { 2, 1 }, { 0, 2 } },
    Tired1 = { { 1, 2 } }, Tired2 = { { 2, 2 } },
}

local function headCell(col, row)
    return 1 + col * 34, 1 + row * 32
end

-- self.y is the historical body center of a 64x70 frame at scale 2; the feet
-- (frame bottom, the C2 hotspot) sit 56px below it (Sans.new(320,168) puts
-- them at y=224, the original SansLegs anchor).
local BODY_BOTTOM_DY = 56


-- Dodge slide (BTS SansLegs DodgeState): 320 -> 220 over 0.4s (sine ease),
-- hold 1.1s, back over 0.4s (cosine ease). Degrees.
local DODGE_SLIDE_TIME = 0.4
local DODGE_HOLD_TIME = 1.1

-- Horizontal bounds for moveTo / scroll wrap (native combat-area coordinates).
local SCROLL_START_SPEED = -900
local SCROLL_ACCEL = 45
local SCROLL_WRAP_LEFT, SCROLL_WRAP_TO = -100, 740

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
    sprites.legs = love.graphics.newImage("assets/sprites/sanslegs-sheet0.png")
    sprites.torso = love.graphics.newImage("assets/sprites/sanstorso-sheet0.png")
    for _, img in ipairs({ sprites.head, sprites.sweat, sprites.legs, sprites.torso }) do
        img:setFilter("nearest", "nearest")
    end
    local function quad(img, r)
        local iw, ih = img:getDimensions()
        return love.graphics.newQuad(r[1], r[2], r[3], r[4], iw, ih)
    end
    sprites.legsQuad = quad(sprites.legs, LEGS.rect)
    -- c2-export data.js: Sweat1..3 stacked at y 1, 12, 23.
    sprites.sweatQuads = {}
    for level = 1, 3 do
        sprites.sweatQuads[level] = quad(sprites.sweat, { 1, 1 + (level - 1) * 11, SWEAT_W, SWEAT_H })
    end
    sprites.torsoQuads = {}
    for name, torso in pairs(TORSOS) do
        sprites.torsoQuads[name] = quad(sprites.torso, torso.rect)
    end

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
    for name, cells in pairs(HEADS) do
        sprites.headQuads[name] = {}
        for i, cell in ipairs(cells) do
            local x, y = headCell(cell[1], cell[2])
            sprites.headQuads[name][i] = love.graphics.newQuad(x, y, HEAD_W, HEAD_H, headW, headH)
        end
    end

    sprites.loaded = true
end

function Sans.new(x, y)
    loadSprites()

    local self = setmetatable({}, Sans)

    -- Position
    self.x = x or 320
    self.y = y or 120

    -- Pose: the legs/torso composite, or a SansBody gesture animation
    self.composite = true
    self.torso = "Default"
    self.bob = ""
    self.bobT = 0
    self.bodyAnim = "HandDown"
    self.frameIndex = 1
    self.frameTimer = 0
    self.playing = false
    self.head = "Default"
    self.headFrame = 1

    -- Dodge state (0=idle, 1=slide out, 2=hold, 3=slide back)
    self.dodgeState = 0
    self.dodgeTimer = 0
    self.dodgeBaseX = self.x

    -- State
    self.visible = true
    self.alpha = 1
    self.sweatLevel = 0

    -- Horizontal run (SansRepeat)
    self.xSpeed = 0

    return self
end

function Sans:setVisible(visible)
    self.visible = visible
end

-- CSV-facing animation commands -------------------------------------------

function Sans:setHead(name)
    self.head = HEADS[name] and name or "Default"
    self.headFrame = 1
end

-- Source rectangle of the current head frame in the head sheet.
-- The SansLegs anchor (feet) that the speech bubble is placed from.
function Sans:feetY()
    return self.y + BODY_BOTTOM_DY
end

function Sans:headRect()
    local cell = HEADS[self.head][self.headFrame]
    local x, y = headCell(cell[1], cell[2])
    return x, y, HEAD_W, HEAD_H
end

-- Play a body pose animation once at 15 fps, holding its last frame
function Sans:setBody(name)
    local anim = ANIMS[name]
    if not anim then return end
    self.composite = false
    self.bodyAnim = name
    self.frameIndex = 1
    self.frameTimer = 0
    self.playing = (#anim.frames > 1)
end

function Sans:setTorso(name)
    self.composite = true
    self.torso = TORSOS[name] and name or "Default"
end

function Sans:isComposite()
    return self.composite
end

-- Sweat level 0-3: SansSweat plays "Sweat" .. level, hidden at 0.
function Sans:setSweatLevel(level)
    self.sweatLevel = tonumber(level) or 0
end

-- SansSweat (hotspot top-center) sits on SansHead's "Sweat" point, the skull's top-center.
function Sans:sweatPlacement()
    if self.sweatLevel < 1 then return nil end
    local hax, hay = self:headAnchor()
    return self.sweatLevel, hax - SWEAT_W / 2 * SCALE, hay - HEAD_H * SCALE
end

function Sans:moveTo(x)
    self.x = clampX(tonumber(x) or self.x)
end

-- SansAnimation: back to the composite with the "Idle", "HeadBob", "Tired" or "" (still) bob.
function Sans:setAnimation(name)
    self.composite = true
    self.bob = BOBS[name] and name or ""
end

-- Battle.xml: the feet stand on the combat zone's target top.
function Sans:standOn(zoneTop)
    self.y = zoneTop - FEET_ABOVE_ZONE - BODY_BOTTOM_DY
end

-- Reset transient pose/scroll state so nothing leaks between attacks (e.g. a
-- SansRepeat without a matching SansEndRepeat leaving Sans drifting forever).
function Sans:resetForAttack()
    self.xSpeed = 0
    self.dodgeState = 0
    self.x = clampX(self.x)
end

-- Battle.xml SansRepeat / SansEndRepeat: Sans runs left, gaining 45 px/s each second.
function Sans:startScroll()
    self.xSpeed = SCROLL_START_SPEED
end

function Sans:stopScroll()
    self.xSpeed = 0
end

function Sans:isScrolling()
    return self.xSpeed ~= 0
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
    if self.bob == "" then
        self.bobT = 0
    else
        self.bobT = (self.bobT + dt) % BOBS[self.bob][1]
    end

    -- Battle.xml: SansHead BlueEye picks floor(random(2)) as its frame every tick.
    if self.head == "BlueEye" then
        self.headFrame = math.random(0, 1) + 1
    end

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

    if self.xSpeed ~= 0 then
        self.x = self.x + self.xSpeed * dt
        self.xSpeed = self.xSpeed - SCROLL_ACCEL * dt
        if self.x < SCROLL_WRAP_LEFT then
            self.x = SCROLL_WRAP_TO
            self.torso = (math.random(1, 4) == 4) and "Shrug" or "Default"
        end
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

function Sans:bobOffsets()
    if self.bob == "" then return 0, 0, 0, 0 end
    return BOBS[self.bob][2](self.bobT)
end

-- Bottom-centre of the torso: the legs "Torso" point plus the bob.
function Sans:torsoAnchor()
    local tox, toy = self:bobOffsets()
    return self.x + tox, self:feetY() - LEGS.rect[4] * SCALE + toy
end

-- Head anchor (bottom-center of the skull): the torso "Head" point plus the bob
-- in the composite, the body frame's "Head" point during a gesture.
function Sans:headAnchor()
    if self.composite then
        local torso = TORSOS[self.torso]
        local w, h = torso.rect[3] * SCALE, torso.rect[4] * SCALE
        local tx, ty = self:torsoAnchor()
        local _, _, hox, hoy = self:bobOffsets()
        return tx - w / 2 + torso.head[1] * w + hox, ty - h + torso.head[2] * h + hoy
    end
    local anim, _, w, h, left, top = self:frameGeometry()
    local point = anim.headPoints[self.frameIndex]
    return left + point[1] * w * SCALE, top + point[2] * h * SCALE
end

function Sans:draw()
    if not self.visible then return end

    love.graphics.setColor(1, 1, 1, self.alpha)

    if self.composite then
        local feet = self:feetY()
        love.graphics.draw(sprites.legs, sprites.legsQuad,
            self.x - LEGS.hotspotX * LEGS.rect[3] * SCALE, feet - LEGS.rect[4] * SCALE, 0, SCALE, SCALE)
        local torso = TORSOS[self.torso]
        local tx, ty = self:torsoAnchor()
        love.graphics.draw(sprites.torso, sprites.torsoQuads[self.torso],
            tx - torso.rect[3] * SCALE / 2, ty - torso.rect[4] * SCALE, 0, SCALE, SCALE)
    else
        local _, img, _, _, left, top = self:frameGeometry()
        love.graphics.draw(img, left, top, 0, SCALE, SCALE)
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

    love.graphics.draw(
        sprites.head,
        sprites.headQuads[self.head][self.headFrame],
        x, y,
        0,
        scale, scale,
        HEAD_W / 2, HEAD_H
    )

    -- BattleScreen layer order: SansSweat above SansHead.
    local level, sx, sy = self:sweatPlacement()
    if level then
        love.graphics.draw(sprites.sweat, sprites.sweatQuads[level], sx, sy, 0, SCALE, SCALE)
    end
end

return Sans
