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
local Dialogue = require("src.ui.dialogue")
local Bone = require("src.entities.bone")
local shouldDamage = require("src.systems.bone_color")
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
    sansText = nil,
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
    -- Battle clock and last-contact-damage timestamp drive the 0.033s gate.
    self.battleClock = 0
    self.lastDamageTime = -1

    -- Create Sans (centered above the combat zone, like the original)
    self.sans = Sans.new(320, 168)

    -- Create Battle UI
    self.battleUI = BattleUI.new()

    -- Speech bubble for in-attack Sans flavor text (shown above Sans)
    self.sansBubble = Dialogue.new()

    -- Create sequencer
    self.sequencer = AttackSequencer.new(self)

    -- Clear entities
    self.entities = {}

    -- Reset attack state
    self.attackTimer = 0
    self.paused = false
    self.testSpawnTimer = 0
    self.blackScreen = false
    self.sansText = nil
    self.useTestSpawner = false

    -- Reset heart visibility flag
    self.hideHeart = false

    -- Intro confirm-gate state ("ready?" / "here we go."), set by startBattle /
    -- onAttackFinished. Cleared here so a re-entered battle can't run a stale
    -- callback from a previous session before startBattle reassigns it.
    self.introPrompt    = nil
    self.introOnConfirm = nil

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
        sans_dialogue   = require("src.states.battle_phases.sans_dialogue"),
        intro_confirm   = require("src.states.battle_phases.intro_confirm"),
        ending_dunked   = require("src.states.battle_phases.ending_dunked"),
        ending_victory  = require("src.states.battle_phases.ending_victory"),
    }

    -- Start attack based on mode
    self:startBattle()
end

function Battle:startBattle()
    local mode = self.game.simulatorMode

    if mode == Constants.MODE_NORMAL or mode == Constants.MODE_PRACTICE then
        -- Create the turn manager and advance to turn 1 (intro).
        self.turnManager = TurnManager.new()
        self.turnManager:advance()

        -- Reset the flag that guards the finishing player turn (post-sans_final).
        self.sansAsleep = false

        -- Music starts only after the player confirms "here we go." (see the
        -- here-we-go gate below), mirroring Undertale/BTS where megalovania kicks
        -- in once the player commits to the fight.
        self.musicStarted = false

        -- Faithful intro: Sans says "ready?" and the player must confirm to
        -- begin. Only on confirm does the intro attack run.
        self.introPrompt    = "ready?"
        self.introOnConfirm = function(battle) battle:startIntroAttack() end
        self:setPhase("intro_confirm")

    elseif mode == Constants.MODE_ENDLESS then
        self:startEndlessMode()
        self:setPhase("attack")

    elseif mode == Constants.MODE_SINGLE then
        self:loadSingleAttack(self.game.singleAttack)
        self:setPhase("attack")
    end
end

-- Run the intro attack (sans_intro) after the player confirmed "ready?".
function Battle:startIntroAttack()
    if not self.sequencer:loadAttack("sans_intro") then
        self.useTestSpawner = true
    end
    self:setPhase("attack")
end

-- Begin the real fight after the player confirmed "here we go.": start the music
-- (once), advance the intro to the first real attack (sans_bonegap1) and play it
-- with its narrator line. Subsequent attacks are FIGHT-gated via player_turn.
function Battle:startFirstRealAttack()
    if not self.musicStarted then
        Audio:playMusic("megalovania", true)
        self.musicStarted = true
    end
    -- Advance intro -> first real attack (sans_bonegap1). Route through
    -- onPlayerActionDone so the "sins crawling" narrator line shows (via
    -- sans_dialogue, provided that turn carries a non-empty dialogue) before the
    -- attack loads and plays.
    self.turnManager:advance()
    self:onPlayerActionDone()
end

function Battle:loadSingleAttack(attackName)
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
    Audio:playMusic("megalovania", true)
end

-- Methods called by attack sequencer
function Battle:setBlackScreen(enabled)
    self.blackScreen = enabled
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

function Battle:showSansText(text)
    self.sansText = text
    self.sansTextTimer = 2.0
    if self.sansBubble and self.sans then
        -- Bubble above Sans's head (not over his face); shown fully at once
        self.sansBubble:show(text, self.sans.x, self.sans.y - 90, "white")
        self.sansBubble:skip()
    end
end

function Battle:onAttackFinished()
    -- Do NOT clear entities here: BTS lets in-flight projectiles keep travelling
    -- and self-destruct at the layout edge (Battle.xml:1149-1176). Stale entities
    -- are cleared in onDialogueDone, right before the next attack loads.

    local mode = self.game.simulatorMode

    if mode == Constants.MODE_SINGLE then
        Audio:stopMusic()
        self.game:setState("menu")

    elseif mode == Constants.MODE_NORMAL or mode == Constants.MODE_PRACTICE then
        -- The intro attack has just finished: Sans says "here we go." and the
        -- player must confirm before the real fight (and the music) begins. Only
        -- on that confirm does megalovania start and the first real attack play.
        if self.turnManager:isIntro(self.turnManager:current()) then
            self.introPrompt    = "here we go."
            self.introOnConfirm = function(battle) battle:startFirstRealAttack() end
            self:setPhase("intro_confirm")
            return
        end

        if self.turnManager:isLastTurn() then
            -- sans_final has just finished; mark Sans as asleep so the
            -- finishing player turn lets FIGHT connect.
            -- BTS Battle.xml:1405-1417: at the end of sans_final Sans switches to
            -- the Tired pose / Tired2 head, all audio stops, and he says
            -- "huff... puff..." before the finishing FIGHT lands.
            self.sansAsleep = true
            Audio:stopMusic()
            if self.sans then
                self.sans:setAnimation("Tired")
                self.sans:setHead("Tired2")
            end
            self:showSansText("huff... puff...")
            self:setPhase("player_turn")
        else
            -- BTS: the attack played each round is selected by HitAttempts, which
            -- only changes on a FIGHT swing (see turn_manager). The fight must NOT
            -- progress just because an attack finished, otherwise heal/check spam
            -- would walk to the final attack. The intro no longer auto-advances
            -- here: the "here we go." gate plays sans_bonegap1 directly, so every
            -- attack that reaches this branch opens the player menu unchanged.
            self:setPhase("player_turn")
        end
    end
    -- Endless mode: no turn manager; let the phase handle looping.
end

-- Called by player_turn / action_resolve after the player has chosen an action.
-- Checks for a pending dunked ending; otherwise transitions to sans_dialogue,
-- or directly to onDialogueDone when the current turn has no dialogue line
-- (avoids a re-entrant setPhase inside sans_dialogue:enter).
function Battle:onPlayerActionDone()
    if self.pendingEnding == "dunked" then
        self:triggerDunked()
        return
    end
    -- Narrator lines are NOT a modal step: they were already displayed as box
    -- text during the player menu (BTS MenuBattle InfoText). Only lines spoken
    -- by Sans himself pause the flow with a speech bubble.
    local turn = self.turnManager and self.turnManager:current()
    local line = turn and turn.dialogue or ""
    if line ~= "" and turn.speaker == "sans" then
        self:setPhase("sans_dialogue")
    else
        self:onDialogueDone()
    end
end

-- Called by sans_dialogue once the speech bubble is dismissed (or skipped when
-- the turn has no dialogue). Loads the attack and begins the attack phase.
function Battle:onDialogueDone()
    -- Dunked ending: after action_resolve showed "..." and called onPlayerActionDone,
    -- sans_dialogue is bypassed above; this branch handles any unexpected re-entry.
    if self.pendingEnding == "dunked" then
        self:triggerDunked()
        return
    end

    -- After sans_final has already played, sansAsleep is true: the player is on
    -- the finishing menu where non-FIGHT actions loop back without loading any attack.
    if self.sansAsleep then
        self:setPhase("player_turn")
        return
    end

    local turn = self.turnManager:current()

    -- Music cues tied to the upcoming turn:
    --   * the break (sans_spare / spare_offer) pauses megalovania;
    --   * the REAL battle (sans_multi1) resumes it.
    if turn then
        if turn.event == "spare_offer" then
            Audio:pauseMusic()
        elseif turn.attack == "sans_multi1" then
            Audio:resumeMusic()
        end
    end

    -- Clear any projectiles still travelling from the previous attack before the
    -- next one starts. Done here (not in onAttackFinished) so bones keep flying
    -- during the player-turn menu, matching BTS behaviour. Unconditional so a
    -- turn without an attack can never carry stale entities into the next phase.
    self:clearEntities()
    if turn and turn.attack then
        if not self.sequencer:loadAttack(turn.attack) then
            -- Attack CSV missing — skip to next turn.
            self:onAttackFinished()
            return
        end
    end
    self:setPhase("attack")
end

-- Trigger the "get dunked on" game-over path.
function Battle:triggerDunked()
    self.pendingEnding = nil
    -- Use the dedicated dunked-ending phase (or fall back to a direct game over).
    self:setPhase("ending_dunked")
end

-- Trigger the victory ending.
function Battle:triggerVictory()
    self:setPhase("ending_victory")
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

    if self.phase and self.phase.update then
        self.phase:update(dt, self)
    end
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
        self.phase:draw(self)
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

-- Arena drawing: sans, combat zone, clipped/unclipped entities, heart, battleUI, sansText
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
    for _, entity in ipairs(self.entities) do
        if entity.foreground and entity.draw then
            entity:draw()
        end
    end

    -- Draw Sans flavor text in a bubble above Sans
    if self.sansText and self.sansBubble then
        self.sansBubble:draw()
    end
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
function Battle:checkCollisions(dt)
    dt = dt or 0
    self.battleClock = self.battleClock + dt

    -- Keep the karma model's HP in sync with the authoritative game.hp
    -- (items/heals mutate game.hp directly between frames).
    self.karma.hp = self.game.hp

    local hx1, hy1, hx2, hy2 = self.playerHeart:getHitbox()
    local hcx, hcy = (hx1 + hx2) / 2, (hy1 + hy2) / 2

    -- Contact damage is gated: at least 0.033s must have passed since the last hit.
    -- When the gate is open every overlapping bullet deals its damage this frame
    -- (the original evaluates the gate once per tick, then runs each overlap).
    if self.battleClock - self.lastDamageTime >= 0.033 then
        local hitThisFrame = false
        for _, entity in ipairs(self.entities) do
            local collided = false

            -- Check for beam hitbox (Gaster Blaster)
            if entity.getBeamHitbox then
                local beam = entity:getBeamHitbox()
                if beam then
                    collided = self:checkBeamCollision(hcx, hcy, beam)
                end
            -- Check for regular hitbox
            elseif entity.getHitbox and entity.damage then
                local ex1, ey1, ex2, ey2 = entity:getHitbox()

                -- AABB collision check
                if hx1 < ex2 and hx2 > ex1 and hy1 < ey2 and hy2 > ey1 then
                    -- Color gating (R6): blue only hurts while the soul is moving,
                    -- orange only while still, white always. Uses real per-frame
                    -- soul motion, not a key-press check.
                    if not shouldDamage(entity.color or 0, self.playerHeart.moved) then
                        goto continue
                    end
                    collided = true
                end
            end

            if collided and entity.damage then
                self.karma:hit(entity.damage, entity.karma or 0)
                Audio:playSfx("playerDamaged")
                hitThisFrame = true
            end
            ::continue::
        end
        if hitThisFrame then
            self.lastDamageTime = self.battleClock
        end
    end

    -- Per-frame KR cap / clamp / inertia drain.
    self.karma:update(dt)

    -- Sync back: game.hp stays authoritative, playerHeart.karma drives the HP bar.
    self.game.hp = self.karma.hp
    self.playerHeart.karma = self.karma.kr
end

-- Check collision between point and beam line
function Battle:checkBeamCollision(px, py, beam)
    local dx = beam.x2 - beam.x1
    local dy = beam.y2 - beam.y1
    local len = math.sqrt(dx * dx + dy * dy)

    if len == 0 then return false end

    -- Normalize
    dx, dy = dx / len, dy / len

    -- Vector from beam start to point
    local fx = px - beam.x1
    local fy = py - beam.y1

    -- Project point onto beam line
    local proj = fx * dx + fy * dy

    -- Clamp to beam length
    proj = math.max(0, math.min(len, proj))

    -- Closest point on beam
    local closestX = beam.x1 + dx * proj
    local closestY = beam.y1 + dy * proj

    -- Distance from point to closest point
    local distX = px - closestX
    local distY = py - closestY
    local dist = math.sqrt(distX * distX + distY * distY)

    return dist <= beam.width / 2
end

function Battle:addEntity(entity)
    table.insert(self.entities, entity)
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
    self.sansText = nil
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
