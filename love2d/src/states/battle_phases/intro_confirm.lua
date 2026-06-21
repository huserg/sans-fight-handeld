-- intro_confirm phase.
-- Shows a Sans speech bubble ("ready?" / "here we go.") and waits for the
-- player to press confirm before proceeding. Faithful to BTS/Undertale, where
-- Sans speaks and the player must confirm to begin the fight, then again before
-- the music kicks in. The bubble text and the post-confirm callback are set on
-- the battle (battle.introPrompt / battle.introOnConfirm) before entering.

local Input    = require("src.systems.input")
local Dialogue = require("src.ui.dialogue")

-- Vertical offset from sans.y to the bubble bottom anchor (matches sans_dialogue).
local BUBBLE_Y_OFFSET = -90

local IntroConfirm = {}

function IntroConfirm:enter(battle)
    -- Keep the heart hidden while Sans is speaking.
    battle.hideHeart = true

    local line = battle.introPrompt or ""
    local bx = battle.sans.x
    local by = battle.sans.y + BUBBLE_Y_OFFSET

    self.dlg = Dialogue.new()
    self.dlg:show(line, bx, by, "white")
end

function IntroConfirm:exit(battle)
    self.dlg = nil
    battle.hideHeart = false
end

function IntroConfirm:update(dt, battle)
    -- Keep Sans animating while the bubble is shown.
    battle.sans:update(dt)

    if not self.dlg then return end
    self.dlg:update(dt)

    -- Confirm: skip the typewriter if it is still running, otherwise dismiss
    -- the bubble and run the stored callback.
    if Input:justPressed("confirm") then
        if not self.dlg:isComplete() then
            self.dlg:skip()
        else
            self.dlg:skip()   -- deactivates the dialogue
            local onConfirm = battle.introOnConfirm
            battle.introOnConfirm = nil
            battle.introPrompt = nil
            if onConfirm then onConfirm(battle) end
        end
    end
end

function IntroConfirm:keypressed(key, battle)
    -- Confirm handled via the Input singleton in update().
end

function IntroConfirm:draw(battle)
    battle:drawArena()
    if self.dlg then
        self.dlg:draw()
    end
    love.graphics.setColor(1, 1, 1, 1)
end

return IntroConfirm
