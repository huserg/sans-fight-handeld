-- Ending: victory.
-- The finishing FIGHT has connected on the asleep Sans. A big damage number
-- pops over him, then Sans speaks his final line and the game returns to menu.
--
-- BTS reference (Event sheets/Battle.xml):
--   * 1405-1417: at sans_final's end Sans is already in the Tired pose / Tired2
--     head, all audio stopped, and he has said "huff... puff..." (shown during
--     the finishing menu in battle.lua / player_turn.lua).
--   * 1474-1486 (Win1): after that line is dismissed Sans says
--     "alright, i guess you win." (callback Win2).
--   * 1487-1498 (Win2): the game goes to the MainMenu layout.
--
-- This phase covers the Win1 -> Win2 -> menu beats. The line is Sans-spoken, so
-- it uses the Sans speech bubble (consistent with sans_dialogue's "sans" speaker),
-- not the white narrator box.

local Input        = require("src.systems.input")
local Audio        = require("src.systems.audio")
local Dialogue     = require("src.ui.dialogue")
local DamageNumber = require("src.ui.damage_number")

-- Speech-bubble anchor above Sans's head (same offset sans_dialogue uses).
local BUBBLE_Y_OFFSET = -90

-- Damage shown over Sans on the killing blow.
local VICTORY_DAMAGE = "9999"

-- Sans's final BTS line (Battle.xml:1483). Two lines, anchored above his head.
local VICTORY_LINE = "alright, i guess\nyou win."

-- Brief pause (seconds) between the hit landing and the final line.
local HIT_PAUSE = 0.8

local EndingVictory = {}

-- ---------------------------------------------------------------------------
-- Lifecycle
-- ---------------------------------------------------------------------------

function EndingVictory:enter(battle)
    battle.hideHeart = true

    -- Music was already stopped at the end of sans_final (battle.lua last-turn
    -- branch); no need to stop it again here.

    -- Keep Sans in the tired/asleep pose he took at the end of sans_final.
    if battle.sans then
        battle.sans:setAnimation("Tired")
        battle.sans:setHead("Tired2")
    end

    -- The finishing menu's "huff... puff..." bubble has served its purpose;
    -- clear it so only the victory line shows.
    battle.sansText = nil
    if battle.sansBubble then battle.sansBubble:hide() end

    -- Spawn the big damage number over Sans.
    local sx, sy = battle.sans.x, battle.sans.y
    self.damageNumbers = { DamageNumber.new(VICTORY_DAMAGE, sx, sy - 50) }

    -- Play the hit SFX.
    Audio:playSfx("playerFight")

    self.dlg             = Dialogue.new()
    self.hitPause        = HIT_PAUSE
    self.dialoguePending = true
    self.done            = false
end

function EndingVictory:exit(battle)
    battle.hideHeart = false
    self.dlg = nil
    self.damageNumbers = {}
end

-- ---------------------------------------------------------------------------
-- Update
-- ---------------------------------------------------------------------------

function EndingVictory:update(dt, battle)
    battle.combatZone:update(dt)
    battle.sans:update(dt)

    -- Update floating damage numbers.
    for i = #self.damageNumbers, 1, -1 do
        self.damageNumbers[i]:update(dt)
        if self.damageNumbers[i].dead then
            table.remove(self.damageNumbers, i)
        end
    end

    -- Hit pause before the final line appears.
    if self.dialoguePending then
        self.hitPause = self.hitPause - dt
        if self.hitPause <= 0 then
            self.dialoguePending = false
            self.dlg:show(VICTORY_LINE, battle.sans.x, battle.sans.y + BUBBLE_Y_OFFSET, "white")
        end
        return
    end

    if self.done then
        battle.game:setState("menu")
        return
    end

    if not self.dlg then return end

    self.dlg:update(dt)

    if Input:justPressed("confirm") then
        if not self.dlg:isComplete() then
            self.dlg:skip()
        else
            self.dlg:skip()
            self.dlg  = nil
            self.done = true
        end
    end
end

-- ---------------------------------------------------------------------------
-- Draw
-- ---------------------------------------------------------------------------

function EndingVictory:draw(battle)
    battle:drawArena()

    -- Damage numbers floating above Sans.
    for _, dn in ipairs(self.damageNumbers) do
        dn:draw()
    end

    if self.dlg then
        self.dlg:draw()
    end

    love.graphics.setColor(1, 1, 1, 1)
end

return EndingVictory
