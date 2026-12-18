-- 9-patch drawing as the original NinePatch plugin with Stretch edges and fill.

local draws = {}
love = love or {}
love.graphics = love.graphics or {}
love.graphics.newQuad = function(x, y, w, h) return { x = x, y = y, w = w, h = h } end
love.graphics.draw = function(_, q, x, y, r, sx, sy)
    draws[#draws + 1] = { q = q, x = x, y = y, sx = sx or 1, sy = sy or 1 }
end

local NinePatch = require("src.systems.nine_patch")
local image = { getDimensions = function() return 16, 7 end }

describe("NinePatch", function()
    it("keeps the margins unscaled and stretches the middle", function()
        local patch = NinePatch.new(image, 4, 4, 2, 2)
        draws = {}
        patch:draw(100, 50, 41, 7)
        local covered = {}
        for _, d in ipairs(draws) do
            local w = d.q.w * d.sx
            if d.q.x == 0 or d.q.x == 12 then assert_eq(d.sx, 1, "side margins unscaled") end
            if d.q.y == 0 then
                covered[#covered + 1] = string.format("%g-%g", d.x, d.x + w)
            end
        end
        assert_eq(table.concat(covered, " "), "100-104 104-137 137-141", "top row spans the width once")
        assert_eq(#draws, 9)
    end)
end)

describe("NinePatch shorter than its margins", function()
    it("overlaps the end caps like the original and skips the middle", function()
        local patch = NinePatch.new({ getDimensions = function() return 10, 24 end }, 0, 0, 6, 6)
        draws = {}
        patch:draw(0, 100, 10, 5)
        local ys = {}
        for _, d in ipairs(draws) do
            assert_true(d.sx > 0 and d.sy > 0, "no empty or mirrored piece")
            ys[#ys + 1] = d.y
        end
        assert_eq(table.concat(ys, ","), "100,99", "top cap at y, bottom cap at y+h-6")
    end)
end)

describe("NinePatch tiled", function()
    it("tiles the shaft between unscaled caps (BoneStabV: 12x24, caps 6, Tile)", function()
        local patch = NinePatch.new({ getDimensions = function() return 12, 24 end }, 0, 0, 6, 6, "tile")
        draws = {}
        patch:draw(0, 0, 12, 40)
        local pieces = {}
        for _, d in ipairs(draws) do
            assert_eq(d.sx .. "," .. d.sy, "1,1", "no scaling")
            pieces[#pieces + 1] = string.format("%g:%g+%g", d.y, d.q.y, d.q.h)
        end
        assert_eq(table.concat(pieces, " "), "0:0+6 6:6+12 18:6+12 30:6+4 34:18+6")
    end)
end)
