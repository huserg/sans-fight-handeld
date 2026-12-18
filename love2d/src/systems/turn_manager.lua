-- Fight progression from Battle.xml StartAttack / EndAttack.
-- HitAttempts counts FIGHT swings and picks the phase. NextAttack counts the
-- attacks played in the phase, whatever the player did in the menu.

local TurnManager = {}
TurnManager.__index = TurnManager

local SPARE_AT = 13
local LAST_PHASE2 = 22

local PHASE1 = {
    "sans_intro", "sans_bonegap1", "sans_bluebone", "sans_bonegap2",
    "sans_platforms1", "sans_platforms2", "sans_platforms3", "sans_platforms4",
    "sans_platformblaster", "sans_platforms4hard", "sans_bonegap1fast",
    "sans_boneslideh", "sans_bonegap2", "sans_platformblasterfast",
}
local PHASE1_RANDOM = {
    "sans_bonegap1fast", "sans_bonegap2", "sans_boneslideh", "sans_platformblasterfast",
}
local PHASE2 = {
    "sans_multi1", "sans_randomblaster1", "sans_multi2", "sans_bonestab1",
    "sans_bonestab2", "sans_randomblaster2", "sans_boneslidev", "sans_multi3",
    "sans_bonestab3",
}
local PHASE2_RANDOM = { "sans_bonestab3", "sans_multi3", "sans_randomblaster2" }

local FIGHT_TEXT = {
    [13] = "* Sans is taking a break.",
    [15] = "* The REAL battle finally begins.",
    [19] = "* Reading this doesn't seem\n  like the best use of time.",
    [20] = "* Sans is starting to look\n  really tired.",
    [21] = "* Sans is preparing something.",
    [22] = "* Sans is getting ready to\n  use his special attack.",
}

-- `random(n)` returns an integer in 1..n.
function TurnManager.new(random)
    return setmetatable({
        hitAttempts = 0,
        nextAttack  = 0,
        random      = random or math.random,
    }, TurnManager)
end

function TurnManager:fromList(list, randomList)
    local name = list[self.nextAttack + 1]
    if name then
        self.nextAttack = self.nextAttack + 1
        return name
    end
    return randomList[self.random(#randomList)]
end

-- Name of the attack StartAttack runs now.
function TurnManager:startAttack()
    local ha = self.hitAttempts
    if ha < SPARE_AT then
        return self:fromList(PHASE1, PHASE1_RANDOM)
    elseif ha == SPARE_AT then
        self.nextAttack = 0
        return "sans_spare"
    elseif ha <= LAST_PHASE2 then
        return self:fromList(PHASE2, PHASE2_RANDOM)
    end
    return "sans_final"
end

function TurnManager:onFight()
    self.hitAttempts = self.hitAttempts + 1
end

function TurnManager:isSpare()
    return self.hitAttempts == SPARE_AT
end

-- True once sans_final is the attack to play (and after it).
function TurnManager:isOver()
    return self.hitAttempts > LAST_PHASE2
end

-- Menu box text shown after an attack, from the KR at that moment.
function TurnManager:infoText(kr)
    local ha = self.hitAttempts
    if FIGHT_TEXT[ha] then return FIGHT_TEXT[ha] end
    if ha < SPARE_AT and self.nextAttack == 1 then
        return "* You feel like you're going to\n  have a bad time."
    end
    if kr >= 20 then return "* KARMA coursing through your\n  veins." end
    if kr >= 10 then return "* You felt your sins weighing\n  on your neck." end
    return "* You felt your sins crawling\n  on your back."
end

return TurnManager
