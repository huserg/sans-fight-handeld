local TurnManager = require("src.systems.turn_manager")

describe("TurnManager", function()
    it("starts before the first turn and advances to it", function()
        local tm = TurnManager.new()
        assert_eq(tm:currentTurn(), 0)
        local t = tm:advance()
        assert_eq(tm:currentTurn(), 1)
        assert_eq(t.attack, "sans_intro")
    end)

    it("returns each turn's attack in script order", function()
        local tm = TurnManager.new()
        tm:advance()
        local t2 = tm:advance()
        assert_eq(t2.attack, "sans_bonegap1")
        assert_eq(t2.dialogue:find("sins") ~= nil, true)
    end)

    it("flags the spare offer and final turns by event", function()
        local tm = TurnManager.new()
        local spare, final
        for _ = 1, 25 do
            local t = tm:advance()
            if t and t.event == "spare_offer" then spare = t end
            if t and t.event == "final" then final = t end
        end
        assert_eq(spare.attack, "sans_spare")
        assert_eq(final.attack, "sans_final")
    end)

    it("reports finished after the last turn", function()
        local tm = TurnManager.new()
        for _ = 1, 25 do tm:advance() end
        assert_true(tm:isLastTurn())
        assert_true(tm:advance() == nil)
    end)

    it("the intro turn has no player menu before it", function()
        local tm = TurnManager.new()
        local t = tm:advance()
        assert_true(tm:isIntro(t))
    end)

    -- FIGHT-gated progression (BTS HitAttempts). Progression advances ONLY on a
    -- FIGHT swing; ACT/ITEM/MERCY leave the index unchanged (same attack replays).
    it("flags the intro as the only auto-advancing turn, never a real attack", function()
        local tm = TurnManager.new()
        tm:advance() -- intro (index 1)
        assert_true(tm:shouldAdvanceAfterAttack())
        tm:advance() -- index 2 (first real attack)
        -- A real attack finishing must NOT auto-advance.
        assert_eq(tm:shouldAdvanceAfterAttack(), false)
    end)

    -- Off-by-one regression (Package I): the intro flows into sans_bonegap1 as
    -- the FIRST real attack, played before any menu. Previously a double advance
    -- (auto-advance to bonegap1 + the first FIGHT swing) skipped bonegap1 and
    -- played sans_bluebone first. The corrected flow advances exactly once at the
    -- "here we go." gate, so bonegap1 is the first real attack reached.
    it("plays sans_bonegap1 as the first real attack (no skip to bluebone)", function()
        local tm = TurnManager.new()
        tm:advance() -- startBattle -> intro (index 1)
        assert_eq(tm:current().attack, "sans_intro")
        -- "here we go." gate advances exactly once into the first real attack.
        tm:advance()
        assert_eq(tm:current().attack, "sans_bonegap1")
        -- bonegap1 plays and opens the menu WITHOUT any further advance.
        assert_eq(tm:current().attack, "sans_bonegap1")
        -- The first FIGHT swing (after bonegap1) is what advances to bluebone.
        tm:advanceOnFight()
        assert_eq(tm:current().attack, "sans_bluebone")
    end)

    it("advances the index on a FIGHT swing", function()
        local tm = TurnManager.new()
        tm:advance() -- intro
        tm:advance() -- index 2
        local before = tm:currentTurn()
        tm:advanceOnFight()
        assert_eq(tm:currentTurn(), before + 1)
    end)

    it("does NOT advance when no FIGHT swing occurs (heal/check spam)", function()
        local tm = TurnManager.new()
        tm:advance() -- intro
        tm:advance() -- index 2
        local idx = tm:currentTurn()
        -- Simulate many non-FIGHT turns: nothing calls advanceOnFight.
        for _ = 1, 50 do
            assert_eq(tm:currentTurn(), idx)        -- never moves
            assert_eq(tm:shouldAdvanceAfterAttack(), false)
        end
        -- The final attack is unreachable without ever FIGHTing.
        assert_eq(tm:current().attack, "sans_bonegap1")
        assert_eq(tm:isLastTurn(), false)
    end)

    it("reaches the final attack only by FIGHTing every turn", function()
        local tm = TurnManager.new()
        tm:advance() -- startBattle: intro
        -- intro finishes -> auto-advance once to the first real attack.
        if tm:shouldAdvanceAfterAttack() then tm:advance() end
        local guard = 0
        while not tm:isLastTurn() do
            guard = guard + 1
            assert_true(guard < 100, "progression loop guard")
            tm:advanceOnFight() -- FIGHT each round
        end
        assert_eq(tm:current().attack, "sans_final")
        assert_true(tm:current().event == "final")
    end)
end)
