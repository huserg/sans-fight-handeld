-- Visual autopilot (dev-only, excluded from device/.love builds)
-- Drives the game without human input so the rendered output can be captured
-- for verification. Activated only when the SANS_AUTOPILOT env var is set, so
-- it is inert in normal play. Loaded at the end of love.load in main.lua.
--
-- Usage from love2d/:
--   SANS_AUTOPILOT=sans_bonegap2 love .
--   SANS_AUTOPILOT=sans_platforms1 SANS_AUTOPILOT_HOLD=right SANS_AUTOPILOT_JUMP=0.9 love .
-- Env:
--   SANS_AUTOPILOT          attack name (default sans_bonegap2)
--   SANS_AUTOPILOT_TIME     total seconds (default 12)
--   SANS_AUTOPILOT_INTERVAL screenshot interval seconds (default 0.75)
--   SANS_AUTOPILOT_HOLD     comma-separated keys held down (e.g. "right,up")
--   SANS_AUTOPILOT_JUMP     jump (z) pulse interval seconds, 0/unset = no jumps
--   SANS_AUTOPILOT_MENUKEYS comma-separated keys pressed cyclically (one every
--                           0.5s) while the battle is in the player_turn phase,
--                           to drive menu navigation; the z pulse is suppressed
--                           during player_turn when this is set
-- Screenshots land in the LOVE save dir: <save>/shots/<attack>_NN.png

local Game = require("src.core.game")
local Constants = require("src.core.constants")

local attack = os.getenv("SANS_AUTOPILOT") or "sans_bonegap2"
local mode = os.getenv("SANS_AUTOPILOT_MODE")   -- "normal"/"practice" play the full sequence
local totalTime = tonumber(os.getenv("SANS_AUTOPILOT_TIME")) or 12
local shotInterval = tonumber(os.getenv("SANS_AUTOPILOT_INTERVAL")) or 0.75
local jumpInterval = tonumber(os.getenv("SANS_AUTOPILOT_JUMP")) or 0
-- SANS_AUTOPILOT_HITATTEMPTS: start the fight at this FIGHT count (phase 2 menus, final).
local startHitAttempts = tonumber(os.getenv("SANS_AUTOPILOT_HITATTEMPTS"))

-- Scripted input: a held-key set the game polls through love.keyboard.isDown
local heldKeys = {}
for key in (os.getenv("SANS_AUTOPILOT_HOLD") or ""):gmatch("[^,]+") do
    heldKeys[key] = true
end

-- Scripted menu navigation (cyclic key list, only during player_turn)
local menuKeys = {}
for key in (os.getenv("SANS_AUTOPILOT_MENUKEYS") or ""):gmatch("[^,]+") do
    table.insert(menuKeys, key)
end
local menuKeyTimer = 0
local MENUKEY_PERIOD = 0.5
local MENUKEY_HOLD = 0.08

local origIsDown = love.keyboard.isDown
love.keyboard.isDown = function(...)
    for _, k in ipairs({ ... }) do
        if heldKeys[k] then return true end
    end
    return false
end

love.filesystem.createDirectory("shots")

local origUpdate = love.update

-- Fixed timestep so captures are reproducible regardless of host vsync
local FIXED_DT = 1 / 60
local JUMP_HOLD = tonumber(os.getenv("SANS_AUTOPILOT_JUMPHOLD")) or 0.08

local started = false
local elapsed = 0
local nextShot = 0
local shotIndex = 0

function love.update(_)
    local inPlayerTurn = Game.state == "battle"
        and Game.currentState and Game.currentState.phaseName == "player_turn"
    local menuScripted = #menuKeys > 0 and inPlayerTurn

    -- Pulse the jump key at the start of each jump interval (z down briefly,
    -- so the game sees a fresh justPressed each time)
    if jumpInterval > 0 and started and not menuScripted then
        local phase = elapsed % jumpInterval
        heldKeys["z"] = phase < JUMP_HOLD
    end

    -- Cycle through the scripted menu keys while the player menu is up:
    -- one key per 0.5s window, held for the first 0.08s of its window
    if menuScripted then
        heldKeys["z"] = false
        menuKeyTimer = menuKeyTimer + FIXED_DT
        local window = math.floor(menuKeyTimer / MENUKEY_PERIOD)
        local phase = menuKeyTimer - window * MENUKEY_PERIOD
        local key = menuKeys[(window % #menuKeys) + 1]
        for _, k in ipairs(menuKeys) do heldKeys[k] = false end
        heldKeys[key] = phase < MENUKEY_HOLD
    elseif #menuKeys > 0 then
        for _, k in ipairs(menuKeys) do
            if k ~= "z" then heldKeys[k] = false end
        end
    end

    if origUpdate then origUpdate(FIXED_DT) end

    -- Enter the battle once loading reaches the menu
    if not started and Game.state == "menu" then
        if mode == "normal" then
            Game.simulatorMode = Constants.MODE_NORMAL
        elseif mode == "practice" then
            Game.simulatorMode = Constants.MODE_PRACTICE
        else
            Game.simulatorMode = Constants.MODE_SINGLE
            Game.singleAttack = attack
        end
        Game:setState("battle")
        started = true
    end

    if not started then return end

    -- Keep the soul alive in sequence modes so the whole fight can be reviewed
    if mode and Game.state == "battle" then
        Game.hp = Game.maxHp
        local tm = Game.currentState and Game.currentState.turnManager
        if startHitAttempts and tm and tm.hitAttempts < startHitAttempts then
            tm.hitAttempts = startHitAttempts
        end
    end

    elapsed = elapsed + FIXED_DT
    if elapsed >= nextShot then
        shotIndex = shotIndex + 1
        love.graphics.captureScreenshot(
            string.format("shots/%s_%02d.png", attack, shotIndex))
        nextShot = nextShot + shotInterval
    end

    if elapsed >= totalTime then
        love.event.quit()
    end
end

if os.getenv("SANS_TRACE") then
    require("tools.tracer")
end
