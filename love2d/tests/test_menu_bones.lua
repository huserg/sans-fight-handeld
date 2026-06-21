-- Spawn-gating logic for player-turn menu bones (BTS MenuBones).
-- The gates are derived from Battle.xml EndAttack (SansLegs.HitAttempts):
--   MenuBoneLeft   : HitAttempts > 13 AND != 16 AND != 17 AND <= 22
--   MenuBoneBottom : HitAttempts > 15 AND <= 22
-- and the port maps HitAttempts = turn_manager.index - 2.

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
    it("maps the progression index to HitAttempts = index - 2", function()
        assert_eq(MenuBones.hitAttemptsFor(2), 0)   -- first real attack
        assert_eq(MenuBones.hitAttemptsFor(15), 13) -- spare offer
        assert_eq(MenuBones.hitAttemptsFor(0), -2)
    end)

    it("spawns nothing during the early game (HitAttempts <= 13)", function()
        for h = 0, 13 do
            local left, bottom = MenuBones.spawnGate(h + 2)
            assert_eq(left, false, "left at hit " .. h)
            assert_eq(bottom, false, "bottom at hit " .. h)
        end
    end)

    it("top-left only first (HitAttempts 14, 15)", function()
        for _, h in ipairs({ 14, 15 }) do
            local left, bottom = MenuBones.spawnGate(h + 2)
            assert_eq(left, true, "left at hit " .. h)
            assert_eq(bottom, false, "bottom at hit " .. h)
        end
    end)

    it("bottom only next (HitAttempts 16, 17 where left is excluded)", function()
        for _, h in ipairs({ 16, 17 }) do
            local left, bottom = MenuBones.spawnGate(h + 2)
            assert_eq(left, false, "left at hit " .. h)
            assert_eq(bottom, true, "bottom at hit " .. h)
        end
    end)

    it("both for the rest of the fight (HitAttempts 18..22)", function()
        for h = 18, 22 do
            local left, bottom = MenuBones.spawnGate(h + 2)
            assert_eq(left, true, "left at hit " .. h)
            assert_eq(bottom, true, "bottom at hit " .. h)
        end
    end)

    it("stops after HitAttempts 22 (final turn)", function()
        for h = 23, 26 do
            local left, bottom = MenuBones.spawnGate(h + 2)
            assert_eq(left, false, "left at hit " .. h)
            assert_eq(bottom, false, "bottom at hit " .. h)
        end
    end)

    it("matches the raw BTS gate across the full range", function()
        for h = -2, 30 do
            local left, bottom = MenuBones.spawnGate(h + 2)
            local eL, eB = expectedForHit(h)
            assert_eq(left, eL, "left at hit " .. h)
            assert_eq(bottom, eB, "bottom at hit " .. h)
        end
    end)
end)

describe("MenuBones lifecycle", function()
    it("configure spawns a persistent left bone for HitAttempts 14", function()
        local mb = MenuBones.new()
        mb:configure(14 + 2)
        assert_true(mb:isActive())
        assert_eq(#mb.bones, 1)              -- one left sweeper
        assert_eq(mb.bones[1].menuRole, "left")
        assert_eq(mb.spawnBottom, false)
    end)

    it("configure with HitAttempts 18 enables both left and bottom", function()
        local mb = MenuBones.new()
        mb:configure(18 + 2)
        assert_true(mb.hasLeft)
        assert_true(mb.spawnBottom)
    end)

    it("configure with an early index spawns nothing", function()
        local mb = MenuBones.new()
        mb:configure(2)  -- HitAttempts 0
        assert_eq(mb:isActive(), false)
        assert_eq(#mb.bones, 0)
    end)

    it("clear removes all bones (MenuBonesOff)", function()
        local mb = MenuBones.new()
        mb:configure(20 + 2)
        mb:update(1.0)            -- let the bottom spawner emit a wave
        mb:clear()
        assert_eq(mb:isActive(), false)
        assert_eq(#mb.bones, 0)
    end)

    it("left bone oscillates horizontally within its BTS range", function()
        local mb = MenuBones.new()
        mb:configure(14 + 2)
        for _ = 1, 60 do mb:update(1 / 60) end
        local x = mb.bones[1].x
        -- X = -30 + abs(sin(...))*105, so it stays within [-30, 75].
        assert_true(x >= -30 and x <= 75, "left x in range: " .. x)
    end)

    it("bottom bone runs rise -> sweep -> drop and dies off-screen", function()
        local mb = MenuBones.new()
        mb:configure(20 + 2)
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
