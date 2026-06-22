-- Tests for fight_script.lua: verifies speaker field and data integrity.

local script = require("src.data.fight_script")

describe("fight_script speaker field", function()

    it("every entry has a speaker field", function()
        for i, turn in ipairs(script) do
            assert_true(
                turn.speaker == "narrator" or turn.speaker == "sans",
                string.format("turn %d (%s) missing valid speaker", i, tostring(turn.attack))
            )
        end
    end)

    it("all current dialogue lines are narrator (no sans bubble lines in between-turn text)", function()
        for i, turn in ipairs(script) do
            if turn.dialogue and turn.dialogue ~= "" then
                assert_eq(
                    turn.speaker, "narrator",
                    string.format("turn %d (%s) expected narrator, got %s",
                        i, tostring(turn.attack), tostring(turn.speaker))
                )
            end
        end
    end)

    it("narrator lines all start with '* ' (BTS InfoText convention)", function()
        for i, turn in ipairs(script) do
            if turn.dialogue and turn.dialogue ~= "" then
                local starts_with_star = turn.dialogue:sub(1, 2) == "* "
                assert_true(
                    starts_with_star,
                    string.format("turn %d (%s) narrator line doesn't start with '* '",
                        i, tostring(turn.attack))
                )
            end
        end
    end)

    it("the script has the expected number of turns", function()
        assert_eq(#script, 25, "expected 25 turns in the fight script")
    end)

    it("spare_offer and final events are present", function()
        local spare, final
        for _, turn in ipairs(script) do
            if turn.event == "spare_offer" then spare = turn end
            if turn.event == "final"       then final = turn end
        end
        assert_true(spare ~= nil, "spare_offer event missing")
        assert_true(final ~= nil, "final event missing")
        assert_eq(spare.attack, "sans_spare")
        assert_eq(final.attack, "sans_final")
    end)

end)
