-- Attack phase: runs the current attack CSV via the sequencer, updates
-- entities and collisions. On EndAttack it asks the battle what comes next.

local Audio = require("src.systems.audio")
local Input = require("src.systems.input")

local AttackPhase = {}

function AttackPhase:enter(battle)
    -- The attack to run is loaded on the battle before switching to this phase
end

function AttackPhase:update(dt, battle)
    if battle.sequencer then
        battle.sequencer:update(dt)
        if battle.sequencer:isFinished() then
            battle:onAttackFinished()
            return
        end
    end

    battle.combatZone:update(dt)

    battle.playerHeart.platforms = battle:getPlatforms()
    battle.playerHeart:update(dt)

    -- Hard slam impact: sounds, and 1 HP when SansSlamDamage is on (never the last one).
    local impact = battle.playerHeart:takeSlamImpact()
    if impact then
        Audio:playSfx("playerDamaged")
        Audio:playSfx("slam")
        battle.shake:start(impact / 90)
        if battle.playerHeart.slamDamage and battle.game.hp > 1 then
            battle.game.hp = battle.game.hp - 1
        end
    end

    battle.sans:update(dt)
    battle:updateEntities(dt)
    battle:checkCollisions(dt)

    -- Update attack timer
    battle.attackTimer = battle.attackTimer + dt

    -- SansText pauses the timeline until the player dismisses the line.
    battle.speech:update(dt)
    if Input:justPressed("confirm") then battle.speech:confirm() end
    if Input:justPressed("cancel") then battle.speech:cancel() end

    -- Test bone spawning (only when no attack loaded)
    if battle.useTestSpawner then
        battle:updateTestSpawner(dt)
    end

    battle:checkGameOver()
end

function AttackPhase:draw(battle)
    battle:drawArena()
end

return AttackPhase
