-- BoneStab Entity
-- A wall of bones that slides out of one side of the combat zone after a
-- warning, stays for a while, then retracts. Direction: 0=E, 1=S, 2=W, 3=N.
-- Faithful to BTS Battle.xml: the stab body is a NinePatch tiled to
-- (zone width x Distance+8), tweened from behind the border to Distance px
-- inside the zone at Distance*10 px/s, then reversed. The hitbox follows the
-- moving body the whole time (Damage 1, Karma 6).

local AssetsConfig = require("src.core.assets_config")
local Audio = require("src.systems.audio")

local BoneStab = {}
BoneStab.__index = BoneStab

local sprites = { loaded = false }

local function loadSprites()
    if sprites.loaded then return end
    sprites.warn = love.graphics.newImage(AssetsConfig.sprites.boneStabWarn.path)
    sprites.h = love.graphics.newImage(AssetsConfig.sprites.boneStabH.path)
    sprites.v = love.graphics.newImage(AssetsConfig.sprites.boneStabV.path)
    for _, img in pairs({ sprites.warn, sprites.h, sprites.v }) do
        img:setFilter("nearest", "nearest")
        img:setWrap("repeat", "repeat")
    end
    sprites.loaded = true
end

-- Tile an image over a w x h rect (C2 NinePatch fill). Quads are cached per
-- entity to avoid per-frame allocations on the handheld.
local function drawTiled(self, img, x, y, w, h)
    if w <= 0 or h <= 0 then return end
    local iw, ih = img:getDimensions()
    if not self.quad or self.quadW ~= w or self.quadH ~= h or self.quadImg ~= img then
        self.quad = love.graphics.newQuad(0, 0, w, h, iw, ih)
        self.quadW, self.quadH, self.quadImg = w, h, img
    end
    love.graphics.draw(img, self.quad, x, y)
end

function BoneStab.new(combatZone, direction, distance, warnTime, stayTime)
    loadSprites()

    local self = setmetatable({}, BoneStab)
    self.combatZone = combatZone
    self.direction = direction or 0
    self.distance = distance or 24
    self.warnTime = warnTime or 0.4
    self.stayTime = stayTime or 0
    self.speed = self.distance * 10
    -- How far the wall has emerged past the border (0..distance)
    self.offset = 0
    self.phase = "warn"
    self.dead = false
    self.damage = 1
    self.karma = 6
    self.clipToZone = true

    -- Warning phase begins on spawn (BTS Battle.xml:4997-5002)
    Audio:playSfx("warning")

    return self
end

-- Current body rect. Starts flush behind the 5px border and slides `offset`
-- px into the zone (BTS: start Y = BBoxBottom - 5, dest = start - Distance).
function BoneStab:getBodyRect()
    local x1, y1, x2, y2 = self.combatZone:getBounds()
    local d = self.distance + 8
    if self.direction == 0 then       -- East wall, slides left
        return x2 - 5 - self.offset, y1, x2 - 5 - self.offset + d, y2
    elseif self.direction == 1 then   -- South wall, slides up
        return x1, y2 - 5 - self.offset, x2, y2 - 5 - self.offset + d
    elseif self.direction == 2 then   -- West wall, slides right
        return x1 + 5 - d + self.offset, y1, x1 + 5 + self.offset, y2
    else                               -- North wall, slides down
        return x1, y1 + 5 - d + self.offset, x2, y1 + 5 + self.offset
    end
end

-- Warning strip, inset 8px from the zone edge (BTS BoneStabWarn sizing)
function BoneStab:getWarnRect()
    local x1, y1, x2, y2 = self.combatZone:getBounds()
    local w, h = x2 - x1, y2 - y1
    if self.direction == 0 then
        return x2 - (self.distance - 3) - 8, y1 + 8, self.distance - 3, h - 16
    elseif self.direction == 1 then
        return x1 + 8, y2 - (self.distance - 3) - 8, w - 16, self.distance - 3
    elseif self.direction == 2 then
        return x1 + 8, y1 + 8, self.distance - 3, h - 16
    else
        return x1 + 8, y1 + 8, w - 16, self.distance - 3
    end
end

function BoneStab:update(dt)
    if self.phase == "warn" then
        self.warnTime = self.warnTime - dt
        if self.warnTime <= 0 then
            Audio:playSfx("boneStab")
            self.phase = "rise"
        end
    elseif self.phase == "rise" then
        self.offset = self.offset + self.speed * dt
        if self.offset >= self.distance then
            self.offset = self.distance
            self.phase = "stay"
        end
    elseif self.phase == "stay" then
        self.stayTime = self.stayTime - dt
        if self.stayTime <= 0 then
            self.phase = "retract"
        end
    elseif self.phase == "retract" then
        self.offset = self.offset - self.speed * dt
        if self.offset <= 0 then
            self.dead = true
        end
    end
end

-- The moving body is dangerous for its whole lifetime (overlap collision)
function BoneStab:getHitbox()
    if self.phase == "warn" or self.offset <= 0 then
        return -1000, -1000, -1000, -1000
    end
    return self:getBodyRect()
end

function BoneStab:draw()
    love.graphics.setColor(1, 1, 1)
    if self.phase == "warn" then
        local x, y, w, h = self:getWarnRect()
        drawTiled(self, sprites.warn, x, y, w, h)
    else
        local bx1, by1, bx2, by2 = self:getBodyRect()
        local vertical = (self.direction == 1 or self.direction == 3)
        local tile = vertical and sprites.v or sprites.h
        drawTiled(self, tile, bx1, by1, bx2 - bx1, by2 - by1)
    end
end

return BoneStab
