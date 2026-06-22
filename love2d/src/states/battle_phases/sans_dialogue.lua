-- sans_dialogue phase.
-- Displays the current turn's dialogue line before the attack begins.
--
-- speaker == "narrator": renders as white box text anchored in the combat
--   zone (identical to action_resolve's ACT/ITEM/MERCY result box).
-- speaker == "sans" (or unset): renders as a speech bubble above Sans.
--
-- If the turn has no dialogue line, the phase exits immediately.

local Input     = require("src.systems.input")
local Dialogue  = require("src.ui.dialogue")
local Constants = require("src.core.constants")

-- Narrator box geometry, derived from the canonical combat-zone bounds so it
-- stays in sync with the same narrator text rendered by action_resolve.
local ZONE = Constants.COMBAT_ZONE
local NARRATOR_DLG_X = (ZONE.x1 + ZONE.x2) / 2   -- horizontal center
local NARRATOR_DLG_Y = ZONE.y2 - 6               -- just above the bottom border

-- Vertical offset from sans.y to the bottom anchor of the speech bubble.
-- sans.y is the body center (~168). The head top is roughly sans.y - 80,
-- so anchoring the bubble bottom at sans.y - 90 places it just above his skull.
local BUBBLE_Y_OFFSET = -90

local SansDialogue = {}

-- ---------------------------------------------------------------------------
-- Lifecycle
-- ---------------------------------------------------------------------------

function SansDialogue:enter(battle)
    local turn = battle.turnManager and battle.turnManager:current()
    local line    = turn and turn.dialogue or ""
    local speaker = turn and turn.speaker  or "narrator"

    -- If there is nothing to say, skip straight to the attack.
    if line == "" then
        battle:onDialogueDone()
        return
    end

    -- Keep the heart hidden while the text is displayed.
    battle.hideHeart = true

    self.dlg = Dialogue.new()

    if speaker == "sans" then
        -- Speech bubble anchored above Sans's head.
        local bx = battle.sans.x
        local by = battle.sans.y + BUBBLE_Y_OFFSET
        self.dlg:show(line, bx, by, "white")
    else
        -- Narrator box: widen the combat zone to the text-box area, then anchor
        -- the Dialogue at the same position action_resolve uses.
        battle.combatZone:setSize(ZONE.x1, ZONE.y1, ZONE.x2, ZONE.y2)
        self.dlg:show(line, NARRATOR_DLG_X, NARRATOR_DLG_Y, "white")
    end
end

function SansDialogue:exit(battle)
    self.dlg = nil
    battle.hideHeart = false
end

-- ---------------------------------------------------------------------------
-- Update
-- ---------------------------------------------------------------------------

function SansDialogue:update(dt, battle)
    -- Keep Sans animating while the text is shown.
    battle.sans:update(dt)

    if not self.dlg then return end

    self.dlg:update(dt)

    -- Confirm: skip typewriter if still running, otherwise dismiss and proceed.
    if Input:justPressed("confirm") then
        if not self.dlg:isComplete() then
            self.dlg:skip()
        else
            self.dlg:skip()   -- deactivates the dialogue
            battle:onDialogueDone()
        end
    end
end

-- ---------------------------------------------------------------------------
-- Input
-- ---------------------------------------------------------------------------

function SansDialogue:keypressed(key, battle)
    -- Navigation handled via Input singleton in update().
end

-- ---------------------------------------------------------------------------
-- Draw
-- ---------------------------------------------------------------------------

function SansDialogue:draw(battle)
    -- Draw the arena (heart hidden via battle.hideHeart).
    battle:drawArena()

    -- Draw dialogue (narrator box or Sans speech bubble).
    if self.dlg then
        self.dlg:draw()
    end

    love.graphics.setColor(1, 1, 1, 1)
end

return SansDialogue
