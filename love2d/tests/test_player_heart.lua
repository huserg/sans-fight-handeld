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

describe("PlayerHeart blue-mode jump key (BTS HeartJump)", function()
    -- Helper: ground the heart against a wall for a given gravity direction.
    -- Runs enough frames so gravity pulls the soul into the wall and grounded=true.
    local function groundHeart(heart, gravDir)
        heart:setGravityDirection(gravDir)
        for _ = 1, 120 do heart:update(1 / 60) end
        assert_true(heart.grounded, "precondition: heart must be grounded before jump test (gravity=" .. gravDir .. ")")
    end

    it("gravity UP: pressing 'up' does NOT launch; pressing 'down' (opposite) DOES", function()
        -- Gravity up -> soul falls toward top wall -> grounded at top.
        -- The gravity unit vector is {0,-1}, so the jump impulse (- gy * JUMP_STRENGTH)
        -- pushes vy positive (downward, away from the top wall).
        local heart = newHeart()
        heart:setMode(Constants.HEARTMODE_BLUE)
        groundHeart(heart, "up")

        -- Wrong key: 'up' must not trigger a jump (vy stays at 0 while grounded).
        fakeInput.pressed = { up = true }
        heart:update(1 / 60)
        fakeInput.pressed = {}
        assert_true(heart.vy >= 0,
            "pressing 'up' with gravity 'up' must NOT launch (vy should be >= 0, got " .. heart.vy .. ")")

        -- Re-ground the soul after the spurious update.
        for _ = 1, 30 do heart:update(1 / 60) end
        assert_true(heart.grounded, "precondition: must re-ground before testing correct key")

        -- Correct key: 'down' (opposite of 'up' gravity) must launch the soul away from
        -- the top wall. With gy=-1, the impulse is vy += 180, so vy > 0 after the jump.
        fakeInput.pressed = { down = true }
        heart:update(1 / 60)
        fakeInput.pressed = {}
        assert_true(heart.vy > 0,
            "pressing 'down' with gravity 'up' must launch the soul away from top wall (vy > 0, got " .. heart.vy .. ")")
    end)

    it("gravity RIGHT: pressing 'up' does NOT launch; pressing 'left' (opposite) DOES", function()
        -- Gravity right -> soul falls toward right wall -> grounded at right.
        local heart = newHeart()
        heart:setMode(Constants.HEARTMODE_BLUE)
        groundHeart(heart, "right")

        -- Wrong key: 'up' should not affect the jump axis (vx unchanged, soul stays grounded).
        fakeInput.pressed = { up = true }
        heart:update(1 / 60)
        fakeInput.pressed = {}
        assert_true(heart.vx >= 0,
            "pressing 'up' with gravity 'right' must NOT launch along x (vx should be >= 0, got " .. heart.vx .. ")")

        -- Re-ground.
        for _ = 1, 30 do heart:update(1 / 60) end
        assert_true(heart.grounded, "precondition: must re-ground before testing correct key")

        -- Correct key: 'left' (opposite of 'right' gravity) should launch (vx < 0 = away from right wall).
        fakeInput.pressed = { left = true }
        heart:update(1 / 60)
        fakeInput.pressed = {}
        assert_true(heart.vx < 0,
            "pressing 'left' with gravity 'right' must launch the soul (vx < 0, got " .. heart.vx .. ")")
    end)
end)

describe("PlayerHeart contact hitbox (BTS PlayerHitbox)", function()
    it("is the original 4x4 box centred on the soul", function()
        local heart = newHeart()
        local x1, y1, x2, y2 = heart:getHitbox()
        assert_eq(x2 - x1, 4, "width")
        assert_eq(y2 - y1, 4, "height")
        assert_eq((x1 + x2) / 2, heart.x, "centred x")
    end)
end)

describe("PlayerHeart jump start tick", function()
    it("leaves the floor at the full jump speed: no gravity on the jump tick", function()
        local heart = newHeart()
        heart:setMode(Constants.HEARTMODE_BLUE)
        for _ = 1, 120 do heart:update(1 / 60) end
        assert_true(heart.grounded, "precondition: grounded")
        fakeInput.pressed = { up = true }
        heart:update(1 / 60)
        fakeInput.pressed = {}
        assert_eq(heart.vy, -180, "first airborne tick speed")
    end)
end)

describe("PlayerHeart slam impact (BTS horizontal/vertical step)", function()
    it("reports a wall impact at 330 px/s or more", function()
        local heart = newHeart()
        heart:setMode(Constants.HEARTMODE_BLUE)
        heart:setMaxFallSpeed(750)
        heart:slam(1)
        local impact
        for _ = 1, 60 do
            heart:update(1 / 60)
            impact = impact or heart:takeSlamImpact()
        end
        assert_true(impact and impact >= 330, "impact speed reported")
        assert_eq(heart:takeSlamImpact(), nil, "reported once")
    end)

    it("reports nothing for a slow slam", function()
        local heart = newHeart()
        heart:setMode(Constants.HEARTMODE_BLUE)
        heart:setMaxFallSpeed(100)
        heart.y = 285
        heart:slam(1)
        local impact
        for _ = 1, 60 do
            heart:update(1 / 60)
            impact = impact or heart:takeSlamImpact()
        end
        assert_eq(impact, nil)
    end)
end)

describe("PlayerHeart HeartMode", function()
    it("switching mode resets gravity to down (Battle.xml HeartMode sets angle 90)", function()
        local heart = newHeart()
        heart:setMode(Constants.HEARTMODE_BLUE)
        heart:slam(0)
        heart:setMode(Constants.HEARTMODE_RED)
        heart:setMode(Constants.HEARTMODE_BLUE)
        assert_eq(heart.gravityDirection, "down")
    end)
end)
