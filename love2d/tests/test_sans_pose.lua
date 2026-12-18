-- Sans composite pose against Battle.xml: SansLegs, SansTorso on its "Torso" point,
-- SansHead on the torso "Head" point, and the Idle / HeadBob / Tired offsets.
love = love or {}
love.graphics = {
    newImage = function()
        return { setFilter = function() end, getDimensions = function() return 64, 70 end }
    end,
    newQuad = function() return {} end,
}
package.loaded["src.entities.sans"] = nil
local Sans = require("src.entities.sans")

local function anchor(s)
    local x, y = s:headAnchor()
    return string.format("%.2f,%.2f", x, y)
end

describe("Sans pose", function()
    it("rests on legs and torso with hands in pockets", function()
        local s = Sans.new(320, 168)
        assert_true(s:isComposite())
        -- feet 224, legs 23px tall, torso 25px tall with Head at y 0.24 (all x2)
        assert_eq(anchor(s), "320.00,140.00")
    end)

    it("switches to the body sprite for an arm gesture and back on SansAnimation", function()
        local s = Sans.new(320, 168)
        s:setBody("HandDown")
        assert_eq(s:isComposite(), false)
        s:setAnimation("Idle")
        assert_true(s:isComposite())
    end)

    it("bobs the torso on Idle (sin(360T/1.2), sin(720T/1.2))", function()
        local s = Sans.new(320, 168)
        s:setAnimation("Idle")
        s:update(0.3)
        assert_eq(anchor(s), "321.00,140.00")
    end)

    it("bobs the head on HeadBob (sin(360T/1.1), sin(720T/1.1))", function()
        local s = Sans.new(320, 168)
        s:setAnimation("HeadBob")
        s:update(0.275)
        assert_eq(anchor(s), "321.00,140.00")
    end)

    it("holds still on an empty SansAnimation", function()
        local s = Sans.new(320, 168)
        s:setAnimation("")
        s:update(0.3)
        assert_eq(anchor(s), "320.00,140.00")
    end)

    it("stands 16px above the combat zone target top", function()
        local s = Sans.new(320, 168)
        s:standOn(251)
        assert_eq(s:feetY(), 235)
    end)
end)

describe("Sans repeat scroll", function()
    it("runs left from -900 px/s, speeding up 45 px/s each second (Battle.xml SansRepeat)", function()
        local s = Sans.new(320, 168)
        s:startScroll()
        s:update(0.1)
        assert_eq(s.x, 230)
        s:update(0.1)
        assert_true(math.abs(s.x - (230 - 904.5 * 0.1)) < 1e-9)
    end)

    it("wraps from -100 to 740 and stops in place on SansEndRepeat", function()
        local s = Sans.new(320, 168)
        s:startScroll()
        s:update(0.5)
        assert_eq(s.x, 740)
        s:stopScroll()
        s:update(0.5)
        assert_eq(s.x, 740)
    end)
    it("overlays the sweat level frame on the skull top (SansHead Sweat point)", function()
        local s = Sans.new(320, 168)
        assert_eq(s:sweatPlacement(), nil)
        s:setSweatLevel(2)
        local level, x, y = s:sweatPlacement()
        assert_eq(string.format("%d %.2f,%.2f", level, x, y), "2 288.00,80.00")
    end)

end)
