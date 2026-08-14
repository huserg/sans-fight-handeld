-- Turn manager: walks the ordered fight script and reports per-turn data.
-- Pure logic, no LOVE dependency.

local script = require("src.data.fight_script")

local TurnManager = {}
TurnManager.__index = TurnManager

function TurnManager.new()
    return setmetatable({ index = 0 }, TurnManager)
end

function TurnManager:currentTurn()
    return self.index
end

-- Advance to the next turn and return its entry, or nil past the end
function TurnManager:advance()
    if self.index >= #script then
        self.index = #script + 1
        return nil
    end
    self.index = self.index + 1
    return script[self.index]
end

function TurnManager:current()
    return script[self.index]
end

-- The turn that plays next if the player completes a FIGHT swing. During the
-- player menu, `current()` is the attack that just played (and replays on any
-- non-FIGHT action); the box flavor text shown in that menu belongs to the
-- upcoming turn, matching the BTS InfoText-per-HitAttempts model.
function TurnManager:peekNext()
    return script[self.index + 1]
end

function TurnManager:isLastTurn()
    return self.index >= #script
end

-- The intro turn (turn 1) runs without a preceding player menu
function TurnManager:isIntro(turn)
    return turn ~= nil and turn.attack == "sans_intro"
end

-- BTS progression model (Battle.xml): the attack that plays each round is
-- selected by SansLegs.HitAttempts, which increments by 1 ONLY inside the FIGHT
-- swing resolution (DodgeState 3, ~line 7442). ACT / ITEM / MERCY all end their
-- turn by calling StartAttack WITHOUT touching HitAttempts, so the same attack
-- replays. Here `index` is the HitAttempts equivalent.
--
-- shouldAdvanceAfterAttack: reports whether the current turn is the intro, the
-- single turn that advances to the first real attack (sans_bonegap1) without a
-- preceding player menu. Every later attack is followed by a player menu and must
-- NOT advance on its own; progression then happens exclusively via advanceOnFight().
--
-- The intro advance is driven by the battle through the "here we go." confirm gate
-- (Battle:startFirstRealAttack), which advances exactly once and plays bonegap1
-- before opening the first menu. This predicate documents/guards that contract.
function TurnManager:shouldAdvanceAfterAttack()
    return self:isIntro(self:current())
end

-- Advance the progression because the player completed a FIGHT swing.
-- Mirrors the HitAttempts +1 in the BTS DodgeState 3 block. No-op once on the
-- last turn so the finishing menu (sansAsleep) stays on sans_final.
function TurnManager:advanceOnFight()
    if self:isLastTurn() then return nil end
    return self:advance()
end

return TurnManager
