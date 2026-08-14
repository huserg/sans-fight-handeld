-- Action-resolve phase.
-- Displays the result of ACT-Check / ITEM as interactive in-box text (BTS
-- MenuCheckSans / MenuUseItem: DefaultFont "InfoText" at (48,272), typewriter,
-- Interactive=1, EndFunc=StartAttack), applies any immediate effects, then
-- starts the attack once the player dismisses the message. Spare and the
-- dunked path never enter this phase (handled directly in player_turn).

local Input   = require("src.systems.input")
local Audio   = require("src.systems.audio")
local BoxText = require("src.ui.box_text")

-- Wide zone bounds used as the dialogue-box area.
local WIDE_X1, WIDE_Y1, WIDE_X2, WIDE_Y2 = 33, 251, 608, 391

local ActionResolve = {}

-- ---------------------------------------------------------------------------
-- Lifecycle
-- ---------------------------------------------------------------------------

function ActionResolve:enter(battle)
    -- Hide the heart while the box text is displayed (BTS MenuState 0).
    battle.hideHeart = true

    -- Widen the combat zone to match the dialogue-box area.
    battle.combatZone:setSize(WIDE_X1, WIDE_Y1, WIDE_X2, WIDE_Y2)

    self.boxText = BoxText.new()

    local action = battle.pendingAction
    if action.kind == "act_check" then
        self:setupActCheck(battle)
    elseif action.kind == "item" then
        self:setupItem(action, battle)
    else
        -- Unknown action: skip the turn safely.
        self.boxText:show("* ...")
    end
end

-- Check text, verbatim from Battle.xml MenuCheckSans (2215).
function ActionResolve:setupActCheck(battle)
    self.boxText:show(
        "* SANS 1 ATK 1 DEF\n* The easiest enemy.\n* Can only deal 1 damage.")
end

-- Eat the chosen item: heal (clamped to MaxHP), remove it from the inventory,
-- and show the original message with the item's full name and DB heal value
-- (Battle.xml MenuUseItem, 2480-2515).
function ActionResolve:setupItem(action, battle)
    local item = battle.items and battle.items[action.index]
    if not item then
        self.boxText:show("* ...")
        return
    end

    battle.game.hp = math.min(battle.game.maxHp, battle.game.hp + item.heal)
    table.remove(battle.items, action.index)
    Audio:playSfx("playerHeal")

    self.boxText:show(
        "* You eat the " .. item.name .. ".\n"
        .. "* You recovered " .. item.heal .. " HP!")
end

function ActionResolve:exit(battle)
    battle.hideHeart = false
end

-- ---------------------------------------------------------------------------
-- Input
-- ---------------------------------------------------------------------------

function ActionResolve:keypressed(key, battle)
    -- Confirm is handled via the Input singleton in update().
end

-- ---------------------------------------------------------------------------
-- Update
-- ---------------------------------------------------------------------------

function ActionResolve:update(dt, battle)
    -- Keep combat zone and Sans animating.
    battle.combatZone:update(dt)
    battle.sans:update(dt)

    self.boxText:update(dt)

    -- Confirm: skip typewriter if still running, dismiss when complete
    -- (BTS Interactive text: confirm completes, then destroys + EndFunc).
    if Input:justPressed("confirm") then
        if not self.boxText:isComplete() then
            self.boxText:skip()
        else
            self.boxText:hide()
            battle:onPlayerActionDone()
        end
    end
end

-- ---------------------------------------------------------------------------
-- Draw
-- ---------------------------------------------------------------------------

function ActionResolve:draw(battle)
    -- Draw arena (heart hidden via battle.hideHeart).
    battle:drawArena()
    self.boxText:draw()
    love.graphics.setColor(1, 1, 1, 1)
end

return ActionResolve
