-- Sans speech bubble: RPGText.xml SansText, an interactive RPGText in a SpeechBubble.

local Audio = require("src.systems.audio")
local Fonts = require("src.ui.fonts")

local SansSpeech = {}
SansSpeech.__index = SansSpeech

local CHAR_TIME = 1 / 30
local BUBBLE_DX, BUBBLE_DY = 64, -128
local TEXT_DX, TEXT_DY = 32, 16
local TEXT_WIDTH = 256
-- SpeechBubble Default frame in speechbubble-sheet0.png (data.js), hotspot top-left.
local FRAME = { 1, 1, 237, 104 }

function SansSpeech.new()
    return setmetatable({ active = false, text = "", chars = 0, t = 0, x = 0, y = 0 }, SansSpeech)
end

-- legsX/legsY: the SansLegs anchor (feet). onDone runs when the player dismisses the line.
function SansSpeech:show(text, legsX, legsY, onDone)
    self.text = text
    self.chars = 0
    self.t = 0
    self.x = legsX + BUBBLE_DX
    self.y = legsY + BUBBLE_DY
    self.onDone = onDone
    self.active = true
end

function SansSpeech:hide()
    self.active = false
    self.onDone = nil
end

function SansSpeech:isActive()
    return self.active
end

function SansSpeech:isComplete()
    return self.chars >= #self.text
end

function SansSpeech:visibleText()
    return self.text:sub(1, self.chars)
end

function SansSpeech:textX() return self.x + TEXT_DX end
function SansSpeech:textY() return self.y + TEXT_DY end

function SansSpeech:update(dt)
    if not self.active then return end
    self.t = self.t + dt
    if not self:isComplete() and self.t >= CHAR_TIME then
        self.t = self.t - CHAR_TIME
        self.chars = self.chars + 1
        Audio:playSfx("sansSpeak")
    end
end

function SansSpeech:confirm()
    if not self.active or not self:isComplete() then return end
    local onDone = self.onDone
    self:hide()
    if onDone then onDone() end
end

function SansSpeech:cancel()
    if self.active then
        self.chars = #self.text
        self.t = 0
    end
end

function SansSpeech:draw()
    if not self.active then return end
    if not self.image then
        self.image = love.graphics.newImage("assets/sprites/speechbubble-sheet0.png")
        self.image:setFilter("nearest", "nearest")
        local iw, ih = self.image:getDimensions()
        self.quad = love.graphics.newQuad(FRAME[1], FRAME[2], FRAME[3], FRAME[4], iw, ih)
    end
    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.draw(self.image, self.quad, self.x, self.y)
    love.graphics.setColor(0, 0, 0, 1)
    Fonts.sans:setScale(1)
    Fonts.sans:draw(self:visibleText(), self:textX(), self:textY(), "left", TEXT_WIDTH)
    love.graphics.setColor(1, 1, 1, 1)
end

return SansSpeech
