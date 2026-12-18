-- Battle State
-- Main gameplay state with combat zone, player heart, and attacks

local Constants = require("src.core.constants")
local Fonts = require("src.ui.fonts")
local Input = require("src.systems.input")
local Audio = require("src.systems.audio")
local CombatZone = require("src.entities.combat_zone")
local PlayerHeart = require("src.entities.player_heart")
local Sans = require("src.entities.sans")
local BattleUI = require("src.ui.battle_ui")
local SansSpeech = require("src.ui.sans_speech")
local MenuBones = require("src.systems.menu_bones")
local Bone = require("src.entities.bone")
local Contact = require("src.systems.contact")
local ScreenShake = require("src.systems.screen_shake")
local Karma = require("src.systems.karma")
local AttackSequencer = require("src.systems.attack_sequencer")

local TurnManager = require("src.systems.turn_manager")

-- Duration of the heart-shatter animation before returning to menu.
local SHATTER_DURATION = 0.9

local Battle = {
    game = nil,

    -- Entities
    combatZone = nil,
    playerHeart = nil,
    sans = nil,
    battleUI = nil,

    -- Attack state
    sequencer = nil,
    currentAttack = nil,
    attackTimer = 0,
    entities = {},

    -- Battle state
    paused = false,
    blackScreen = false,
    hideHeart = false,

    -- Turn management (Normal / Practice only)
    turnManager = nil,

    -- Phase machine
    phase = nil,
    phaseName = nil,
    phases = {},

    -- Test spawn timer (only used when no attack loaded)
    testSpawnTimer = 0,
    useTestSpawner = false,

    -- Ending overlay (game over shatter / dunked / victory).
    -- "gameover" | "dunked" | "victory" | nil
    ending = nil,
    endingTimer = 0,
    -- Shard sprites loaded lazily (3 sheets, one shard per frame).
    shardImages = nil,
    -- Last known heart position, captured when the shatter is triggered.
    shatterX = 320,
    shatterY = 308,
}

function Battle:setPhase(name)
    if self.phase and self.phase.exit then self.phase:exit(self) end
    self.phaseName = name
    self.phase = self.phases[name]
    if self.phase and self.phase.enter then self.phase:enter(self) end
end

function Battle:enter(game)
    self.game = game

    -- Reset HP
    game.hp = game.maxHp

    -- Create combat zone
    self.combatZone = CombatZone.new()

    -- Create player heart
    self.playerHeart = PlayerHeart.new(self.combatZone)

    -- Karma (KR) model: owns the per-frame contact damage + inertia drain.
    -- HP stays authoritative on game.hp; the model is synced around it.
    self.karma = Karma.new(game.hp)
    self.menuBones = MenuBones.new()
    self.shake = ScreenShake.new(function() return love.math.random(0, 1) end)
    -- Battle clock and last-contact-damage timestamp drive the 0.033s gate.
    self.battleClock = 0
    self.lastDamageTime = -1

    -- Create Sans (centered above the combat zone, like the original)
    self.sans = Sans.new(320, 168)

    -- Create Battle UI
    self.battleUI = BattleUI.new()

    -- Speech bubble for in-attack Sans flavor text (shown above Sans)
    self.speech = SansSpeech.new()

    -- Create sequencer
    self.sequencer = AttackSequencer.new(self)

    -- Clear entities
    self.entities = {}

    -- Reset attack state
    self.attackTimer = 0
    self.paused = false
    self.testSpawnTimer = 0
    self.blackScreen = false
    self.useTestSpawner = false

    -- Reset heart visibility flag
    self.hideHeart = false

    -- Item inventory: one set per fight, shared across all turns. Items are
    -- removed when eaten (original 8-slot PlayerItems).
    self.items = require("src.ui.battle_menu").defaultItems()

    -- Pending action set by player_turn before transitioning to action_resolve.
    self.pendingAction = nil

    -- Pending ending flag (set by action_resolve on dunked spare).
    self.pendingEnding = nil

    -- Reset ending state.
    self.ending = nil
    self.endingTimer = 0
    self.shardImages = nil

    -- Register phases
    self.phases = {
        attack          = require("src.states.battle_phases.attack"),
        player_turn     = require("src.states.battle_phases.player_turn"),
        action_resolve  = require("src.states.battle_phases.action_resolve"),
        ending_dunked   = require("src.states.battle_phases.ending_dunked"),
        ending_victory  = require("src.states.battle_phases.ending_victory"),
    }

    -- Start attack based on mode
    self:startBattle()
end

function Battle:startBattle()
    local mode = self.game.simulatorMode
    -- The soul is invisible on the layout until an attack teleports it.
    self.hideHeart = (mode ~= Constants.MODE_ENDLESS)

    if mode == Constants.MODE_NORMAL or mode == Constants.MODE_PRACTICE then
        self.turnManager = TurnManager.new(function(n) return love.math.random(1, n) end)
        self.musicStarted = false
        if mode == Constants.MODE_PRACTICE then
            self:startMusic()
        end
        self:startNextAttack()

    elseif mode == Constants.MODE_ENDLESS then
        self:startEndlessMode()
        self:setPhase("attack")

    elseif mode == Constants.MODE_SINGLE then
        self:loadSingleAttack(self.game.singleAttack)
        self:setPhase("attack")
    end
end

function Battle:startMusic()
    if not self.musicStarted then
        Audio:playMusic("megalovania", true)
        self.musicStarted = true
    end
end

function Battle:loadSingleAttack(attackName)
    self.sans:setAnimation("Idle")
    if self.sequencer:loadAttack(attackName) then
        self.currentAttack = attackName
    else
        -- Fallback to test spawner if attack fails to load
        self.useTestSpawner = true
    end
end

function Battle:startEndlessMode()
    -- Endless mode - random attacks
    self.useTestSpawner = true
    self.combatZone.visible = true
    Audio:playMusic("megalovania", true)
end

-- Methods called by attack sequencer
function Battle:setBlackScreen(enabled)
    self.blackScreen = enabled
    self.combatZone.visible = not enabled
    -- Enabling the black screen clears projectiles from the zone (per the
    -- original behavior); attacks use it to wipe the board between waves.
    -- BTS Battle.xml:1572-1575 / 1593-1596: music pauses on black, resumes on restore.
    if enabled then
        self:clearEntities()
        Audio:pauseMusic()
    else
        Audio:resumeMusic()
    end
end

function Battle:showSansText(text, onDone)
    self.speech:show(text, self.sans.x, self.sans:feetY(), onDone)
end

function Battle:onAttackFinished()
    -- EndAttack destroys every bullet at once (Battle.xml: Attack9Patch and AttackSprite).
    self:clearEntities()

    local mode = self.game.simulatorMode

    if mode == Constants.MODE_SINGLE then
        Audio:stopMusic()
        self.game:setState("menu")

    elseif mode == Constants.MODE_NORMAL or mode == Constants.MODE_PRACTICE then
        self.sans:setAnimation("Idle")
        self.sans:setHead("Default")
        self.sans:setTorso("Default")
        if self.turnManager:isOver() then
            self:setPhase("ending_victory")
        else
            -- Battle.xml EndAttack: megalovania starts after the intro, the break pauses it.
            local tm = self.turnManager
            if tm.hitAttempts < 13 and tm.nextAttack == 1 then
                self:startMusic()
            elseif not tm:isSpare() then
                Audio:resumeMusic()
            end
            self:setPhase("player_turn")
        end
    end
    -- Endless mode: no turn manager; let the phase handle looping.
end

-- Called by player_turn / action_resolve after the player has chosen an action.
function Battle:onPlayerActionDone()
    if self.pendingEnding == "dunked" then
        self:triggerDunked()
        return
    end
    self:startNextAttack()
end

function Battle:startNextAttack()
    local name = self.turnManager:startAttack()
    -- Battle.xml StartAttack: the break pauses megalovania and Sans starts sweating.
    if self.turnManager:isSpare() then
        Audio:pauseMusic()
        self.sans:setSweatLevel(2)
    end
    self:clearEntities()
    if not self.sequencer:loadAttack(name) then
        self:onAttackFinished()
        return
    end
    self:setPhase("attack")
end

-- Trigger the "get dunked on" game-over path.
function Battle:triggerDunked()
    self.pendingEnding = nil
    -- Use the dedicated dunked-ending phase (or fall back to a direct game over).
    self:setPhase("ending_dunked")
end


function Battle:checkGameOver()
    if self.game.hp <= 0 then
        local mode = self.game.simulatorMode
        if mode == Constants.MODE_PRACTICE then
            -- Practice floor: clamp HP to 1 and never die.
            self.game.hp = math.max(1, self.game.hp)
            return
        end
        -- Normal / Single / Endless: trigger the shatter ending.
        self:triggerGameOver()
    end
end

-- Start the heart-shatter animation then return to menu.
function Battle:triggerGameOver()
    if self.ending then return end  -- already ending
    Audio:stopMusic()
    Audio:playSfx("heartShatter")
    self.ending     = "gameover"
    self.endingTimer = SHATTER_DURATION
    -- Capture the heart's last position for the shard animation.
    if self.playerHeart then
        self.shatterX = self.playerHeart.x
        self.shatterY = self.playerHeart.y
    end
    -- Load shard sprites lazily.
    self:loadShardImages()
end

-- Lazy-load the three heartshard sprite sheets.
function Battle:loadShardImages()
    if self.shardImages then return end
    self.shardImages = {}
    for i = 0, 2 do
        local ok, img = pcall(love.graphics.newImage,
            "assets/sprites/heartshard-sheet" .. i .. ".png")
        if ok then
            img:setFilter("nearest", "nearest")
            self.shardImages[i + 1] = img
        end
    end
end

function Battle:update(dt, game)
    self.game = game

    -- Handle game-over shatter overlay timer (independent of phase machine).
    if self.ending == "gameover" then
        self.endingTimer = self.endingTimer - dt
        if self.endingTimer <= 0 then
            self.ending = nil
            game:setState("menu")
        end
        return
    end

    if self.paused then
        if Input:justPressed("confirm") or Input:justPressed("cancel") then
            self.paused = false
        end
        return
    end

    -- Return to menu on menu button
    if Input:justPressed("menu") then
        Audio:stopMusic()
        game:setState("menu")
        return
    end

    -- Toggle heart mode for testing (only when test spawner is active and not
    -- in player_turn, where cancel is used for sub-menu navigation).
    if self.useTestSpawner and self.phaseName ~= "player_turn" and Input:justPressed("cancel") then
        if self.playerHeart.mode == Constants.HEARTMODE_RED then
            self.playerHeart:setMode(Constants.HEARTMODE_BLUE)
        else
            self.playerHeart:setMode(Constants.HEARTMODE_RED)
        end
    end

    -- Keep the HP bar smooth-animation state current.
    if self.battleUI and self.playerHeart then
        self.battleUI:update(dt, self.game.hp, self.game.maxHp, self.playerHeart.karma)
    end

    self.battleClock = self.battleClock + dt
    if self.phase and self.phase.update then
        self.phase:update(dt, self)
    end
    if self.phaseName ~= "attack" then
        self:updateOverlays(dt)
    end
    if self.karma and (self.phaseName == "attack" or self.phaseName == "player_turn"
            or self.phaseName == "action_resolve") then
        self:updateMenuBones(dt)
        self:drainKarma(dt)
    end
    -- After the timeline, like the original: the first bubble uses the layout feet.
    if self.sans and self.combatZone then
        -- During SansRepeat the feet follow the zone's current top, not its target.
        self.sans:standOn(self.sans:isScrolling() and self.combatZone.y1 or self.combatZone.targetY1)
    end
    self.shake:update(dt)
end

function Battle:draw(game)
    -- game param kept for state-interface symmetry; rendering reads self.game
    -- Draw black screen overlay if active
    if self.blackScreen then
        love.graphics.setColor(0, 0, 0)
        love.graphics.rectangle("fill", 0, 0, 640, 480)
        return
    end

    -- Game-over shatter overlay: hide normal phase draw and show shard explosion.
    if self.ending == "gameover" then
        self:drawShatter()
        return
    end

    if self.phase and self.phase.draw then
        love.graphics.push()
        love.graphics.translate(-self.shake.x, -self.shake.y)
        self.phase:draw(self)
        love.graphics.pop()
    end
end

-- Draw the three heart shards flying outward from the shatter point.
function Battle:drawShatter()
    -- Black background for contrast.
    love.graphics.setColor(0, 0, 0, 1)
    love.graphics.rectangle("fill", 0, 0, 640, 480)

    if not self.shardImages then return end

    -- Progress from 1 (just started) down to 0 (ending).
    local progress = self.endingTimer / SHATTER_DURATION
    -- Fade out in the last third of the animation.
    local alpha = math.min(1, progress * 3)

    -- Each shard flies in a different direction from the last heart position.
    local directions = {
        { dx = -1,  dy = -0.8 },
        { dx =  0,  dy =  1.2 },
        { dx =  1,  dy = -0.6 },
    }
    local speed  = 80   -- pixels of travel over the full duration
    local spread = (1 - progress) * speed

    for i, dir in ipairs(directions) do
        local img = self.shardImages[i]
        if img then
            local iw, ih = img:getDimensions()
            local sx = self.shatterX + dir.dx * spread
            local sy = self.shatterY + dir.dy * spread
            love.graphics.setColor(1, 0.15, 0.15, alpha)
            love.graphics.draw(img, sx, sy, 0, 2, 2, iw / 2, ih / 2)
        end
    end

    love.graphics.setColor(1, 1, 1, 1)
end

-- Arena drawing: sans, combat zone, clipped/unclipped entities, heart, battleUI, speech bubble
function Battle:drawArena()
    -- Draw Sans (behind combat zone)
    self.sans:draw()
    self.sans:drawHead()

    -- Draw combat zone
    self.combatZone:draw()

    -- Draw attack entities (behind heart). Board bullets (bones) are clipped to
    -- the combat zone; blasters and other entities fire from outside, unclipped.
    local ix1, iy1, ix2, iy2 = self.combatZone:getInnerBounds()
    love.graphics.setScissor(ix1, iy1, ix2 - ix1, iy2 - iy1)
    for _, entity in ipairs(self.entities) do
        if entity.clipToZone and entity.draw then
            entity:draw()
        end
    end
    love.graphics.setScissor()

    -- Normal unclipped pass; foreground entities (blasters) draw later, over the UI.
    for _, entity in ipairs(self.entities) do
        if not entity.clipToZone and not entity.foreground and entity.draw then
            entity:draw()
        end
    end

    -- Draw Battle UI (bottom bar with buttons and HP)
    self.battleUI:draw(self.game.hp, self.game.maxHp, self.playerHeart.karma)

    -- Draw player heart above the UI: as the menu cursor it sits on the
    -- button row / sub-menu entries (BTS PlayerHeart layer > Buttons layer)
    if not self.hideHeart then
        self.playerHeart:draw()
    end

    -- Foreground pass: blasters render above the UI (BTS CombatZone z=507 > Buttons z=384).
    -- Scissor is guaranteed clear here; reset it explicitly before this pass.
    love.graphics.setScissor()
    self.menuBones:draw()
    for _, entity in ipairs(self.entities) do
        if entity.foreground and entity.draw then
            entity:draw()
        end
    end

    self.speech:draw()
end

function Battle:updateEntities(dt)
    -- Update all attack entities
    for i = #self.entities, 1, -1 do
        local entity = self.entities[i]
        if entity.update then
            entity:update(dt)
        end

        -- Remove dead entities
        if entity.dead then
            table.remove(self.entities, i)
        end
    end
end

-- Per-frame contact damage + KR inertia, matching the original model
-- (Battle.xml: DamagePlayer + KR cap/clamp/drain). No invincibility frames:
-- a single 0.033s gate throttles how often overlapping bullets can deal damage.
function Battle:checkCollisions()

    -- Keep the karma model's HP in sync with the authoritative game.hp
    -- (items/heals mutate game.hp directly between frames).
    self.karma.hp = self.game.hp

    -- Contact damage is gated: at least 0.033s must have passed since the last hit.
    if self.battleClock - self.lastDamageTime >= 0.033 then
        local hits = Contact.hits({ self.playerHeart:getHitbox() }, self.entities, self.playerHeart.moved)
        for _, bullet in ipairs(hits) do
            self.karma:hitBy(bullet)
            Audio:playSfx("playerDamaged")
        end
        if #hits > 0 then
            self.lastDamageTime = self.battleClock
        end
    end

    self.game.hp = self.karma.hp
    self.playerHeart.karma = self.karma.kr
end

-- Menu bones move and hit in the menu and keep going into the next attack until they leave.
function Battle:updateMenuBones(dt)
    if not self.menuBones:isActive() then return end
    self.menuBones:update(dt)
    self.karma.hp = self.game.hp
    if self.menuBones:checkCollision(self.playerHeart, self.karma,
            self.battleClock, self.lastDamageTime, not self.hideHeart) then
        self.lastDamageTime = self.battleClock
    end
    self.game.hp = self.karma.hp
end

-- Battle.xml PlayerDamage: KR drains every tick, menus included.
function Battle:drainKarma(dt)
    self.karma.hp = self.game.hp
    self.karma:update(dt)
    self.game.hp = self.karma.hp
    self.playerHeart.karma = self.karma.kr
end

-- Check collision between point and beam line
function Battle:addEntity(entity)
    table.insert(self.entities, entity)
end

-- Outside the attack phase only DamageFont texts live on, running out their Timeout.
function Battle:updateOverlays(dt)
    for i = #self.entities, 1, -1 do
        local entity = self.entities[i]
        if entity.persistent then
            entity:update(dt)
            if entity.dead then table.remove(self.entities, i) end
        end
    end
end

function Battle:clearEntities()
    -- Clears projectiles only: persistent overlays (damage numbers) survive
    -- into the next attack like the original Enemies-layer texts, expiring on
    -- their own timers (BTS MISS Timeout 1s).
    local kept = {}
    for _, entity in ipairs(self.entities) do
        if entity.persistent and not entity.dead then
            table.insert(kept, entity)
        end
    end
    self.entities = kept
    -- Drop any platform the heart was riding so it doesn't reference a gone entity
    if self.playerHeart then
        self.playerHeart.platforms = {}
        self.playerHeart.ridingPlatform = nil
    end
end

function Battle:updateTestSpawner(dt)
    -- Spawn test bones periodically
    self.testSpawnTimer = self.testSpawnTimer + dt

    if self.testSpawnTimer >= 0.8 then
        self.testSpawnTimer = 0

        local x1, y1, x2, y2 = self.combatZone:getBounds()
        local cx, cy = self.combatZone:getCenter()

        -- Randomly spawn from different sides
        local side = math.random(1, 4)
        local bone

        -- Random color: 0=white (80%), 1=blue (20%)
        local color = math.random() < 0.2 and 1 or 0

        if side == 1 then
            -- From left
            bone = Bone.new(x1 - 20, cy, math.random(30, 80), "vertical", color)
            bone:setVelocity(200, 0)
        elseif side == 2 then
            -- From right
            bone = Bone.new(x2 + 20, cy, math.random(30, 80), "vertical", color)
            bone:setVelocity(-200, 0)
        elseif side == 3 then
            -- From top
            bone = Bone.new(cx, y1 - 20, math.random(30, 80), "horizontal", color)
            bone:setVelocity(0, 200)
        else
            -- From bottom
            bone = Bone.new(cx, y2 + 20, math.random(30, 80), "horizontal", color)
            bone:setVelocity(0, -200)
        end

        bone:setLifetime(5)
        self:addEntity(bone)
    end
end

-- Collect active platform entities (for blue-mode landing)
function Battle:getPlatforms()
    local platforms = {}
    for _, entity in ipairs(self.entities) do
        if entity.isPlatform then
            table.insert(platforms, entity)
        end
    end
    return platforms
end

function Battle:exit()
    -- Stop music
    Audio:stopMusic()

    -- Cleanup
    self.combatZone = nil
    self.playerHeart = nil
    self.sans = nil
    self.battleUI = nil
    self.sequencer = nil
    self.turnManager = nil
    self.entities = {}
    self.blackScreen = false
    self.hideHeart = false
    self.phase = nil
    self.phaseName = nil
    self.phases = {}
    self.ending = nil
    self.endingTimer = 0
    self.shardImages = nil
    self.pendingEnding = nil
end

return Battle
