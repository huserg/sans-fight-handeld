-- The visible zone frame is the original CombatZone 9-patch: white, 5px margins.
-- The CombatZoneBorder bars are invisible collision walls.

local calls = {}
local color = { 1, 1, 1 }
love = love or {}
love.graphics = {
    newImage = function()
        return { setFilter = function() end, getDimensions = function() return 16, 16 end }
    end,
    setColor = function(r, g, b) color = { r, g, b } end,
    rectangle = function(mode, x, y, w, h)
        calls[#calls + 1] = { mode = mode, x = x, y = y, w = w, h = h, color = color }
    end,
    draw = function() calls[#calls + 1] = { draw = true, color = color } end,
}
package.loaded["src.entities.combat_zone"] = nil
local CombatZone = require("src.entities.combat_zone")

describe("CombatZone frame", function()
    it("draws a white 5px frame and nothing red", function()
        local zone = CombatZone.new()
        zone:setSize(133, 251, 508, 391)
        calls = {}
        zone:draw()
        local frame = 0
        for _, c in ipairs(calls) do
            assert_true(not c.draw, "no sprite draw")
            if c.color[1] == 1 and c.color[2] == 1 and c.color[3] == 1 then
                frame = frame + 1
                assert_true(c.w == 5 or c.h == 5, "5px bars")
            end
        end
        assert_eq(frame, 4, "four white bars")
    end)
end)

describe("CombatZone visibility", function()
    it("stays hidden until its first resize (BattleScreen.xml initial-visibility)", function()
        local zone = CombatZone.new()
        calls = {}
        zone:draw()
        assert_eq(#calls, 0)
        zone:resize(239, 226, 404, 391, true)
        zone:draw()
        assert_true(#calls > 0)
    end)
end)
