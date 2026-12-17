-- Platform Entity
-- A moving surface the player heart can stand on in blue (gravity) mode.
-- Drawn as the original Platform1/Platform2 9-patches.

local Constants = require("src.core.constants")
local NinePatch = require("src.systems.nine_patch")

-- BTS layout boundary used for direction-aware cull (Battle.xml:4890-4953).
local LAYOUT_W = Constants.SCREEN_W   -- 640
local LAYOUT_H = Constants.SCREEN_H   -- 480

local Platform = {}
Platform.__index = Platform

local sprites = { loaded = false }

local function loadSprites()
    if sprites.loaded then return end
    -- Platform1 (body) and Platform2 (outline) are 9-patches with 4/4/2/2 margins.
    local body = love.graphics.newImage("assets/sprites/platform1.png")
    local outline = love.graphics.newImage("assets/sprites/platform2.png")
    body:setFilter("nearest", "nearest")
    outline:setFilter("nearest", "nearest")
    sprites.tileW, sprites.tileH = body:getDimensions()
    sprites.body = NinePatch.new(body, 4, 4, 2, 2)
    sprites.outline = NinePatch.new(outline, 4, 4, 2, 2)
    sprites.loaded = true
end

-- x = left edge, y = top surface
-- reverse (truthy/non-zero) makes the platform ping-pong inside the combat zone
-- instead of travelling off-screen, matching the original Reverse behavior.
function Platform.new(x, y, width, direction, speed, reverse, combatZone)
    loadSprites()

    local self = setmetatable({}, Platform)
    self.x = x
    self.y = y
    self.width = math.max(width or 0, sprites.tileW)
    self.height = sprites.tileH
    self.isPlatform = true
    self.dead = false

    self.direction = direction or 0
    self.speed = speed or 0
    self.reverse = (reverse ~= nil and reverse ~= 0) and true or false
    self.combatZone = combatZone

    self:applyVelocity()

    return self
end

-- Derive velocity from the current direction (0=right,1=down,2=left,3=up)
function Platform:applyVelocity()
    local s = self.speed
    local vx, vy = 0, 0
    if self.direction == 0 then vx = s
    elseif self.direction == 1 then vy = s
    elseif self.direction == 2 then vx = -s
    elseif self.direction == 3 then vy = -s end
    self.vx, self.vy = vx, vy
end

-- Flip direction (0<->2, 1<->3) when the leading edge reaches the zone edge.
function Platform:bounce()
    local zx1, zy1, zx2, zy2 = self.combatZone:getBounds()
    local d = self.direction
    if d == 0 and self.x + self.width >= zx2 then
        self.direction = 2
    elseif d == 1 and self.y + self.height >= zy2 then
        self.direction = 3
    elseif d == 2 and self.x <= zx1 then
        self.direction = 0
    elseif d == 3 and self.y <= zy1 then
        self.direction = 1
    else
        return
    end
    self:applyVelocity()
end

function Platform:update(dt)
    self.x = self.x + self.vx * dt
    self.y = self.y + self.vy * dt

    if self.reverse and self.combatZone then
        self:bounce()
    else
        -- Layout-edge culling matching BTS (Battle.xml:4890-4953): destroy only
        -- once the platform has fully cleared the layout on its exit side.
        if (self.vx > 0 and self.x > LAYOUT_W)
        or (self.vx < 0 and self.x + self.width < 0)
        or (self.vy > 0 and self.y > LAYOUT_H)
        or (self.vy < 0 and self.y + self.height < 0) then
            self.dead = true
        end
    end
end

function Platform:draw()
    love.graphics.setColor(1, 1, 1)
    -- Integer origin: nearest filtering samples across texel edges otherwise.
    local x = math.floor(self.x + 0.5)
    local y = math.floor(self.y + 0.5)
    sprites.body:draw(x, y, self.width, self.height)
    -- Platform2 outline sits 4px above the body (Battle.xml:2919-2923).
    sprites.outline:draw(x, y - 4, self.width, self.height)
end

return Platform
