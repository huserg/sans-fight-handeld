-- Battle UI
-- Bottom UI with action buttons and HP cluster (Undertale style).
-- Layout mirrors the original Construct 2 BattleScreen (640x480 reference):
-- buttons 110x42 at (32/184/344/496, 432), name text "CHARA   LV 19" in
-- BattleFont scale 3 at (32,402).

local Fonts = require("src.ui.fonts")
local HpBar = require("src.ui.hp_bar")

local BattleUI = {}
BattleUI.__index = BattleUI

-- Button frames are exported with a 1px duplicated-edge border: the sheet
-- holds two 112x44 cells (normal, selected) whose real content is 110x42.
local BUTTON_W, BUTTON_H = 110, 42
local FRAME_PAD = 1
local FRAME_CELL_H = 44

local BUTTONS_Y = 432
local BUTTON_X = { 32, 184, 344, 496 }

local NAME_X, NAME_Y = 32, 402
local NAME_SCALE = 3

function BattleUI.new()
    local self = setmetatable({}, BattleUI)

    local names = { "fight", "act", "item", "mercy" }
    self.buttons = {}
    for i, name in ipairs(names) do
        local image = love.graphics.newImage("assets/sprites/ui" .. name .. "-sheet0.png")
        image:setFilter("nearest", "nearest")

        local imgW, imgH = image:getDimensions()
        self.buttons[i] = {
            name = name,
            x = BUTTON_X[i],
            image = image,
            normalQuad = love.graphics.newQuad(
                FRAME_PAD, FRAME_PAD, BUTTON_W, BUTTON_H, imgW, imgH),
            selectedQuad = love.graphics.newQuad(
                FRAME_PAD, FRAME_CELL_H + FRAME_PAD, BUTTON_W, BUTTON_H, imgW, imgH)
        }
    end

    -- Selected button (nil during attack phase)
    self.selectedButton = nil

    -- Player info (single label like the original BattleFont instance)
    self.playerName = "CHARA   LV 19"

    -- Delegate HP cluster rendering to the shared HpBar component
    self.hpBar = HpBar.new()

    return self
end

function BattleUI:setSelectedButton(index)
    self.selectedButton = index
end

-- Kept for API compatibility; the HUD has no per-frame animation.
function BattleUI:update(dt, hp, maxHp, karma)
    self.hpBar:update(dt, hp, maxHp, karma or 0)
end

function BattleUI:draw(hp, maxHp, karma)
    karma = karma or 0

    -- Black bar behind the bottom UI (sits just below the combat zone)
    love.graphics.setColor(0, 0, 0)
    love.graphics.rectangle("fill", 0, NAME_Y - 6, 640, 480 - (NAME_Y - 6))

    -- Player name and LV (one BattleFont label in the original layout)
    love.graphics.setColor(1, 1, 1)
    Fonts.battle:setScale(NAME_SCALE)
    Fonts.battle:draw(self.playerName, NAME_X, NAME_Y, "left")

    -- HP cluster (labels + bar + readout) delegated to HpBar
    self.hpBar:draw(hp, maxHp, karma)

    -- Action buttons at native size
    for i, btn in ipairs(self.buttons) do
        local isSelected = (self.selectedButton == i)
        local quad = isSelected and btn.selectedQuad or btn.normalQuad

        love.graphics.setColor(1, 1, 1)
        love.graphics.draw(btn.image, quad, btn.x, BUTTONS_Y)
    end
end

return BattleUI
