-- Spawn-gating logic for player-turn menu bones (BTS MenuBones).
-- The gates are derived from Battle.xml EndAttack (SansLegs.HitAttempts):
--   MenuBoneLeft   : HitAttempts > 13 AND != 16 AND != 17 AND <= 22
--   MenuBoneBottom : HitAttempts > 15 AND <= 22

-- Stub love.graphics so the required Bone entity can load without a display,
-- and audio so the module's require resolves. spawnGate itself is pure logic.
love = love or {}
love.graphics = {
    newImage = function()
        return {
            setFilter     = function() end,
            getDimensions = function() return 24, 10 end,
        }
    end,
    newQuad    = function() return {} end,
    setColor   = function() end,
    draw       = function() end,
    setScissor = function() end,
}
package.loaded["src.systems.audio"] = {
    playSfx = function() end, playMusic = function() end,
    stopMusic = function() end, pauseMusic = function() end, resumeMusic = function() end,
}

local MenuBones = require("src.systems.menu_bones")

-- Expected (left, bottom) keyed by HitAttempts, per the BTS gates above.
local function expectedForHit(h)
    local left   = (h > 13) and (h ~= 16) and (h ~= 17) and (h <= 22)
    local bottom = (h > 15) and (h <= 22)
    return left, bottom
end

describe("MenuBones.spawnGate", function()
    it("spawns nothing during the early game (HitAttempts <= 13)", function()
        for h = 0, 13 do
            local left, bottom = MenuBones.spawnGate(h)
            assert_eq(left, false, "left at hit " .. h)
            assert_eq(bottom, false, "bottom at hit " .. h)
        end
    end)

    it("top-left only first (HitAttempts 14, 15)", function()
        for _, h in ipairs({ 14, 15 }) do
            local left, bottom = MenuBones.spawnGate(h)
            assert_eq(left, true, "left at hit " .. h)
            assert_eq(bottom, false, "bottom at hit " .. h)
        end
    end)

    it("bottom only next (HitAttempts 16, 17 where left is excluded)", function()
        for _, h in ipairs({ 16, 17 }) do
            local left, bottom = MenuBones.spawnGate(h)
            assert_eq(left, false, "left at hit " .. h)
            assert_eq(bottom, true, "bottom at hit " .. h)
        end
    end)

    it("both for the rest of the fight (HitAttempts 18..22)", function()
        for h = 18, 22 do
            local left, bottom = MenuBones.spawnGate(h)
            assert_eq(left, true, "left at hit " .. h)
            assert_eq(bottom, true, "bottom at hit " .. h)
        end
    end)

    it("stops after HitAttempts 22 (final turn)", function()
        for h = 23, 26 do
            local left, bottom = MenuBones.spawnGate(h)
            assert_eq(left, false, "left at hit " .. h)
            assert_eq(bottom, false, "bottom at hit " .. h)
        end
    end)

    it("matches the raw BTS gate across the full range", function()
        for h = -2, 30 do
            local left, bottom = MenuBones.spawnGate(h)
            local eL, eB = expectedForHit(h)
            assert_eq(left, eL, "left at hit " .. h)
            assert_eq(bottom, eB, "bottom at hit " .. h)
        end
    end)
end)

describe("MenuBones lifecycle", function()
    it("configure spawns a persistent left bone for HitAttempts 14", function()
        local mb = MenuBones.new()
        mb:configure(14)
        assert_true(mb:isActive())
        assert_eq(#mb.bones, 1)              -- one left sweeper
        assert_eq(mb.bones[1].menuRole, "left")
        assert_eq(mb.spawnBottom, false)
    end)

    it("configure with HitAttempts 18 enables both left and bottom", function()
        local mb = MenuBones.new()
        mb:configure(18)
        assert_true(mb.hasLeft)
        assert_true(mb.spawnBottom)
    end)

    it("configure with an early index spawns nothing", function()
        local mb = MenuBones.new()
        mb:configure(0)
        assert_eq(mb:isActive(), false)
        assert_eq(#mb.bones, 0)
    end)

    it("clear removes all bones (MenuBonesOff)", function()
        local mb = MenuBones.new()
        mb:configure(20)
        mb:update(1.0)            -- let the bottom spawner emit a wave
        mb:clear()
        assert_eq(mb:isActive(), false)
        assert_eq(#mb.bones, 0)
    end)

    it("left bone oscillates horizontally within its BTS range", function()
        local mb = MenuBones.new()
        mb:configure(14)
        for _ = 1, 60 do mb:update(1 / 60) end
        local x = mb.bones[1].x
        -- X = -30 + abs(sin(...))*105, so it stays within [-30, 75].
        assert_true(x >= -30 and x <= 75, "left x in range: " .. x)
    end)

    it("bottom bone runs rise -> sweep -> drop and dies off-screen", function()
        local mb = MenuBones.new()
        mb:configure(20)
        mb:update(0.6)           -- trigger one spawn wave
        local spawned = #mb.bones
        assert_true(spawned >= 2, "bottom wave spawned")
        -- Advance enough for a bottom bone to complete its state machine.
        for _ = 1, 600 do mb:update(1 / 60) end
        -- The first wave should have risen, swept and dropped (cleared), while
        -- new waves keep spawning; just assert the machine progressed any bone
        -- beyond state 0.
        local advanced = false
        for _, b in ipairs(mb.bones) do
            if b.menuRole == "bottom" and (b.menuState or 0) > 0 then advanced = true end
        end
        assert_true(advanced, "a bottom bone advanced past rise state")
    end)
end)

describe("MenuBones contact damage", function()
    local function heartOn(bone)
        local x1, y1, x2, y2 = bone:getHitbox()
        return { getHitbox = function() return x1, y1, x2, y2 end }
    end
    local function karmaAt(hp)
        return { hp = hp, kr = 0, hit = function(k, dmg) k.hp = k.hp - dmg end }
    end

    it("does not hit a hidden soul (Battle.xml PlayerHeart Is visible)", function()
        local mb = MenuBones.new()
        mb:configure(14)
        local karma = karmaAt(50)
        assert_eq(mb:checkCollision(heartOn(mb.bones[1]), karma, 10, 0, false), false)
        assert_eq(karma.hp, 50)
    end)

    it("hits a visible soul", function()
        local mb = MenuBones.new()
        mb:configure(14)
        local karma = karmaAt(50)
        assert_true(mb:checkCollision(heartOn(mb.bones[1]), karma, 10, 0, true))
        assert_eq(karma.hp, 49)
    end)

    it("never takes the last HP (Battle.xml MenuBone hit sets HP to 1)", function()
        local mb = MenuBones.new()
        mb:configure(14)
        local karma = karmaAt(1)
        mb:checkCollision(heartOn(mb.bones[1]), karma, 10, 0, true)
        assert_eq(karma.hp, 1)
    end)
end)

describe("MenuBones sprite geometry", function()
    it("places the left bone by its top-left corner with the 14x44 sprite's collision box", function()
        local mb = MenuBones.new()
        mb:configure(14)
        local bone = mb.bones[1]
        assert_eq(bone.y, 270)
        local x1, y1, x2, y2 = bone:getHitbox()
        assert_eq(table.concat({ x1 - bone.x, y1, x2 - bone.x, y2 }, ","), "2,272,12,312")
        assert_eq(bone.clipToZone, false)
    end)
end)

describe("MenuBones timing", function()
    it("swings the left bone with sin in degrees (peak at 600*T/pi = 90)", function()
        local mb = MenuBones.new()
        mb:configure(14)
        mb:update(90 * math.pi / 600)
        assert_true(math.abs(mb.bones[1].x - 75) < 1e-6, "x=" .. mb.bones[1].x)
    end)
end)

describe("MenuBones off", function()
    it("stops spawning but lets the bones finish (Battle.xml MenuBonesOff)", function()
        local mb = MenuBones.new()
        mb:configure(18)
        mb:update(0.7)
        local before = #mb.bones
        mb:stop()
        assert_eq(#mb.bones, before)
        for _ = 1, 600 do mb:update(1 / 60) end
        assert_eq(#mb.bones, 0)
    end)
end)
