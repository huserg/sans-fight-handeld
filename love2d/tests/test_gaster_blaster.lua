-- Gaster Blaster geometry against the original GasterBlast objects (Battle.xml).

love = love or {}
love.graphics = {
    newImage = function()
        return { setFilter = function() end, getDimensions = function() return 114, 88 end }
    end,
    newQuad = function() return {} end,
    push = function() end, pop = function() end,
    translate = function() end, rotate = function() end,
    setColor = function() end,
}
local sfx = {}
package.loaded["src.systems.audio"] = {
    playSfx = function(_, name, volume, pitch, tag)
        sfx[#sfx + 1] = { name = name, pitch = pitch, tag = tag }
    end,
}
package.loaded["src.core.assets_config"] = { sprites = {} }
package.loaded["src.entities.gaster_blaster"] = nil

local GasterBlaster = require("src.entities.gaster_blaster")

local function firingBlaster(angle)
    local b = GasterBlaster.new(189, 246, 189, 246, angle, 1)
    b.ang = b.endAng
    b.beamActive = true
    b.beamOpacity = 1
    b.baseSize = 70
    return b
end

describe("GasterBlaster beam", function()
    it("starts at the mouth and runs forward only (angle 0)", function()
        local b = firingBlaster(0)
        local mx = b:beamCenter()
        local beam = b:getBeamHitbox()
        assert_near(math.min(beam.x1, beam.x2), mx, 1e-6, "beam starts at the mouth")
        assert_true(math.max(beam.x1, beam.x2) > mx + 900, "beam runs forward")
    end)

    it("starts at the mouth for a blaster facing left (angle 180)", function()
        local b = firingBlaster(180)
        local mx = b:beamCenter()
        local beam = b:getBeamHitbox()
        assert_near(math.max(beam.x1, beam.x2), mx, 1e-6, "nothing behind the skull")
    end)
end)

describe("GasterBlaster entry", function()
    it("spawns at angle 90 and turns toward its end angle", function()
        local b = GasterBlaster.new(0, 0, 189, 246, 0, 1)
        assert_near(math.deg(b.ang), 90, 1e-9, "spawn angle")
        b:update(1 / 60)
        assert_near(math.deg(b.ang), 75, 0.01, "after one tick (1/6 of the gap)")
    end)

    it("faces its end angle at once when spawned on its target (Battle.xml GasterBlaster)", function()
        local b = GasterBlaster.new(189, 246, 189, 246, 180, 1)
        assert_near(math.deg(b.ang), 180, 1e-9, "spawn angle")
    end)

    it("truncates position and angle to integers like int(Param)", function()
        local b = GasterBlaster.new(10.7, 20.9, 100.6, 200.2, 45.8, 1)
        assert_eq(b.x .. "," .. b.y .. "," .. b.endX .. "," .. b.endY, "10,20,100,200")
        assert_near(math.deg(b.endAng), 45, 1e-9, "end angle")
    end)
end)

describe("GasterBlaster sounds (Battle.xml)", function()
    it("charges with a tagged GasterBlaster at rate 1.2", function()
        for k in pairs(sfx) do sfx[k] = nil end
        GasterBlaster.new(0, 0, 189, 246, 0, 1)
        assert_eq(sfx[1].name, "gasterBlaster")
        assert_eq(sfx[1].pitch, 1.2)
        assert_eq(sfx[1].tag, "GasterBlaster")
    end)

    it("fires GasterBlast and GasterBlast2 together at rate 1.2", function()
        local b = GasterBlaster.new(189, 246, 189, 246, 0, 1)
        for k in pairs(sfx) do sfx[k] = nil end
        for _ = 1, 600 do
            b:update(1 / 60)
            if b.beamActive then break end
        end
        assert_eq(#sfx, 2, "two blast layers")
        assert_eq(sfx[1].name .. "/" .. sfx[1].tag, "gasterBlast/GasterBlast")
        assert_eq(sfx[2].name .. "/" .. sfx[2].tag, "gasterBlast2/GasterBlast2")
        assert_eq(sfx[2].pitch, 1.2)
    end)

    it("calls onFire once when the beam fires", function()
        local b = GasterBlaster.new(189, 246, 189, 246, 0, 1)
        local fired = 0
        b.onFire = function() fired = fired + 1 end
        for _ = 1, 200 do b:update(1 / 60) end
        assert_eq(fired, 1)
    end)
end)

describe("GasterBlaster beam layers (GasterBlast1/2/3)", function()
    it("draws the beam plus two shorter, thinner layers behind the mouth", function()
        local rects = {}
        love.graphics.rectangle = function(_, x, y, w, h)
            rects[#rects + 1] = string.format("%g,%g,%g,%g", x, y, w, h)
        end
        local b = firingBlaster(0)
        b.beamScale = 1
        b.baseSize = 40
        b.beamTimer = 0
        b:drawBeam()
        assert_eq(table.concat(rects, " "), "0,-20,1000,40 -5,-16,5,32 -10,-10,10,20")
    end)
end)
