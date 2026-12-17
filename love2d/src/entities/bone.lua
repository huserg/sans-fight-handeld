-- Bone Entity
-- Basic bone attack element with horizontal/vertical variants
-- Bones are drawn as the original BoneV/BoneH 9-patches

local AssetsConfig = require("src.core.assets_config")
local Constants    = require("src.core.constants")
local NinePatch    = require("src.systems.nine_patch")

-- BTS layout dimensions: bones are culled at the layout boundary, not an
-- arbitrary screen-padding box (Battle.xml:4890-4953).
local LAYOUT_W = Constants.SCREEN_W   -- 640
local LAYOUT_H = Constants.SCREEN_H   -- 480

local Bone = {}
Bone.__index = Bone

-- Shared sprites (loaded once). BoneV and BoneH are 9-patches with 6px end
-- caps (Layouts/System.xml); the shaft is uniform, so stretching it draws the
-- same pixels as the original tiling.
local sprites = { loaded = false }

local function loadSprites()
    if sprites.loaded then return end

    local h = love.graphics.newImage(AssetsConfig.sprites.boneH.path)
    local v = love.graphics.newImage(AssetsConfig.sprites.boneV.path)
    h:setFilter("nearest", "nearest")
    v:setFilter("nearest", "nearest")
    sprites.horizontal = NinePatch.new(h, 6, 6, 0, 0)
    sprites.vertical = NinePatch.new(v, 0, 0, 6, 6)
    local _, hH = h:getDimensions()
    local vW = v:getDimensions()
    sprites.hThickness = hH
    sprites.vThickness = vW

    sprites.loaded = true
end

function Bone.new(x, y, length, orientation, color)
    loadSprites()

    local self = setmetatable({}, Bone)

    -- Position (center of bone)
    self.x = x
    self.y = y

    -- Orientation and length
    self.orientation = orientation or "vertical"
    self.length = length or 24

    -- Calculate dimensions
    if self.orientation == "vertical" then
        self.width = sprites.vThickness
        self.height = self.length
    else
        self.width = self.length
        self.height = sprites.hThickness
    end

    -- Velocity
    self.vx = 0
    self.vy = 0

    -- Vertical bones are clipped to the combat zone (original layer
    -- "CombatZoneClipped"); horizontal bones are not (layer "CombatZone").
    self.clipToZone = (self.orientation == "vertical")

    -- Color: 0=white, 1=blue, 2=orange
    self.color = color or 0
    self.isBlue = (self.color == 1)
    self.isOrange = (self.color == 2)

    -- Damage
    self.damage = 1

    -- Karma (poison damage). Original bones deal 1 damage / 6 karma.
    self.karma = 6

    -- Lifetime
    self.dead = false
    self.lifetime = nil
    self.timer = 0

    return self
end

function Bone:setVelocity(vx, vy)
    self.vx = vx
    self.vy = vy
end

function Bone:setLifetime(time)
    self.lifetime = time
end

function Bone:setDamage(damage)
    self.damage = damage
end

function Bone:setKarma(karma)
    self.karma = karma
end

function Bone:update(dt)
    -- Move
    self.x = self.x + self.vx * dt
    self.y = self.y + self.vy * dt

    -- Update lifetime
    if self.lifetime then
        self.timer = self.timer + dt
        if self.timer >= self.lifetime then
            self.dead = true
        end
    end

    -- Layout-edge culling matching BTS (Battle.xml:4890-4953): destroy the bone
    -- only once it has fully left the layout on its exit side.  A bone entering
    -- from outside the opposite edge must not be destroyed at spawn.
    local halfW = self.width / 2
    local halfH = self.height / 2
    if (self.vx > 0 and self.x - halfW > LAYOUT_W)
    or (self.vx < 0 and self.x + halfW < 0)
    or (self.vy > 0 and self.y - halfH > LAYOUT_H)
    or (self.vy < 0 and self.y + halfH < 0) then
        self.dead = true
    end
end

function Bone:getHitbox()
    local halfW = self.width / 2
    local halfH = self.height / 2
    return self.x - halfW, self.y - halfH, self.x + halfW, self.y + halfH
end

function Bone:draw()
    -- Tint per color, exact original values (Battle.xml Attack9Patch Tint:
    -- blue 7.84/66.27/100, orange 100/62.74/25.09)
    if self.color == 1 then
        love.graphics.setColor(0.0784, 0.6627, 1)   -- Blue
    elseif self.color == 2 then
        love.graphics.setColor(1, 0.6274, 0.2509)   -- Orange
    else
        love.graphics.setColor(1, 1, 1)             -- White
    end

    local patch = self.orientation == "vertical" and sprites.vertical or sprites.horizontal
    patch:draw(self.x - self.width / 2, self.y - self.height / 2, self.width, self.height)
end

return Bone
