-- Screen shake as the original SansShake group (Battle.xml).

local ScreenShake = require("src.systems.screen_shake")

local function signs(list)
    local i = 0
    return function() i = i + 1; return list[i] end
end

describe("ScreenShake", function()
    it("steps every 1/30s, dropping intensity by one before offsetting", function()
        local s = ScreenShake.new(signs({ 1, 0, 0, 1 }))
        s:start(5)
        s:update(1 / 60)
        assert_eq(s.x .. "," .. s.y, "0,0", "first half step")
        s:update(1 / 60)
        assert_eq(s.x .. "," .. s.y, "4,-4", "intensity 4 after one step")
        s:update(1 / 60)
        s:update(1 / 60)
        assert_eq(s.x .. "," .. s.y, "-3,3")
    end)

    it("recentres once the intensity runs out", function()
        local s = ScreenShake.new(function() return 1 end)
        s:start(1)
        for _ = 1, 2 do s:update(1 / 60) end
        assert_eq(s.x .. "," .. s.y, "0,0", "intensity 0 offset")
        s:update(1 / 60)
        assert_eq(s.intensity, 0)
        assert_eq(s.x .. "," .. s.y, "0,0")
    end)

    it("a new shake restarts the timer", function()
        local s = ScreenShake.new(function() return 1 end)
        s:start(5)
        s:update(1 / 60)
        s:start(3)
        s:update(1 / 60)
        assert_eq(s.intensity, 3, "timer restarted")
    end)
end)
