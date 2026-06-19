-- Player heart blue-mode / slam movement tests.
-- These pin the faithful behaviour from the C2 Battle sheet "PlayerMovement":
-- a slam is just an initial velocity along gravity plus an impact flag; the
-- normal blue-mode physics (gravity + perpendicular input) keeps running, so
-- the player can still steer perpendicular while being slammed.

local Stubs = require("tests.stubs")
Stubs.install()

-- Minimal love.graphics so PlayerHeart can build its sprite.
love.graphics = {
    newImage = function()
        return { setFilter = function() end }
    end,
}

-- Controllable input stub.
local fakeInput = {
    mx = 0, my = 0,
    pressed = {},
    released = {},
}
function fakeInput:getMovement() return self.mx, self.my end
function fakeInput:justPressed(b) return self.pressed[b] == true end
function fakeInput:justReleased(b) return self.released[b] == true end
package.loaded["src.systems.input"] = fakeInput

-- AssetsConfig stub (only the playerHeart sprite block is read).
package.loaded["src.core.assets_config"] = {
    sprites = {
        playerHeart = { path = "x", originX = 8, originY = 8, width = 16, height = 16 },
    },
}

local Constants = require("src.core.constants")
local PlayerHeart = require("src.entities.player_heart")

-- A combat zone with fixed inner bounds for deterministic collisions.
local function makeZone(x1, y1, x2, y2)
    return {
        getCenter = function() return (x1 + x2) / 2, (y1 + y2) / 2 end,
        getInnerBounds = function() return x1, y1, x2, y2 end,
        getBounds = function() return x1, y1, x2, y2 end,
        clampPosition = function(_, x, y, m)
            m = m or 0
            if x < x1 + m then x = x1 + m elseif x > x2 - m then x = x2 - m end
            if y < y1 + m then y = y1 + m elseif y > y2 - m then y = y2 - m end
            return x, y
        end,
    }
end

local function newHeart()
    local heart = PlayerHeart.new(makeZone(100, 100, 300, 300))
    fakeInput.mx, fakeInput.my = 0, 0
    fakeInput.pressed, fakeInput.released = {}, {}
    return heart
end

describe("PlayerHeart slam movement", function()
    it("lets the player steer perpendicular while being slammed", function()
        local heart = newHeart()
        heart:setMode(Constants.HEARTMODE_BLUE)
        heart:setMaxFallSpeed(750)
        -- Slam downward from the centre, holding right.
        heart:slam(1)
        fakeInput.mx = 1
        local startX = heart.x

        -- A few small steps: the heart should fall AND drift right.
        for _ = 1, 3 do heart:update(1 / 60) end

        assert_true(heart.x > startX,
            "heart should move right while slamming, got dx=" .. (heart.x - startX))
    end)

    it("slams to the gravity wall and grounds there", function()
        local heart = newHeart()
        heart:setMode(Constants.HEARTMODE_BLUE)
        heart:setMaxFallSpeed(750)
        heart:slam(1) -- down
        for _ = 1, 60 do heart:update(1 / 60) end
        -- Inner bottom is 300, origin 8 -> grounded at y = 292.
        assert_eq(heart.grounded, true, "grounded after slam")
        assert_true(math.abs(heart.y - (300 - heart.originY)) < 1.0, "pinned at floor")
    end)

    it("still allows perpendicular movement after the slam pins the soul", function()
        local heart = newHeart()
        heart:setMode(Constants.HEARTMODE_BLUE)
        heart:setMaxFallSpeed(750)
        heart:slam(1)
        for _ = 1, 60 do heart:update(1 / 60) end -- settle on the floor
        local x0 = heart.x
        fakeInput.mx = -1
        for _ = 1, 5 do heart:update(1 / 60) end
        assert_true(heart.x < x0, "should slide left along the floor after landing")
    end)
end)
