-- FIGHT target board leaving the screen (Battle.xml Target State 2): it narrows
-- by 960 px/s and loses 240 opacity points out of 100 per second while the
-- attack starts, and is destroyed at zero opacity.
local TargetFade = {}
TargetFade.__index = TargetFade

local NARROW_SPEED = 960
local FADE_SPEED = 2.4

function TargetFade.new(image, cx, cy)
    local w, h = image:getDimensions()
    return setmetatable({
        image = image, cx = cx, cy = cy, imageW = w, imageH = h,
        width = w, alpha = 1, dead = false,
        persistent = true,
    }, TargetFade)
end

function TargetFade:update(dt)
    self.width = self.width - NARROW_SPEED * dt
    self.alpha = self.alpha - FADE_SPEED * dt
    if self.alpha <= 0 then
        self.dead = true
    end
end

function TargetFade:draw()
    love.graphics.setColor(1, 1, 1, math.max(0, self.alpha))
    love.graphics.draw(self.image, self.cx, self.cy, 0,
        math.max(0, self.width) / self.imageW, 1, self.imageW / 2, self.imageH / 2)
    love.graphics.setColor(1, 1, 1, 1)
end

return TargetFade
