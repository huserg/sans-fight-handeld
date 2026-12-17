-- Sans head frames against the original SansHead animations (data.js):
-- 32x30 frames at (1 + 34*col, 1 + 32*row), hotspot bottom centre.

love = love or {}
love.graphics = love.graphics or {}
package.loaded["src.entities.sans"] = nil
local Sans = require("src.entities.sans")

describe("Sans head frames", function()
    it("maps each original head animation to its sheet cell", function()
        local s = Sans.new(320, 168)
        local cases = {
            Default = { 1, 1 }, LookLeft = { 35, 1 }, Wink = { 69, 1 },
            ClosedEyes = { 1, 33 }, NoEyes = { 35, 33 },
            Tired1 = { 35, 65 }, Tired2 = { 69, 65 },
        }
        for name, xy in pairs(cases) do
            s:setHead(name)
            local x, y, w, h = s:headRect()
            assert_eq(x .. "," .. y, xy[1] .. "," .. xy[2], name)
            assert_eq(w .. "x" .. h, "32x30", name .. " size")
        end
    end)

    it("flickers BlueEye between its two frames every tick", function()
        local s = Sans.new(320, 168)
        s:setHead("BlueEye")
        local seen = {}
        local realRandom = math.random
        local seq, i = { 0, 1, 1, 0 }, 0
        math.random = function() i = i + 1; return seq[i] end
        for _ = 1, 4 do
            s:update(1 / 60)
            local x, y = s:headRect()
            seen[#seen + 1] = x .. "," .. y
        end
        math.random = realRandom
        assert_eq(table.concat(seen, " "), "69,33 1,65 1,65 69,33")
    end)

    it("keeps the head frame on the Tired animation", function()
        local s = Sans.new(320, 168)
        s:setHead("Wink")
        s:setAnimation("Tired")
        local x, y = s:headRect()
        assert_eq(x .. "," .. y, "69,1")
    end)
end)
