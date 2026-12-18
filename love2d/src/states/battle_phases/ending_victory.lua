-- Ending: victory (Battle.xml 1405-1498).
-- sans_final is over: the menu stays disabled, Sans is tired, all audio stops and he
-- says "huff... puff..." (callback Win1), then "alright, i guess you win." (callback
-- Win2), which returns to the main menu. Each line waits for confirm.

local Input = require("src.systems.input")
local Audio = require("src.systems.audio")

local WIN_LINE = "alright, i guess\nyou win."

local EndingVictory = {}

function EndingVictory:enter(battle)
    self.done = false
    Audio:stopAll()
    battle.sans:setAnimation("Tired")
    battle.sans:setHead("Tired2")
    battle:showSansText("huff... puff...", function()
        battle:showSansText(WIN_LINE, function() self.done = true end)
    end)
end

function EndingVictory:exit(battle)
    battle.speech:hide()
end

function EndingVictory:update(dt, battle)
    battle.combatZone:update(dt)
    battle.sans:update(dt)
    battle.speech:update(dt)

    if self.done then
        battle.game:setState("menu")
        return
    end

    if Input:justPressed("confirm") then
        battle.speech:confirm()
    elseif Input:justPressed("cancel") then
        battle.speech:cancel()
    end
end

function EndingVictory:draw(battle)
    battle:drawArena()
end

return EndingVictory
