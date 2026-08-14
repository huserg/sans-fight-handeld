local DamageNumber = require("src.ui.damage_number")

describe("DamageNumber", function()
    it("MISS stays put (static grey) and dies after its 1s timeout", function()
        local n = DamageNumber.new("MISS", 272, 76)
        assert_true(not n.dead)
        local y0 = n.y
        n:update(0.1)
        assert_eq(n.y, y0, "static like the original MISS")
        n:update(1.0)
        assert_true(n.dead, "gone after ~1s")
    end)

    it("hit numbers rise over time", function()
        local n = DamageNumber.new("9999", 320, 128)
        local y0 = n.y
        n:update(0.1)
        assert_true(n.y < y0, "rises")
    end)

    it("keeps its text and MISS flag, and survives entity clears", function()
        local n = DamageNumber.new("MISS", 0, 0)
        assert_eq(n.text, "MISS")
        assert_true(n.isMiss)
        assert_true(n.persistent)
        local hit = DamageNumber.new("9", 0, 0)
        assert_true(not hit.isMiss)
    end)
end)
