-- SpriteFont line breaks: "\n" starts a new line one glyph height below (C2 SpriteFont).

local draws = {}
love = love or {}
local savedGraphics = love.graphics
love.graphics = {
    newImage = function()
        return { setFilter = function() end, getDimensions = function() return 256, 256 end }
    end,
    newQuad = function() return {} end,
    draw = function(_, _, x, y) draws[#draws + 1] = { x = x, y = y } end,
}
package.loaded["src.ui.fonts"] = nil
local Fonts = require("src.ui.fonts")
local SpriteFont = Fonts.SpriteFont

describe("SpriteFont line breaks", function()
    it("draws text after a newline at the start x, one line lower", function()
        local font = SpriteFont.new("x.png", 16, 20)
        font:setScale(1)
        draws = {}
        font:draw("ab\ncd", 10, 5, "left")
        assert_eq(#draws, 4, "newline is not drawn as a glyph")
        assert_eq(draws[3].x .. "," .. draws[3].y, "10,25")
    end)
end)

love.graphics = savedGraphics
