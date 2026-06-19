-- Direction-aware layout-edge culling tests for Bone.
-- BTS culls a bone only once it has fully cleared the layout boundary on the
-- exit side relative to its direction of travel (Battle.xml:4890-4953).
-- Bones spawned far off an entry edge must NOT be destroyed at spawn.

-- Stub love.graphics so Bone can be required without a display.
-- getDimensions must be on the image object (called at sprite-load time).
-- Always overwrite love.graphics — other suites set it without getDimensions.
love = love or {}
love.graphics = {
    newImage = function()
        return {
            setFilter    = function() end,
            getDimensions = function() return 24, 10 end,
        }
    end,
    newQuad    = function() return {} end,
    setColor   = function() end,
    draw       = function() end,
    setScissor = function() end,
}

-- AssetsConfig stub: only the bone sprite paths are needed.
package.loaded["src.core.assets_config"] = {
    sprites = {
        boneH = { path = "x" },
        boneV = { path = "x" },
    },
}

-- Force a fresh require of Bone (the stubs.install() used by other suites
-- replaces the module cache with FakeBone; unset that so we load the real entity).
package.loaded["src.entities.bone"] = nil

local Bone = require("src.entities.bone")

-- Layout dimensions matching the BTS canvas (and Constants.SCREEN_W/H).
local LW, LH = 640, 480

-- Helper: advance one tick at 60 fps.
local DT = 1 / 60

describe("Bone layout-edge culling", function()

    -- A bone far off the RIGHT edge moving LEFT (entering the layout):
    -- must survive at least one tick so it can slide in.
    it("bone entering from right (moving left) is NOT killed at spawn", function()
        -- x=900, half-width of a 24px bone = 12 -> right edge at 912, well past LW.
        -- But velocity is negative (moving left), so this bone is ENTERING.
        local bone = Bone.new(900, 240, 24, "horizontal", 0)
        bone:setVelocity(-200, 0)
        bone:update(DT)
        assert_eq(bone.dead, false,
            "bone entering from right should not be culled, dead=" .. tostring(bone.dead))
    end)

    -- A bone far off the LEFT edge moving RIGHT (entering from a repeat wall):
    -- x=-352 is where BoneVRepeat places the trailing column.
    it("bone entering from left (moving right) is NOT killed at spawn", function()
        local bone = Bone.new(-352, 240, 24, "vertical", 0)
        bone:setVelocity(200, 0)
        bone:update(DT)
        assert_eq(bone.dead, false,
            "bone entering from left should not be culled, dead=" .. tostring(bone.dead))
    end)

    -- A bone well past the RIGHT edge moving RIGHT (exiting): must be killed.
    -- Place it so its left edge (center - halfW) is already past LW=640.
    it("bone exiting right is killed once fully past x=640", function()
        -- length=24, halfW=12; center at 660 -> left edge at 648 > 640.
        local bone = Bone.new(660, 240, 24, "horizontal", 0)
        bone:setVelocity(200, 0)
        bone:update(DT)
        assert_eq(bone.dead, true,
            "bone exiting right should be culled, dead=" .. tostring(bone.dead))
    end)

    -- A bone moving right that starts just barely inside the layout
    -- must NOT be culled until it fully exits past x=640.
    it("bone moving right inside layout is NOT killed prematurely", function()
        -- center at 600, halfW=12 -> right edge at 612, left edge at 588 (inside layout).
        local bone = Bone.new(600, 240, 24, "horizontal", 0)
        bone:setVelocity(200, 0)
        bone:update(DT)
        assert_eq(bone.dead, false,
            "bone still inside layout should not be culled")
    end)

    -- A bone far off the BOTTOM edge moving UP (entering from below):
    it("bone entering from bottom (moving up) is NOT killed at spawn", function()
        local bone = Bone.new(320, 700, 24, "horizontal", 0)
        bone:setVelocity(0, -200)
        bone:update(DT)
        assert_eq(bone.dead, false,
            "bone entering from bottom should not be culled")
    end)

    -- A bone moving DOWN past the bottom layout edge must be killed.
    -- LH=480; length=24, halfH=12; center at 500 -> top edge at 488 > 480.
    it("bone exiting bottom is killed once fully past y=480", function()
        local bone = Bone.new(320, 500, 24, "horizontal", 0)
        bone:setVelocity(0, 200)
        bone:update(DT)
        assert_eq(bone.dead, true,
            "bone exiting bottom should be culled")
    end)

    -- A bone far off the TOP edge moving DOWN (entering):
    it("bone entering from top (moving down) is NOT killed at spawn", function()
        local bone = Bone.new(320, -300, 24, "horizontal", 0)
        bone:setVelocity(0, 200)
        bone:update(DT)
        assert_eq(bone.dead, false,
            "bone entering from top should not be culled")
    end)

    -- A bone moving UP past the top edge must be killed.
    -- Top layout edge is 0; center at -20, halfH=12 -> bottom edge at -8 < 0.
    it("bone exiting top is killed once fully past y=0", function()
        local bone = Bone.new(320, -20, 24, "horizontal", 0)
        bone:setVelocity(0, -200)
        bone:update(DT)
        assert_eq(bone.dead, true,
            "bone exiting top should be culled")
    end)
end)
