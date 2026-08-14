-- BoneStab tween behavior (BTS Battle.xml: rise Distance px at Distance*10
-- px/s from behind the border, stay, retract; Karma 6)

local Stubs = require("tests.stubs")
Stubs.install()

-- bone_stab loads its sprites at construction time; give it a fake renderer
local function fakeImage()
    return {
        getDimensions = function() return 12, 24 end,
        setFilter = function() end,
        setWrap = function() end,
    }
end
love.graphics = {
    newImage = fakeImage,
    newQuad = function() return {} end,
    draw = function() end,
    setColor = function() end,
}

local BoneStab = require("src.entities.bone_stab")

-- Intro combat zone: 239,226 - 404,391 (outer bounds)
local zone = {}
function zone:getBounds() return 239, 226, 404, 391 end

local function offscreenHitbox(stab)
    local x1 = stab:getHitbox()
    return x1 == -1000
end

describe("bone_stab", function()
    it("stays harmless and hidden during the warn phase", function()
        local stab = BoneStab.new(zone, 1, 54, 0.16666, 1)
        assert_eq(stab.phase, "warn", "initial phase")
        assert_true(offscreenHitbox(stab), "no hitbox while warning")
        stab:update(0.1)
        assert_eq(stab.phase, "warn", "still warning at 0.1s")
    end)

    it("rises Distance px above the floor at Distance*10 px/s", function()
        local stab = BoneStab.new(zone, 1, 54, 0.16666, 1)
        stab:update(0.16666)
        assert_eq(stab.phase, "rise", "rise starts when warn expires")
        stab:update(0.05)
        assert_near(stab.offset, 27, 0.01, "half emerged after 0.05s")
        stab:update(0.06)
        assert_eq(stab.phase, "stay", "fully out after 0.1s")
        assert_eq(stab.offset, 54, "offset capped at distance")
        local _, top = stab:getBodyRect()
        -- start top = 391-5 = 386 (inner floor), risen 54 -> 332
        assert_eq(top, 332, "wall top 54px above the inner floor")
    end)

    it("stays then retracts and dies", function()
        local stab = BoneStab.new(zone, 1, 54, 0.16666, 0.2)
        stab:update(0.16666)
        stab:update(0.12)                 -- fully risen (0.1s) + 0.02 into stay
        assert_eq(stab.phase, "stay", "staying")
        stab:update(0.2)
        assert_eq(stab.phase, "retract", "retracts when stay expires")
        stab:update(0.2)                  -- more than 0.1s retract
        assert_true(stab.dead, "dead once fully back in")
    end)

    it("deals KR 6 like the original", function()
        local stab = BoneStab.new(zone, 1, 54, 0.16666, 1)
        assert_eq(stab.karma, 6, "karma")
        assert_eq(stab.damage, 1, "damage")
    end)
end)
