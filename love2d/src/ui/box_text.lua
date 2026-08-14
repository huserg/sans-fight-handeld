-- Box Text
-- Plain in-box text matching the original DefaultFont "InfoText" object
-- (Battle.xml MenuBattle / MenuUseItem / MenuCheckSans): white, left-aligned,
-- created at (48,272) with a 544px line area, scale 2, typewriter at one
-- character per 1/30s, no background and no voice. Pre-wrapped text only
-- (all original strings carry their own newlines).

local Fonts = require("src.ui.fonts")

local BoxText = {}
BoxText.__index = BoxText

local TEXT_X = 48
local TEXT_Y = 272
local SCALE = 2
local CHAR_DELAY = 1 / 30
local LINE_HEIGHT = 32   -- 16px glyphs at scale 2

function BoxText.new()
    return setmetatable({
        active = false,
        text = "",
        displayedChars = 0,
        charTimer = 0,
        complete = false,
    }, BoxText)
end

function BoxText:show(text)
    self.text = text or ""
    self.displayedChars = 0
    self.charTimer = 0
    self.complete = (#self.text == 0)
    self.active = true
end

function BoxText:hide()
    self.active = false
end

function BoxText:isActive()
    return self.active
end

function BoxText:isComplete()
    return self.complete
end

-- Reveal the full text at once (used on confirm while still typing)
function BoxText:skip()
    self.displayedChars = #self.text
    self.complete = true
end

function BoxText:update(dt)
    if not self.active or self.complete then return end

    self.charTimer = self.charTimer + dt
    while self.charTimer >= CHAR_DELAY and self.displayedChars < #self.text do
        self.charTimer = self.charTimer - CHAR_DELAY
        self.displayedChars = self.displayedChars + 1
    end
    if self.displayedChars >= #self.text then
        self.complete = true
    end
end

function BoxText:draw()
    if not self.active then return end

    love.graphics.setColor(1, 1, 1, 1)
    Fonts.default:setScale(SCALE)

    local shown = self.text:sub(1, self.displayedChars)
    local y = TEXT_Y
    for line in (shown .. "\n"):gmatch("([^\n]*)\n") do
        Fonts.default:draw(line, TEXT_X, y, "left")
        y = y + LINE_HEIGHT
    end
end

return BoxText
