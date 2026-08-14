-- Damage number shown over Sans after a FIGHT swing.
-- Original MISS (Battle.xml:1965-1996 and the DodgeState blocks): a static
-- DamageFont at a fixed position, tinted 75% grey, destroyed after 1 second —
-- it does not rise or fade. Hit numbers (the final 9999) rise and fade.
-- Construction and update are LOVE-free so they can be headless-tested.
local Fonts = require("src.ui.fonts")

local DamageNumber = {}
DamageNumber.__index = DamageNumber

local DEFAULT_LIFETIME = 1.0  -- seconds until the number disappears
local RISE_SPEED = 40         -- pixels per second upward (hit numbers only)

-- lifetime: the C2 Timeout (1s for the auto-miss, 1.5s for the dodge MISS)
function DamageNumber.new(text, x, y, lifetime)
    local str = tostring(text)
    return setmetatable({
        text     = str,
        isMiss   = (str == "MISS"),
        x        = x,
        y        = y,
        timer    = 0,
        lifetime = lifetime or DEFAULT_LIFETIME,
        dead     = false,
        -- Survives Battle:clearEntities at attack load (original MISS persists
        -- into the attack for its timeout)
        persistent = true,
    }, DamageNumber)
end

function DamageNumber:update(dt)
    self.timer = self.timer + dt
    if not self.isMiss then
        self.y = self.y - RISE_SPEED * dt
    end
    if self.timer >= self.lifetime then
        self.dead = true
    end
end

function DamageNumber:draw()
    if self.isMiss then
        -- Static grey, no fade (C2 Tint 75/75/75)
        love.graphics.setColor(0.75, 0.75, 0.75, 1)
        Fonts.damage:setScale(1)
        Fonts.damage:draw(self.text, self.x, self.y, "left")
    else
        local alpha = math.max(0, 1 - self.timer / self.lifetime)
        love.graphics.setColor(1, 0, 0, alpha)
        Fonts.damage:setScale(1)
        Fonts.damage:draw(self.text, self.x, self.y, "center")
    end
    love.graphics.setColor(1, 1, 1, 1)
end

return DamageNumber
