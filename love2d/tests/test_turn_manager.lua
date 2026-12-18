-- Fight progression from Battle.xml StartAttack / EndAttack.
local TurnManager = require("src.systems.turn_manager")

local function firstChoice() return 1 end

local function fightTo(tm, hitAttempts)
    while tm.hitAttempts < hitAttempts do tm:onFight() end
end

describe("TurnManager attack selection", function()
    it("plays the phase 1 list in order whatever the player does", function()
        local tm = TurnManager.new(firstChoice)
        assert_eq(tm:startAttack(), "sans_intro")
        assert_eq(tm:startAttack(), "sans_bonegap1")
        assert_eq(tm:startAttack(), "sans_bluebone")
        assert_eq(tm:startAttack(), "sans_bonegap2")
    end)

    it("picks a random phase 1 attack once the list is done", function()
        local tm = TurnManager.new(function(n) return n end)
        for _ = 1, 14 do tm:startAttack() end
        assert_eq(tm:startAttack(), "sans_platformblasterfast")
        assert_eq(tm:startAttack(), "sans_platformblasterfast")
    end)

    it("plays the spare at 13 FIGHTs and restarts the list for phase 2", function()
        local tm = TurnManager.new(firstChoice)
        for _ = 1, 5 do tm:startAttack() end
        fightTo(tm, 13)
        assert_true(tm:isSpare())
        assert_eq(tm:startAttack(), "sans_spare")
        tm:onFight()
        assert_eq(tm:startAttack(), "sans_multi1")
        assert_eq(tm:startAttack(), "sans_randomblaster1")
    end)

    it("picks a random phase 2 attack once its list is done", function()
        local tm = TurnManager.new(function(n) return n end)
        fightTo(tm, 14)
        for _ = 1, 9 do tm:startAttack() end
        assert_eq(tm:startAttack(), "sans_randomblaster2")
    end)

    it("plays the final attack past 22 FIGHTs", function()
        local tm = TurnManager.new(firstChoice)
        fightTo(tm, 23)
        assert_true(tm:isOver())
        assert_eq(tm:startAttack(), "sans_final")
    end)
end)

describe("TurnManager menu text", function()
    it("follows KR during phase 1", function()
        local tm = TurnManager.new(firstChoice)
        tm:startAttack()
        tm:startAttack()
        assert_eq(tm:infoText(0), "* You felt your sins crawling\n  on your back.")
        assert_eq(tm:infoText(10), "* You felt your sins weighing\n  on your neck.")
        assert_eq(tm:infoText(20), "* KARMA coursing through your\n  veins.")
    end)

    it("warns of a bad time after the intro", function()
        local tm = TurnManager.new(firstChoice)
        tm:startAttack()
        assert_eq(tm:infoText(0), "* You feel like you're going to\n  have a bad time.")
    end)

    it("uses the FIGHT count lines over the KR lines", function()
        local tm = TurnManager.new(firstChoice)
        fightTo(tm, 13)
        assert_eq(tm:infoText(25), "* Sans is taking a break.")
        fightTo(tm, 15)
        assert_eq(tm:infoText(0), "* The REAL battle finally begins.")
        fightTo(tm, 22)
        assert_eq(tm:infoText(0), "* Sans is getting ready to\n  use his special attack.")
    end)
end)
