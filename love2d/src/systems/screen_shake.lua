-- View shake, as the original SansShake group (Battle.xml): every 1/30s the
-- intensity drops by one and the view scrolls to centre + intensity * (+/-1)
-- on each axis. x, y is that scroll offset.

local STEP = 1 / 30

local ScreenShake = {}
ScreenShake.__index = ScreenShake

-- randomBit() returns 0 or 1 and picks each axis sign.
function ScreenShake.new(randomBit)
    return setmetatable({ intensity = 0, timer = 0, x = 0, y = 0, randomBit = randomBit }, ScreenShake)
end

function ScreenShake:start(intensity)
    self.intensity = math.floor(intensity)
    self.timer = 0
end

function ScreenShake:update(dt)
    if self.intensity > 0 then
        self.timer = self.timer + dt
    else
        self.x, self.y = 0, 0
    end
    if self.timer >= STEP then
        self.timer = self.timer - STEP
        self.intensity = self.intensity - 1
        self.x = self.intensity * (self.randomBit() == 1 and 1 or -1)
        self.y = self.intensity * (self.randomBit() == 1 and 1 or -1)
    end
end

return ScreenShake
