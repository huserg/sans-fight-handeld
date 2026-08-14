-- Player-turn phase.
-- Shows the battle menu (FIGHT/ACT/ITEM/MERCY) with the soul as the menu
-- cursor, the in-box flavor text, the sub-menu grids and the FIGHT target
-- board, then hands control back to the battle once the player has chosen.
-- Layout and mechanics mirror the original (Event sheets/Battle.xml MenuState
-- machine); ALL mutable state is (re-)initialised in enter() so the singleton
-- is safe to re-enter each turn.

local Constants    = require("src.core.constants")
local Input        = require("src.systems.input")
local Audio        = require("src.systems.audio")
local BattleMenu   = require("src.ui.battle_menu")
local BoxText      = require("src.ui.box_text")
local DamageNumber = require("src.ui.damage_number")
local Fonts        = require("src.ui.fonts")
local MenuBones    = require("src.systems.menu_bones")

-- Soul-as-cursor positions. In BTS the PlayerHeart snaps to the selected
-- button's "Heart" image point (0.145x110, 0.5x42 -> +16/+21), and in
-- sub-menus to MenuItem.X+8, MenuItem.Y+12 (Battle.xml:2672-2749).
local BUTTON_X       = { 32, 184, 344, 496 }
local BUTTONS_Y      = 432
local SOUL_BUTTON_DX = 16
local SOUL_BUTTON_DY = 21
local SOUL_ITEM_DX   = 8
local SOUL_ITEM_DY   = 12

-- Sub-menu grid (Battle.xml CreateMenuItem calls): 2 columns x 2 rows.
local GRID_X0, GRID_DX = 64, 256
local GRID_Y0, GRID_DY = 272, 32
local PAGE_LABEL_X, PAGE_LABEL_Y = 384, 336

-- Wide zone bounds matching the dialogue-box area (same as C2 original).
local WIDE_X1, WIDE_Y1, WIDE_X2, WIDE_Y2 = 33, 251, 608, 391

-- FIGHT target board (Battle.xml MenuFightEnemy): Target 548x117 centered at
-- (320,320); TargetChoice 14x128 sweeps once at 360 px/s from a random side.
local TARGET_CX, TARGET_CY = 320, 320
local CHOICE_SPEED = 360

-- Strike slash above Sans: (SansLegs.X, SansLegs.Y - 96) at scale 1.5, 6
-- frames at 10 fps (Battle.xml swing block + caproj Strike animation).
local STRIKE_X, STRIKE_Y = 320, 128
local STRIKE_FPS   = 10
local STRIKE_SCALE = 1.5
-- Per-frame hotspots from the caproj Strike animation (normalized, may fall
-- outside the frame): they pivot the growing slash around a fixed point.
local STRIKE_HOTSPOTS = {
    { -1, 5.66667 }, { -0.5, 1.36364 }, { 0, 0.428571 },
    { 0, 0.15625 }, { 0, -0.75 }, { -0.142857, -4 },
}

-- MISS text: static grey DamageFont. Auto-miss (bar not stopped): (272,76),
-- 1s timeout (Battle.xml:1965-1996). Dodged swing: (272,50), 1.5s timeout,
-- spawned 0.6s after Sans finishes sliding aside (Battle.xml:7311-7360).
local MISS_X, MISS_Y = 272, 76
local DODGE_MISS_X, DODGE_MISS_Y = 272, 50

-- Swing timeline, matching the BTS DodgeState machine: Sans slides out over
-- 0.4s, the MISS appears 0.6s later, and the attack starts once he has held
-- 1.1s and slid back 0.4s.
local SWING_MISS_DELAY = 1.0
local SWING_TOTAL_TIME = 1.9

-- Delay after the final connecting hit before the victory transition.
local FINAL_HIT_DELAY = 0.6

local PlayerTurn = {}

-- ---------------------------------------------------------------------------
-- Lifecycle
-- ---------------------------------------------------------------------------

function PlayerTurn:enter(battle)
    -- Widen the combat zone instantly.
    battle.combatZone:setSize(WIDE_X1, WIDE_Y1, WIDE_X2, WIDE_Y2)

    -- Menu bones (BTS MenuBones): spawn per the H1 progression index.
    self.menuBones = self.menuBones or MenuBones.new()
    local index = battle.turnManager and battle.turnManager:currentTurn() or 0
    self.menuBones:configure(index)

    -- The soul is always the menu cursor during the player turn (BTS
    -- MenuState positioning); it is hidden only while the target board is up.
    -- The menu cursor is the red soul (attacks re-set their mode via CSV).
    battle.hideHeart = false
    if battle.playerHeart then
        battle.playerHeart:setMode(Constants.HEARTMODE_RED)
    end

    -- Clear any leftover in-attack Sans flavor text so it can't bleed into the menu.
    -- Exception: on the finishing (asleep) turn, keep Sans's "huff... puff..." line
    -- visible through the menu, matching BTS (Battle.xml:1414-1417).
    if not battle.sansAsleep then
        battle.sansText = nil
        if battle.sansBubble then battle.sansBubble:hide() end
    end

    -- Fresh menu each turn so cursor always starts at FIGHT.
    -- Pass the battle-level items table so the inventory persists across turns.
    self.menu = BattleMenu.new(battle.items)
    self:syncButtonHighlight(battle)

    -- In-box flavor text for the upcoming turn (BTS MenuBattle InfoText),
    -- typed out while the menu is navigated at root level.
    self.boxText = BoxText.new()
    local nextTurn = battle.turnManager and battle.turnManager:peekNext()
    self.flavorLine = (nextTurn and nextTurn.speaker == "narrator" and nextTurn.dialogue) or ""
    if self.flavorLine ~= "" then
        self.boxText:show(self.flavorLine)
    end

    -- Target-board state.
    self.targetActive   = false
    self.choiceX        = 0
    self.choiceDir      = 1
    self.choiceBlink    = false
    self.choiceBlinkT   = 0
    self.swingClock     = 0
    self.swingEndTime   = 0
    self.missSpawned    = false
    self.swingDone      = false
    self.isFinalHit     = false

    -- Strike animation state.
    self.strikeTimer = -1   -- < 0 means inactive

    self:loadSprites()
end

function PlayerTurn:loadSprites()
    if not self.targetSprite then
        self.targetSprite = love.graphics.newImage("assets/sprites/target-sheet0.png")
        self.targetSprite:setFilter("nearest", "nearest")
    end
    if not self.choiceQuads then
        local img = love.graphics.newImage("assets/sprites/targetchoice-sheet0.png")
        img:setFilter("nearest", "nearest")
        local iw, ih = img:getDimensions()
        self.choiceSprite = img
        -- Two 14x128 frames at (1,1) and (17,1); frame 2 is the flash.
        self.choiceQuads = {
            love.graphics.newQuad(1, 1, 14, 128, iw, ih),
            love.graphics.newQuad(17, 1, 14, 128, iw, ih),
        }
    end
    if not self.strikeFrames then
        self.strikeFrames = {}
        for i = 0, 5 do
            local img = love.graphics.newImage(string.format("assets/sprites/strike/%03d.png", i))
            img:setFilter("nearest", "nearest")
            self.strikeFrames[i + 1] = img
        end
    end
end

-- Default combat zone bounds: the original menu box (33,251,608,391). Attacks
-- resize from here via their own CSV commands; an attack that skips its resize
-- plays in this box, as in the original.
local DEFAULT_X1, DEFAULT_Y1, DEFAULT_X2, DEFAULT_Y2 = 33, 251, 608, 391

function PlayerTurn:exit(battle)
    battle.hideHeart = false
    battle.combatZone:setSize(DEFAULT_X1, DEFAULT_Y1, DEFAULT_X2, DEFAULT_Y2)
    -- BTS MenuState 0: buttons revert to Default and menu bones clear when the
    -- turn ends / an attack starts (Battle.xml:2657-2671, MenuBonesOff).
    if battle.battleUI.setSelectedButton then
        battle.battleUI:setSelectedButton(nil)
    end
    if self.menuBones then self.menuBones:clear() end
end

-- ---------------------------------------------------------------------------
-- Soul cursor
-- ---------------------------------------------------------------------------

-- Grid cell top-left for a sub-menu entry index (1-based within the page).
local function gridCell(i0)
    return GRID_X0 + (i0 % 2) * GRID_DX, GRID_Y0 + math.floor(i0 / 2) * GRID_DY
end

-- Snap the soul to the current cursor position (button or sub-menu entry).
function PlayerTurn:positionSoul(battle)
    if not battle.playerHeart then return end
    if self.menu.level == "root" then
        local bx = BUTTON_X[self.menu.selected]
        battle.playerHeart:teleport(bx + SOUL_BUTTON_DX, BUTTONS_Y + SOUL_BUTTON_DY)
    else
        local i0 = (self.menu.subCursor - 1) % BattleMenu.ITEMS_PER_PAGE
        local gx, gy = gridCell(i0)
        battle.playerHeart:teleport(gx + SOUL_ITEM_DX, gy + SOUL_ITEM_DY)
    end
end

-- Sync the battleUI button highlight and the soul cursor.
function PlayerTurn:syncButtonHighlight(battle)
    if battle.battleUI.setSelectedButton then
        battle.battleUI:setSelectedButton(self.menu.selected)
    end
    self:positionSoul(battle)
end

-- ---------------------------------------------------------------------------
-- Input handling
-- ---------------------------------------------------------------------------

function PlayerTurn:keypressed(key, battle)
    -- Navigation and confirm are handled via the Input singleton in update().
end

-- ---------------------------------------------------------------------------
-- Update
-- ---------------------------------------------------------------------------

function PlayerTurn:update(dt, battle)
    -- Update combat zone animation (if any) and Sans idle.
    battle.combatZone:update(dt)
    battle.sans:update(dt)

    -- Menu bones: update geometry and apply contact damage to the soul cursor.
    -- Runs every frame the menu is up, matching BTS where the menu bones
    -- persist until StartAttack/MenuBonesOff.
    if self.menuBones and self.menuBones:isActive() then
        self.menuBones:update(dt)
        battle.battleClock = (battle.battleClock or 0) + dt
        battle.karma.hp = battle.game.hp
        local hit = self.menuBones:checkCollision(
            battle.playerHeart, battle.karma,
            battle.battleClock, battle.lastDamageTime or -1)
        if hit then battle.lastDamageTime = battle.battleClock end
        battle.karma:update(dt)
        battle.game.hp = battle.karma.hp
        battle.playerHeart.karma = battle.karma.kr
        battle:checkGameOver()
    end

    -- In-box flavor text typewriter.
    self.boxText:update(dt)

    -- Strike animation clock.
    if self.strikeTimer >= 0 then
        self.strikeTimer = self.strikeTimer + dt
        if self.strikeTimer >= 6 / STRIKE_FPS then
            self.strikeTimer = -1
        end
    end

    -- TargetChoice blink after a swing (2 frames: 3/30s on, 2/30s off).
    if self.choiceBlink then
        self.choiceBlinkT = self.choiceBlinkT + dt
    end

    -- Post-swing timeline: the dodge MISS appears mid-dodge, then the next
    -- attack (or the victory) starts once Sans has slid back.
    if self.swingDone then
        self.swingClock = self.swingClock + dt
        if not self.isFinalHit and not self.missSpawned
        and self.swingClock >= SWING_MISS_DELAY then
            self.missSpawned = true
            battle:addEntity(DamageNumber.new("MISS", DODGE_MISS_X, DODGE_MISS_Y, 1.5))
        end
        if self.swingClock >= self.swingEndTime then
            self.swingDone = false
            if self.isFinalHit then
                self.isFinalHit = false
                battle:triggerVictory()
            else
                battle:onPlayerActionDone()
            end
        end
        return
    end

    -- Target board sweep (single pass at 360 px/s; missing the window wastes
    -- the turn: auto-MISS and the attack starts, without advancing progression).
    if self.targetActive then
        local x1, _, x2, _ = battle.combatZone:getBounds()
        self.choiceX = self.choiceX + self.choiceDir * CHOICE_SPEED * dt

        if (self.choiceDir > 0 and self.choiceX > x2)
        or (self.choiceDir < 0 and self.choiceX < x1) then
            self.targetActive = false
            battle:addEntity(DamageNumber.new("MISS", MISS_X, MISS_Y))
            battle:onPlayerActionDone()
            return
        end

        if Input:justPressed("confirm") then
            self:doSwing(battle)
        end
        return
    end

    -- Menu navigation.
    if Input:justPressed("left") then
        self.menu:move(-1)
        self:syncButtonHighlight(battle)
        Audio:playSfx("menuCursor")
    elseif Input:justPressed("right") then
        self.menu:move(1)
        self:syncButtonHighlight(battle)
        Audio:playSfx("menuCursor")
    elseif self.menu.level == "item" and Input:justPressed("up") then
        self.menu:move(-2)
        self:positionSoul(battle)
        Audio:playSfx("menuCursor")
    elseif self.menu.level == "item" and Input:justPressed("down") then
        self.menu:move(2)
        self:positionSoul(battle)
        Audio:playSfx("menuCursor")
    elseif Input:justPressed("confirm") then
        local prevLevel = self.menu.level
        local action = self.menu:confirm()
        if action then
            self:dispatchAction(action, battle)
        elseif self.menu.level ~= prevLevel then
            -- Opened a sub-menu; the flavor text is destroyed like the BTS
            -- InfoText when the menu descends (Destroy DefaultFont).
            self.boxText:hide()
            self:positionSoul(battle)
            Audio:playSfx("menuSelect")
        end
    elseif Input:justPressed("cancel") then
        if self.menu.level ~= "root" then
            self.menu:cancel()
            self:positionSoul(battle)
            -- Back at root the flavor text is recreated (typewriter restarts).
            if self.menu.level == "root" and self.flavorLine ~= "" then
                self.boxText:show(self.flavorLine)
            end
            Audio:playSfx("menuCursor")
        end
    end
end

-- Dispatch a confirmed leaf action.
function PlayerTurn:dispatchAction(action, battle)
    if action.kind == "fight_start" then
        -- Enemy chosen: bring up the target board. The heart is hidden while
        -- it is up (BTS MenuFightEnemy sets PlayerHeart invisible).
        self.targetActive = true
        self.boxText:hide()
        battle.hideHeart = true

        local x1, _, x2, _ = battle.combatZone:getBounds()
        if love.math.random(0, 1) == 0 then
            self.choiceX, self.choiceDir = x1, 1
        else
            self.choiceX, self.choiceDir = x2, -1
        end
        self.choiceBlink = false
        Audio:playSfx("menuSelect")

    elseif action.kind == "spare" then
        -- BTS MenuSpare: no message; sparing wastes the turn and the attack
        -- starts. At the spare-offer moment it triggers the dunked ending.
        if self:isSpareMoment(battle) then
            battle.pendingEnding = "dunked"
        end
        battle:onPlayerActionDone()

    else
        -- act_check, item: hand off to action_resolve (interactive box text).
        battle.pendingAction = action
        battle:setPhase("action_resolve")
    end
end

-- Return true when the current fight turn is the spare-offer turn.
function PlayerTurn:isSpareMoment(battle)
    if not battle.turnManager then return false end
    local turn = battle.turnManager:current()
    return turn ~= nil and turn.event == "spare_offer"
end

-- Return true when Sans is asleep (sans_final has already played), meaning
-- the next FIGHT swing connects and triggers victory.
local function isFinalTurn(battle)
    return battle.sansAsleep == true
end

-- Called when confirm is pressed while the target board is active.
function PlayerTurn:doSwing(battle)
    self.targetActive = false

    -- The choice bar flashes and the slash plays over Sans.
    self.choiceBlink  = true
    self.choiceBlinkT = 0
    self.strikeTimer  = 0
    Audio:playSfx("playerFight")

    if isFinalTurn(battle) then
        -- Final turn: the hit connects. Transition to the victory ending
        -- after a short pause so the player can see the damage number.
        battle:addEntity(DamageNumber.new("9999", battle.sans.x, battle.sans.y - 40))
        self.isFinalHit = true
        self.swingEndTime = FINAL_HIT_DELAY
    else
        -- All other turns: Sans dodges the swing (slides aside and back) and
        -- the MISS appears mid-dodge (see the swingDone timeline in update).
        -- BTS HitAttempts (Battle.xml, DodgeState 3): a completed FIGHT swing is
        -- the ONLY thing that advances attack progression. ACT/ITEM/MERCY and
        -- the auto-miss leave the index untouched and replay the same attack.
        if battle.turnManager then
            battle.turnManager:advanceOnFight()
        end
        battle.sans:dodge()
        self.isFinalHit = false
        self.swingEndTime = SWING_TOTAL_TIME
    end

    self.swingDone   = true
    self.swingClock  = 0
    self.missSpawned = false
end

-- ---------------------------------------------------------------------------
-- Draw
-- ---------------------------------------------------------------------------

function PlayerTurn:draw(battle)
    -- Combat zone border, Sans, entities, soul cursor and the bottom UI.
    battle:drawArena()

    -- In-box flavor text (root level only; sub-menus replace it).
    if self.menu.level == "root" and not self.targetActive then
        self.boxText:draw()
    end

    -- Target board when active (or blinking after the swing).
    if self.targetActive or self.choiceBlink then
        self:drawTarget()
    end

    -- Sub-menu entries inside the wide zone.
    if self.menu.level ~= "root" and not self.targetActive and not self.swingDone then
        self:drawSubMenu()
    end

    -- Strike slash animation over Sans, each frame pivoted by its C2 hotspot.
    if self.strikeTimer >= 0 then
        local frame = math.min(math.floor(self.strikeTimer * STRIKE_FPS), 5)
        local img = self.strikeFrames[frame + 1]
        local w, h = img:getDimensions()
        local hs = STRIKE_HOTSPOTS[frame + 1]
        love.graphics.setColor(1, 1, 1, 1)
        love.graphics.draw(img,
            STRIKE_X - hs[1] * w * STRIKE_SCALE,
            STRIKE_Y - hs[2] * h * STRIKE_SCALE,
            0, STRIKE_SCALE, STRIKE_SCALE)
    end

    -- Menu bones over the menu/UI (bottom bones overlay the button row).
    if self.menuBones and self.menuBones:isActive() then
        self.menuBones:draw()
    end

    love.graphics.setColor(1, 1, 1, 1)
end

function PlayerTurn:drawTarget()
    love.graphics.setColor(1, 1, 1, 1)

    -- Board at native size, centered like the original (hotspot ~0.5,0.5).
    local tw, th = self.targetSprite:getDimensions()
    love.graphics.draw(self.targetSprite, TARGET_CX - tw / 2, TARGET_CY - th / 2)

    -- Choice bar: static frame while sweeping; 2-frame blink after the swing
    -- (frame durations 3 and 2 at 30 fps, caproj TargetChoice animation).
    local quad = self.choiceQuads[1]
    if self.choiceBlink then
        local phase = self.choiceBlinkT % (5 / 30)
        quad = (phase < 3 / 30) and self.choiceQuads[1] or self.choiceQuads[2]
    end
    love.graphics.draw(self.choiceSprite, quad, self.choiceX - 7, TARGET_CY - 64)
end

function PlayerTurn:drawSubMenu()
    local opts = self.menu:getSubOptions()
    if not opts or #opts == 0 then return end

    love.graphics.setColor(1, 1, 1, 1)
    Fonts.default:setScale(2)

    -- Current page of entries in the original 2x2 grid.
    local perPage = BattleMenu.ITEMS_PER_PAGE
    local page = (self.menu.level == "item") and self.menu:itemPage() or 0
    local first = page * perPage + 1
    for i = first, math.min(first + perPage - 1, #opts) do
        local gx, gy = gridCell((i - first))
        Fonts.default:draw("* " .. opts[i].label, gx, gy, "left")
    end

    -- Page label for the paged inventory (Battle.xml:2337-2356).
    if self.menu.level == "item" and #opts > perPage then
        Fonts.default:draw("PAGE " .. (page + 1), PAGE_LABEL_X, PAGE_LABEL_Y, "left")
    end
end

return PlayerTurn
