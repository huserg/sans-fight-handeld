# Sans Fight Fidelity — Tester Round 2 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Resolve tester round-2 feedback: fix the recurring attack "loop" bug, gravity-relative jumping, blaster/platform/bone rendering and audio, the intro confirmation flow, narrator-vs-Sans dialogue, player-turn menu bones, FIGHT-gated progression, and the final-attack gaps.

**Architecture:** The port runs CSV attack timelines through `attack_sequencer` + `attack_vm` against entity objects (`bone`, `platform`, `gaster_blaster`, `player_heart`) inside the `battle` state machine (phases: `sans_dialogue`, `player_turn`, `attack`, `action_resolve`). The fidelity reference is the **Bad Time Simulator (BTS)** Construct 2 export under `Event sheets/*.xml` and `c2-export/`. Most fixes are at the interpreter/entity/render layer — the CSVs are byte-identical to the originals and must NOT be edited.

**Tech Stack:** LÖVE 11.5 / Lua 5.4. Headless unit tests: `lua5.4 tests/run_tests.lua`. Visual verification: the autopilot harness (`SANS_AUTOPILOT=<attack> [SANS_AUTOPILOT_HOLD=...] [SANS_AUTOPILOT_JUMP=...] love .`, screenshots in `~/.local/share/love/sans-fight/shots/`).

**Hard constraint:** Only edit files under `sans-fight-handeld/`. Never edit `love2d/attacks/*.csv` or `c2-export/*` — they are the reference.

**Reference baseline (confirmed with project owner):** stay faithful to **BTS**. BTS *does* have a narrator ("* you feel like you're going to have a bad time" after the first attacks) AND Sans saying "ready?" at the start. The intro "ready?"/"here we go" strings are not present in the local C2 export, so they are **authored to the owner's spec** (owner can supply a full BTS recording later to refine exact wording/timing of the ending). Do NOT add real-Undertale content (e.g. the full Sans monologue).

---

## Work packages (independent; commit each separately)

Execute roughly in this order — earliest = highest leverage / lowest risk / fewest dependencies.

| # | Package | Risk | Touches |
|---|---------|------|---------|
| A | Attack lifecycle & off-screen culling (THE "loop" bug, ~10 attacks + platforms1/2 timing + final side-scroller) | med | `bone.lua`, `platform.lua`, `battle.lua`, `attack_sequencer.lua` |
| B | Gravity-relative jump (bonestab1/2/3) | low | `player_heart.lua` |
| C | Bone-stab sound effects | low | `bone_stab.lua` |
| D | Music cut on black screen (multi/final) | low | `battle.lua` |
| E | Platform texture (outline overlay) | low | `platform.lua` |
| F | Gaster blaster: thickness, z-order, hitbox | med | `gaster_blaster.lua`, `battle.lua` |
| G | sans_intro: red zone outline + sine-bone geometry | med | `combat_zone.lua`, `attack_sequencer.lua` |
| H | FIGHT-gated progression + player-turn menu bones (shared `hitAttempts`) | high | `turn_manager.lua`, `battle.lua`, `player_turn.lua`, new `menu_bones.lua`, `battle_ui.lua` |
| I | Intro flow: "ready?" / "here we go" + deferred music | med | `battle.lua`, `battle_phases/`, `fight_script.lua` |
| J | Dialogue attribution: narrator box vs Sans bubble | med | `fight_script.lua`, `sans_dialogue.lua`, `battle.lua` |
| K | sans_final: ending animation (+ verify side-scroller obstacles via A) | med | `battle.lua`, `sans.lua`, sequencer |

Per-attack tester notes and which package resolves them are tabulated in the final section.

---

## Package A — Attack lifecycle & off-screen culling (the "loop" bug)

**Symptom (tester):** "problème loop" on `sans_bonegap1/1fast/2`, `sans_boneslideh` (stops later in original), `sans_boneslidev`, `sans_platformblaster(fast)`, `sans_platforms3/4/4hard`; also "platforms1 last bone too late", "platforms2 floor stops too early", and "sans_final side-scroller has no obstacle".

**Root cause (two compounding bugs, interpreter layer — CSVs are correct):**
1. The off-screen kill box is too tight and symmetric: `bone.lua:130` and `platform.lua:77` kill any entity at `x < -200 or x > 840 or y < -200 or y > 680`. Wide `BoneVRepeat`/`BoneHRepeat`/`PlatformRepeat` walls deliberately spawn entities far off one edge (e.g. bonegap1 spawns columns out to x=-352; platforms2 floor out to x=-347) so they slide in over seconds. The tight box destroys the trailing half **at spawn**, and caps travel on the exit side. The BTS original culls per travel-direction at the **layout** boundary (640×480) only — `Battle.xml:4890-4953`: dir0→`X>640`, dir1→`Y>480`, dir2→`X<-Width`, dir3→`Y<-Height`. No lifetime timer exists on bones in BTS.
2. `EndAttack` wipes all live projectiles: `battle.lua:221` `onAttackFinished()` calls `clearEntities()`, deleting in-flight bones/platforms the instant `EndAttack` fires. BTS `EndAttack` (`Battle.xml:1149-1176`) only removes attack UI sprites; in-flight entities keep flying and self-destruct at the layout edge — which is exactly why boneslideh visibly ends *after* its timeline in the original.
3. Secondary: the port adds `setLifetime(10)` to sequencer bones (`attack_sequencer.lua:170`, `:46`) and platforms; BTS has no such timer.

**Files:**
- Modify: `love2d/src/entities/bone.lua` (cull logic, ~line 116-133)
- Modify: `love2d/src/entities/platform.lua` (cull logic, ~line 71-81)
- Modify: `love2d/src/states/battle.lua` (`onAttackFinished` clearEntities, line 218-221; keep a between-turn cleanup that is safe)
- Modify: `love2d/src/systems/attack_sequencer.lua` (drop artificial bone lifetime, ~line 170 and ~line 46)
- Test: `love2d/tests/test_offscreen_culling.lua` (new)

- [ ] **Step A1 — Write failing test for direction-aware layout culling.**

```lua
-- love2d/tests/test_offscreen_culling.lua
local Stubs = require("tests.stubs"); Stubs.install()
love.graphics = { newImage = function() return { setFilter=function() end, getWidth=function() return 8 end, getHeight=function() return 8 end } end }
package.loaded["src.core.assets_config"] = { sprites = { bone = { path="x" } } }
local Bone = require("src.entities.bone")

describe("Bone off-screen culling (layout-relative, per-direction)", function()
  it("keeps a left-moving bone spawned far off the right edge alive", function()
    local b = Bone.new(900, 240, 40, "vertical", 0); b:setVelocity(-200, 0)
    b:update(1/60)
    assert_eq(b.dead, nil_or_false(b.dead), "right-spawned left-mover must survive")
  end)
  it("keeps a right-moving bone spawned at x=-352 alive (slides in)", function()
    local b = Bone.new(-352, 240, 40, "vertical", 0); b:setVelocity(200, 0)
    b:update(1/60)
    assert_true(not b.dead, "left-spawned right-mover must survive to slide in")
  end)
  it("kills a right-moving bone once fully past the right layout edge", function()
    local b = Bone.new(700, 240, 40, "vertical", 0); b:setVelocity(200, 0)
    for _=1,30 do b:update(1/60) end
    assert_true(b.dead, "bone past x=640+halfwidth must die")
  end)
end)
```
(Add `nil_or_false` helper or assert on `not b.dead`. Use the heart-test stub pattern for `love.graphics`.)

- [ ] **Step A2 — Run it, confirm failure.** Run: `lua5.4 tests/run_tests.lua` after registering `tests.test_offscreen_culling` in `tests/run_tests.lua`. Expected: the x=-352 case FAILS (bone dies at spawn under the current `-200` box).

- [ ] **Step A3 — Replace bone cull with layout-relative, direction-aware logic.** In `bone.lua`, replace the fixed-box check (~line 130). Use the bone's velocity sign (and half-extent) against the 640×480 layout; only cull on the exit side:

```lua
-- Layout-edge culling, matching BTS (Battle.xml:4890-4953): only destroy when the
-- bone has fully left the layout in its direction of travel. No lifetime timer.
local hw, hh = self.width / 2, self.height / 2  -- adapt to actual extent fields
local LAYOUT_W, LAYOUT_H = 640, 480
if (self.vx > 0 and self.x - hw > LAYOUT_W)
   or (self.vx < 0 and self.x + hw < 0)
   or (self.vy > 0 and self.y - hh > LAYOUT_H)
   or (self.vy < 0 and self.y + hh < 0) then
    self.dead = true
end
```
Verify the real extent fields (bone length/orientation) — use the larger of width/length along the travel axis so a long bone fully clears before dying.

- [ ] **Step A4 — Apply the same fix to `platform.lua`** (~line 77-81), using platform width/height and the same per-direction layout-edge rule.

- [ ] **Step A5 — Drop the artificial bone/platform lifetime** in `attack_sequencer.lua` (~line 170 `Bone:setLifetime(10)` and the `spawnSineBones` one ~line 46). Leave any lifetime that a specific BTS mechanic genuinely needs; default to removing it so layout-edge culling is authoritative. (Confirm no attack relies on it by running the suite + autopilot.)

- [ ] **Step A6 — Stop wiping projectiles on EndAttack.** In `battle.lua:onAttackFinished` (line 218-221), remove the unconditional `self:clearEntities()`. In-flight bones now self-cull at the layout edge. Guard against stale entities bleeding into the next attack by clearing **on player-turn / next-attack start instead** — verify `player_turn:enter` or `StartAttack` path clears leftovers only when appropriate (BTS `StartAttack` calls `MenuBonesOff`, `Battle.xml:537`, but does not nuke active bones mid-flight). Simplest safe rule: keep a clear at the moment the *next* attack actually loads (in `onDialogueDone` just before loading the attack), not at EndAttack.

- [ ] **Step A7 — Run unit tests.** `lua5.4 tests/run_tests.lua` → all pass.

- [ ] **Step A8 — Visual verification (the payoff).** Run each previously-broken attack with the autopilot and confirm the full stream now flows and ends correctly:
```bash
cd love2d
for a in sans_bonegap1 sans_boneslideh sans_boneslidev sans_platforms2 sans_platforms3 sans_platformblaster sans_final; do
  rm -rf ~/.local/share/love/sans-fight/shots
  SANS_AUTOPILOT=$a SANS_AUTOPILOT_TIME=12 SANS_AUTOPILOT_INTERVAL=0.6 love .
  # inspect shots montage; confirm: full bone wall present, platforms2 floor reaches left edge,
  # final side-scroller now shows obstacles, boneslideh stream persists past EndAttack
done
```
Expected: platforms2 floor spans the full width; bonegap walls are complete; final's side-scroller has bones; no abrupt mid-stream wipe.

- [ ] **Step A9 — Commit.**
```bash
git add love2d/src/entities/bone.lua love2d/src/entities/platform.lua love2d/src/states/battle.lua love2d/src/systems/attack_sequencer.lua love2d/tests/test_offscreen_culling.lua love2d/tests/run_tests.lua
git commit -m "fix(attacks): cull bones/platforms at layout edge, keep projectiles alive past EndAttack"
```

---

## Package B — Gravity-relative jump (bonestab1/2/3)

**Symptom:** No matter the gravity direction, the player must press UP to jump; should press the direction opposite gravity. (NOT fixed by the recent slam rework — that left the jump *input key* hardcoded.)

**Root cause:** `player_heart.lua` (~line 264 in current code) computes `jumpPressed = Input:justPressed("confirm") or Input:justPressed("up")` regardless of `self.gravityDirection`. The impulse direction is already gravity-relative and correct; only the input key is wrong. BTS (`Battle.xml`): gravity right→press Left (`3823-3846`), down→Up (`3880-3903`), left→Right (`3937-3959`), up→Down (`3994-4017`); jump-cut uses the same opposite key. BTS has **no** confirm/Z jump.

**Files:**
- Modify: `love2d/src/entities/player_heart.lua` (`updateBlueMode` jump + jump-cut)
- Test: extend `love2d/tests/test_player_heart.lua`

- [ ] **Step B1 — Add a jump-key mapping** near the gravity tables:
```lua
-- Jump is triggered by the d-pad direction OPPOSITE gravity (BTS HeartJump).
local JUMP_KEY = { down = "up", up = "down", left = "right", right = "left" }
```

- [ ] **Step B2 — Failing test: jumping requires the opposite-gravity key.**
```lua
it("jumps only on the key opposite gravity (gravity up -> press down)", function()
  local heart = newHeart(); heart:setMode(Constants.HEARTMODE_BLUE)
  heart.gravityDirection = "up"; heart.grounded = true
  fakeInput.pressed = { up = true }            -- wrong key for up-gravity
  heart:update(1/60)
  assert_true(heart.vy >= 0, "pressing up must NOT launch when gravity is up")
  heart.grounded = true; fakeInput.pressed = { down = true }  -- correct key
  heart:update(1/60)
  assert_true(heart.vy < 0, "pressing down must launch away from up-gravity")
end)
```

- [ ] **Step B3 — Run it; confirm failure** (currently `up` triggers jump for all gravities).

- [ ] **Step B4 — Implement.** Replace the jump and jump-cut input checks:
```lua
local jumpKey = JUMP_KEY[self.gravityDirection] or "up"
local jumpPressed = Input:justPressed(jumpKey)
...
if Input:justReleased(jumpKey) then  -- variable jump cut, same key
```
Remove the hardcoded `"confirm"`/`"up"`. (If an accessibility confirm-jump is desired, gate it explicitly — BTS does not have it, so default to off.)

- [ ] **Step B5 — Run unit tests** → all pass, including existing slam-movement tests.

- [ ] **Step B6 — Visual check:** `SANS_AUTOPILOT=sans_bonestab1 SANS_AUTOPILOT_JUMP=0.7 love .` — confirm the soul jumps away from the wall in each gravity orientation the attack cycles through.

- [ ] **Step B7 — Commit.** `git commit -m "fix(heart): jump on the d-pad direction opposite gravity (BTS HeartJump)"`

---

## Package C — Bone-stab sound effects

**Symptom:** `sans_intro` (and other BoneStab users) lack the bone warning/stab sound.

**Root cause:** `bone_stab.lua` plays no audio. In BTS the warning + stab sounds live inside the BoneStab object: `Play "Warning"` on warn-spawn (`Battle.xml:4997-5002`), `Play "BoneStab"` when it pops out (`Battle.xml:5102-5108`). Regular `BoneV/BoneH` have **no** sound in BTS. SFX already exist: `warning`→`assets/audio/warning.ogg`, `boneStab`→`assets/audio/bonestab.ogg` (`assets_config.lua:125-128,141-144`).

**Files:** Modify `love2d/src/entities/bone_stab.lua`.

- [ ] **Step C1 — Play the warning SFX on spawn.** In `BoneStab.new`, `require("src.systems.audio")` and `Audio:playSfx("warning")`.
- [ ] **Step C2 — Play the stab SFX once at warn→stab transition.** In `:update`, when `self.timer` first crosses `self.warnTime`, `Audio:playSfx("boneStab")` guarded by a one-shot flag (`self.stabSoundPlayed`).
- [ ] **Step C3 — Visual/audio check:** `SANS_AUTOPILOT=sans_intro love .` and confirm the stab cadence has sound (logs / manual). SineBones stays silent (correct).
- [ ] **Step C4 — Commit.** `git commit -m "feat(audio): bone-stab warning + stab SFX (BTS)"`

---

## Package D — Music cut on black screen (multi/final)

**Symptom:** In `sans_multi1/2/3` and `sans_final`, music should STOP while the screen is black, then resume.

**Root cause:** `battle.lua:199-206` `setBlackScreen` toggles `self.blackScreen` and clears entities but never touches audio. BTS `BlackScreen` function pauses music on black (`Battle.xml:1572-1575`, "Set paused State 0") and resumes on restore (`Battle.xml:1593-1596`, "State 1"). Audio API already has `pauseMusic()`/`resumeMusic()` (`audio.lua:97-107`).

**Files:** Modify `love2d/src/states/battle.lua` (`setBlackScreen`).

- [ ] **Step D1 — Pause/resume in setBlackScreen.** On `enabled==true` also `Audio:pauseMusic()`; on `false` `Audio:resumeMusic()`.
- [ ] **Step D2 — Reconcile with the spare break.** The spare/break flow already calls `pauseMusic()`/`resumeMusic()` (`battle.lua:290,292`). Confirm a BlackScreen during sans_final/multi resumes the correct (megalovania) track and doesn't fight the break logic. If they can overlap, track intent with a small state flag.
- [ ] **Step D3 — Visual/audio check:** `SANS_AUTOPILOT=sans_multi1 love .` — confirm music gaps align with black frames.
- [ ] **Step D4 — Commit.** `git commit -m "fix(audio): pause music during BlackScreen frames (BTS multi/final)"`

---

## Package E — Platform texture (outline overlay)

**Symptom:** Platform textures wrong/missing across all platform attacks.

**Root cause:** `platform.lua:12` loads only `platform1.png` (solid fill) and tiles it. BTS platforms are TWO stacked sprites: `Platform1` solid body + `Platform2` rectangle **outline** at `Platform1.Y-4`, same width, drawn on top (`Battle.xml:2795-2801,2919-2923`). `platform2.png` exists in assets but is never loaded/drawn.

**Files:** Modify `love2d/src/entities/platform.lua` (assets already present).

- [ ] **Step E1 — Load `platform2.png`** alongside `platform1.png` (~line 10-16).
- [ ] **Step E2 — Draw the outline overlay.** In `draw()` (~line 95-117), after tiling the `platform1` fill, tile the `platform2` outline at `y-4`, same width. Match BTS layering.
- [ ] **Step E3 — Visual check:** `SANS_AUTOPILOT=sans_platforms1 SANS_AUTOPILOT_HOLD=right love .` — platforms show the body+outline look.
- [ ] **Step E4 — Commit.** `git commit -m "fix(platform): render platform2 outline overlay (BTS two-sprite platform)"`

---

## Package F — Gaster blaster: thickness, z-order, hitbox

**Symptoms:** Beams too thin; pass through their own heads / heads not in foreground; heads should render in front of the battle UI; platformblaster dodgeable by just staying on the ground; randomblaster heads off-screen + non-uniform beam disappearance.

**Root causes:**
1. **Thickness halved:** `gaster_blaster.lua:104` sets `beamScale = skullHeight/FRAME_H/2`. BTS target thickness is `35 * Height/ImageHeight` = `35 * scaleY` (`Battle.xml:5981`) — the `/2` makes beams exactly half-height, which is also why staying on the ground dodges platformblaster (the damaging band is half as tall).
2. **Z-order:** Port draws blasters in the unclipped entity pass (`battle.lua:484-488`) BEFORE the heart (`:491`) and BEFORE `battleUI:draw()` (`:496`). In BTS the entire CombatZone layer (blasters+beams+heart) sits ABOVE the Buttons/UI layer (`Layouts/BattleScreen.xml`: Buttons z=384 < CombatZone z=507), so heads/beams render over the UI. Within a blaster the head already draws after its beam (`:303-315`) — correct.

**Files:** Modify `love2d/src/entities/gaster_blaster.lua`, `love2d/src/states/battle.lua` (draw order).

- [ ] **Step F1 — Failing test for beam thickness.** Construct a blaster (stub `love.graphics`), set a known `skullHeight`, assert the computed beam thickness equals `35 * scaleY` (not half). If the thickness isn't cleanly unit-testable due to LÖVE coupling, instead assert on the `beamScale` field directly (`beamScale == scaleY`).
- [ ] **Step F2 — Fix thickness.** `gaster_blaster.lua:104` → `self.beamScale = self.skullHeight / FRAME_H` (drop `/2`). Re-check the beam anchor `BEAM_ANCHOR*beamScale` (`:273`) and head/beam alignment, since the anchor was tuned against the halved value; adjust the anchor constant so head and beam still line up.
- [ ] **Step F3 — Foreground draw order.** In `battle.lua` `drawArena`, draw the blaster entities AFTER `battleUI:draw()` so heads+beams sit in the foreground over the UI. Implement by splitting the unclipped pass: keep non-blaster unclipped entities where they are, then draw blasters in a final pass after the UI (e.g. an `entity.foreground` flag set on gaster blasters, drawn last).
- [ ] **Step F4 — Verify hitbox.** Hitbox is `baseSize*3/4` width (`gaster_blaster.lua:295`), matching BTS (`Battle.xml:6053`). With the thickness fix the visual now matches the hitbox. Confirm platformblaster is no longer dodgeable from the ground.
- [ ] **Step F5 — Visual checks:**
```bash
for a in sans_platformblaster sans_randomblaster1 sans_randomblaster2 sans_intro; do
  rm -rf ~/.local/share/love/sans-fight/shots
  SANS_AUTOPILOT=$a SANS_AUTOPILOT_TIME=10 SANS_AUTOPILOT_INTERVAL=0.5 love .
done
```
Expected: full-thickness beams; heads in front of UI; beam reaches across so ground isn't a free dodge.
- [ ] **Step F6 — Commit.** `git commit -m "fix(blaster): full beam thickness + foreground z-order over UI (BTS CombatZone layer)"`

---

## Package G — sans_intro: red zone outline + sine-bone geometry

**Symptoms:** Intro bones don't go high enough / path too high; the attack-zone boundary should be a single red rectangle outline ("un unique trait rectangle rouge").

**Root causes:**
1. **No red outline:** `combat_zone.lua:140-153` draws black fill + WHITE border rectangles; the red `combatzoneborder.png` is loaded (`:14-19`) but unused. BTS draws the zone boundary as the red border sprite (single red rectangle outline).
2. **Sine-bone band placement:** `attack_sequencer.lua:60-65` derives `topY = zy1+6`, a `+39` gap and `zy2-5` bottom via a port heuristic; BTS positions the columns relative to `CombatZone.BBox` with amplitude 28 (`Battle.xml:~4759-4838`, params from `c2-export/sans_intro.csv:22` = `20,-24,360,25`), so the gap path sits at a different vertical offset.

**Files:** Modify `love2d/src/entities/combat_zone.lua`, `love2d/src/systems/attack_sequencer.lua`.

- [ ] **Step G1 — Confirm border color scope.** Determine from BTS whether the red rectangle outline is intro-only or the always-on combat-zone border. (Inspect `Battle.xml` border draw + the intro CombatZoneResize.) Decide: global red border vs intro-gated. Default: render the loaded red border sprite as the zone outline; if BTS shows white normally, gate red to the intro/SineBones phase.
- [ ] **Step G2 — Render the red outline.** In `combat_zone.lua` draw (~138-153), replace the white fill border rects with the red `borderImage` stretched as a single rectangle outline (or `rectangle("line")` in red), per the scope decided in G1.
- [ ] **Step G3 — Re-derive SineBones geometry.** In `attack_sequencer.lua:60-65`, recompute `topY`, gap, amplitude (28) and bottom from the BTS `CombatZone.BBox`-relative formula so the bone band and gap height match. Validate against `c2-export/sans_intro.csv` params (`20,-24,360,25`).
- [ ] **Step G4 — Visual check:** `SANS_AUTOPILOT=sans_intro SANS_AUTOPILOT_TIME=10 love .` — single red rectangle outline; bones reach the correct height; gap path at the right level.
- [ ] **Step G5 — Commit.** `git commit -m "fix(intro): red zone outline + faithful sine-bone band geometry (BTS)"`

---

## Package H — FIGHT-gated progression + player-turn menu bones

**Symptoms:** (1) The fight advances to the final attack even if the player only heals/checks — progression must require FIGHTing. (2) During the player turn, bones must attack the heart at menu cursor positions: after the first attacks at top-left (FIGHT cursor), after the next at the bottom (4 action buttons), then across all 5 for the rest of the fight.

**Root cause / shared concept:** Both map to the BTS `HitAttempts` counter, which increments ONLY on a FIGHT swing (`Battle.xml:7442-7445`, DodgeState 3). Attack selection (`Battle.xml:1248-1393`) and menu-bone spawn gates (`Battle.xml:1420-1469`) both key off it. The port instead advances `TurnManager.index` on every `onAttackFinished` (`battle.lua:242`) regardless of action, and spawns no menu bones (`player_turn.lua` hides the heart, `:35`). Menu bones in BTS: `MenuBoneLeft` (top-left sweep, spawned when `HitAttempts>=4`, `Battle.xml:6166-6210,1420-1449`) and `MenuBoneBottom` (the 4 button X positions, `Battle.xml:6276-6471,1450-1469`); cleared by `MenuBonesOff` at attack start (`Battle.xml:537,6142-6157`). Port button positions: `battle_ui.lua:18` `BUTTON_X={32,184,344,496}`, `BUTTONS_Y=432`.

**Files:**
- Modify: `love2d/src/systems/turn_manager.lua`, `love2d/src/states/battle.lua`, `love2d/src/states/battle_phases/player_turn.lua`, `love2d/src/states/battle_phases/action_resolve.lua`, `love2d/src/ui/battle_ui.lua` (expose button bounds)
- Create: `love2d/src/systems/menu_bones.lua`
- Test: `love2d/tests/test_progression.lua` (new)

- [ ] **Step H1 — Failing test: only FIGHT advances progression.**
```lua
-- drive a fake battle: after an attack, perform ACT/Check then ITEM/heal,
-- assert the attack index did NOT advance; perform a FIGHT swing, assert it advanced.
```
Build against `TurnManager` + a minimal battle stub. Assert `turnManager:current().attack` is unchanged after non-FIGHT actions and advances after FIGHT.

- [ ] **Step H2 — Run it; confirm failure** (today any action advances).

- [ ] **Step H3 — Decouple advancement from attack-finish.** In `battle.lua:onAttackFinished` (line 229-244), stop calling `turnManager:advance()`. Instead route to `player_turn` without advancing. Introduce a `hitAttempts` counter on the battle.

- [ ] **Step H4 — Advance only on FIGHT.** In `player_turn.lua:doSwing` (when the player completes a FIGHT swing), increment `battle.hitAttempts` and advance the attack progression (load the next attack via the dialogue→attack path). Non-FIGHT actions (ACT/Check, ITEM, MERCY) return to `player_turn` WITHOUT loading the next attack (mirror the existing spare/out-of-range loop in `action_resolve.lua`).

- [ ] **Step H5 — Run unit tests** → progression test passes; existing tests still green.

- [ ] **Step H6 — Create `menu_bones.lua`.** A small system: spawn/update/draw/collide menu bones for the player turn. Two spawn modes keyed off `hitAttempts`:
  - top-left FIGHT-cursor sweep (`MenuBoneLeft`: created off the left edge ~y=270, oscillates per `Battle.xml:6208-6210`),
  - bottom button bones (`MenuBoneBottom`: aligned to `BUTTON_X={32,184,344,496}` at `BUTTONS_Y≈432`, travels per `Battle.xml:6384-6471`).
  Damage 1 on heart contact. Mirror BTS gating: top-left after the first attacks, bottom after the next, both for the rest (translate the `HitAttempts>=4` / `<15` / ranges from `Battle.xml:1420-1469` into the port's progression index — verify exact thresholds against the fight_script order).

- [ ] **Step H7 — Wire menu bones into the player turn.** In `player_turn.lua:enter`, keep the heart VISIBLE and movable (remove/condition `hideHeart=true` at `:35`), spawn menu bones per `battle.hitAttempts`, update + collide each frame, and clear them when the turn ends (BTS `MenuBonesOff` at attack start). Expose button bounds from `battle_ui.lua`.

- [ ] **Step H8 — Visual check:** Play NORMAL mode via autopilot sequence mode (`SANS_AUTOPILOT_MODE=normal`), confirm: healing/checking does not advance to new attacks; FIGHT does; menu bones appear at the correct positions per phase and can damage the heart.

- [ ] **Step H9 — Commit.** `git commit -m "feat(battle): FIGHT-gated progression + player-turn menu bones (BTS HitAttempts)"`

---

## Package I — Intro flow: "ready?" / "here we go" + deferred music

**Symptom:** Sans should say "ready?" and the player confirms to start; after the first attack he says "here we go", player confirms, and ONLY THEN does the music start.

**Root cause:** Port starts turn-1 attack immediately in `startBattle` (`battle.lua:155-171`, no gate) and starts megalovania the instant the intro attack finishes (`battle.lua:231-234`). No confirmation beats. (Strings are authored to the owner's BTS spec — not in the local export.)

**Files:** Modify `love2d/src/states/battle.lua`, `love2d/src/states/battle_phases/sans_dialogue.lua` (or a tiny new `intro_confirm` phase), `love2d/src/data/fight_script.lua` (store the two Sans lines, speaker = "sans").

- [ ] **Step I1 — "ready?" gate before the intro attack.** Before loading `sans_intro`, show a Sans-bubble line "ready?" and wait for `Input:justPressed("confirm")`; on confirm, proceed to the intro attack. Reuse `sans_dialogue` with a Sans-attributed line (Package J adds speaker support) or add a minimal `intro_confirm` phase.
- [ ] **Step I2 — "here we go" gate + deferred music.** In `onAttackFinished`, when the just-finished turn is the intro (`turnManager:isIntro`), instead of starting music immediately (line 231-234), show Sans bubble "here we go." and wait for confirm; start `Audio:playMusic("megalovania", true)` only in that beat's completion handler. Keep the `musicStarted` guard.
- [ ] **Step I3 — Visual check:** `SANS_AUTOPILOT_MODE=normal love .` with a scripted confirm pulse — verify the two gates appear, the music starts only after "here we go" is confirmed.
- [ ] **Step I4 — Commit.** `git commit -m "feat(intro): 'ready?' + 'here we go' confirm gates, music starts after here-we-go (BTS)"`

---

## Package J — Dialogue attribution: narrator box vs Sans bubble

**Symptom:** Everything is rendered as Sans speech; BTS separates a narrator (white "* ..." box text) from Sans's spoken lines.

**Root cause:** `fight_script.lua` stores one flat `dialogue` string per turn with no speaker; `sans_dialogue.lua:19-41` always renders it in a Sans bubble above Sans. The "* ..." InfoText lines are narrator in BTS (`Battle.xml:1209-1387` set `CombatZone.InfoText`, white box text in the zone), while Sans speaks only specific lines (ready/here we go from Package I, and spare/ending — `RPGText.xml:168-272`, `Battle.xml:1414-1417,1482-1483`).

**Files:** Modify `love2d/src/data/fight_script.lua`, `love2d/src/states/battle_phases/sans_dialogue.lua`, `love2d/src/states/battle.lua` (dialogue routing). `dialogue.lua` already supports both bubble and box-anchored rendering (used by `action_resolve.lua`).

- [ ] **Step J1 — Add a `speaker` field** to each `fight_script` entry: default `"narrator"` for the "* ..." lines; `"sans"` for any Sans-spoken line. (Existing inter-turn lines are all narrator; Sans lines come from Package I + spare/ending.)
- [ ] **Step J2 — Branch rendering by speaker.** In `sans_dialogue.lua` / the routing in `battle.lua:onPlayerActionDone` (`:253-264`): narrator lines render as white box text anchored in the combat zone (reuse `action_resolve`'s `DLG_X/DLG_Y` path); Sans lines render in the bubble above Sans (current behavior).
- [ ] **Step J3 — Visual check:** Play NORMAL; confirm "* You felt your sins crawling..." shows as narrator box text (not a Sans bubble), and Sans's own lines show in his bubble.
- [ ] **Step J4 — Commit.** `git commit -m "fix(dialogue): render narrator '*' lines as box text, Sans lines in bubble (BTS)"`

---

## Package K — sans_final: ending animation (+ verify side-scroller)

**Symptoms:** "Le side scroller n'a toujours aucun obstacle" (expected fixed by Package A — verify); "Absence d'animation de fin" (the final knockout/sleep sequence is missing).

**Root cause:** The side-scroller obstacle absence is the Package A culling bug (bones spawned off-edge in the wide box were destroyed at spawn) — verify after A. The ending animation (Sans's final sleep/defeat beat after `sans_final` + the finishing FIGHT) is not implemented; `onAttackFinished` just sets `sansAsleep` and goes to `player_turn` (`battle.lua:236-240`).

**Files:** Modify `love2d/src/states/battle.lua`, `love2d/src/entities/sans.lua`, possibly `battle_phases/ending_victory.lua`. Needs a short investigation of the exact BTS ending sequence.

- [ ] **Step K1 — Verify side-scroller obstacles after Package A.** `SANS_AUTOPILOT=sans_final SANS_AUTOPILOT_TIME=40 love .` — confirm the wide side-scroller section now shows bones. If still empty, debug the specific `BoneVRepeat`/`BoneH` rows in `sans_final.csv` against culling.
- [ ] **Step K2 — Investigate the BTS ending.** From `Battle.xml` (the asleep/`SansAsleep`/win path near `1414-1483` and `SansAnimation Tired`/`Idle`) and `sans_final.csv:212-213` (`SansAnimation,Tired`; `EndAttack`), determine the exact ending beat: Sans's tired/sleep animation, the finishing FIGHT connecting, and the victory transition. (Owner offered a full BTS recording — request it here if the sequence is ambiguous.)
- [ ] **Step K3 — Implement the ending animation** matching BTS: after `sans_final`, Sans plays the tired/asleep animation; the finishing FIGHT connects (already partially handled via `sansAsleep`), then the victory sequence. Reuse `ending_victory.lua`.
- [ ] **Step K4 — Visual check** of the full final sequence.
- [ ] **Step K5 — Commit.** `git commit -m "feat(final): Sans ending animation + verified side-scroller obstacles (BTS)"`

---

## Per-attack tester feedback → package map

| Attack | Tester note | Package |
|--------|-------------|---------|
| sans_intro | bones not high enough; single red rectangle outline; missing bone sound; path too high; blaster beams too thin + heads must be foreground | G (zone/bones), C (sound), F (blaster) |
| sans_bluebone | correct | — |
| sans_bonegap1 / 1fast / 2 | loop problem | A |
| sans_boneslideh | loop problem (stops later in original) | A |
| sans_boneslidev | loop problem | A |
| sans_bonestab1 / 2 / 3 | jump key not tied to gravity | B |
| sans_multi1 / 2 / 3 | music should cut between mini-attacks (black screen) | D |
| sans_platformblaster / fast | loop problem; platform texture; beam too thin (ground = safe); beam through heads | A, E, F |
| sans_platforms1 | last bone arrives too late; platform texture | A, E |
| sans_platforms2 | bone floor stops too early; platform texture | A, E |
| sans_platforms3 | loop problem; platform texture | A, E |
| sans_platforms4 / 4hard | bone loop problem; platform texture | A, E |
| sans_randomblaster1 / 2 | heads off-screen; thin lasers through heads; non-uniform disappearance; heads must be foreground | F |
| sans_spare | nothing (not an attack) | — |
| sans_final | inherits bonestab + boneslidev + blaster + music issues; side-scroller has no obstacle; missing ending animation | B, A, F, D, K |
| Combat flow | "ready?" then "here we go" gates + deferred music | I |
| Dialogue | narrator vs Sans separation | J |
| Player turn | menu bones at cursor positions; progress only by FIGHTing | H |

---

## Self-review notes

- **Spec coverage:** every tester bullet maps to a package in the table above. The two cross-cutting root causes (off-screen culling for all "loop"/timing/side-scroller items; `hitAttempts` for progression + menu bones) are each fixed once and reused.
- **Reference baseline:** BTS, confirmed with owner. Intro strings authored to spec; ending animation may need the owner's BTS recording (flagged in K2).
- **No CSV edits:** all attack fixes are interpreter/entity/render-layer; `love2d/attacks/*.csv` and `c2-export/*` stay untouched.
- **Verification:** logic changes (culling A, jump B, progression H, music D) have unit tests; rendering/flow changes are verified via the autopilot screenshot harness.
- **Line numbers** are from the round-2 investigation and will drift as edits land — locate by symbol, not raw line.
