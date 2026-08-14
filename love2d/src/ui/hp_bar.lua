-- HP/KR HUD cluster (labels, bar, readout) at the original BattleScreen
-- positions: HP label sprite bottom-left at (224,416), bar background 110x21
-- at (256,400), KR label bottom-right at (400,416), HP text (BattleFont
-- scale 3) at (416,400). Bar widths and text follow Battle.xml:8460-8552:
-- yellow = bg * HP/MaxHP (raw HP), purple overlays the doomed KR segment,
-- text shows raw HP zero-padded and turns magenta while KR > 0.

local Fonts = require("src.ui.fonts")

local HpBar = {}
HpBar.__index = HpBar

local LABEL_HP_X, LABEL_HP_Y = 224, 406   -- 23x10 sprite, bottom edge at 416
local LABEL_KR_X, LABEL_KR_Y = 377, 406   -- right edge at 400
local BAR_X, BAR_Y = 256, 400
local BAR_WIDTH, BAR_HEIGHT = 110, 21     -- floor(MaxHP * 1.2) at MaxHP 92
local TEXT_X, TEXT_Y = 416, 400
local TEXT_SCALE = 3

local function loadSprite(path)
    local img = love.graphics.newImage(path)
    img:setFilter("nearest", "nearest")
    return img
end

function HpBar.new()
    local self = setmetatable({}, HpBar)
    self.labelHp    = loadSprite("assets/sprites/hp-sheet0.png")
    self.labelKr    = loadSprite("assets/sprites/kr-sheet0.png")
    self.background = loadSprite("assets/sprites/hpbackground.png")
    self.barYellow  = loadSprite("assets/sprites/hpbar.png")
    self.barPurple  = loadSprite("assets/sprites/krbar.png")
    return self
end

-- Kept for API compatibility with callers; the original bar has no smoothing
-- (widths are set directly every tick).
function HpBar:update(dt, currentHp, maxHp, karma)
end

-- Stretch a (solid-color) sprite over a rect.
local function drawStretched(img, x, y, w, h)
    if w <= 0 or h <= 0 then return end
    local iw, ih = img:getDimensions()
    love.graphics.draw(img, x, y, 0, w / iw, h / ih)
end

function HpBar:draw(currentHp, maxHp, karma)
    karma = math.max(0, karma or 0)
    local hp = math.max(0, currentHp)

    love.graphics.setColor(1, 1, 1)
    love.graphics.draw(self.labelHp, LABEL_HP_X, LABEL_HP_Y)
    love.graphics.draw(self.labelKr, LABEL_KR_X, LABEL_KR_Y)

    -- Background (missing HP), yellow raw-HP fill, purple doomed KR segment.
    drawStretched(self.background, BAR_X, BAR_Y, BAR_WIDTH, BAR_HEIGHT)
    drawStretched(self.barYellow, BAR_X, BAR_Y, BAR_WIDTH * hp / maxHp, BAR_HEIGHT)
    if karma > 0 then
        drawStretched(self.barPurple,
            BAR_X + BAR_WIDTH * (hp - karma) / maxHp, BAR_Y,
            math.ceil(BAR_WIDTH * karma / maxHp), BAR_HEIGHT)
    end

    -- Raw-HP readout, magenta while KR is draining (C2 Tint green -> 0).
    if karma > 0 then
        love.graphics.setColor(1, 0, 1)
    else
        love.graphics.setColor(1, 1, 1)
    end
    Fonts.battle:setScale(TEXT_SCALE)
    Fonts.battle:draw(string.format("%02d / %d", math.floor(hp), maxHp),
        TEXT_X, TEXT_Y, "left")
    love.graphics.setColor(1, 1, 1)
end

return HpBar
