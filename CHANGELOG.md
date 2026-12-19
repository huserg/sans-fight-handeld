# Changelog

All notable changes to this project will be documented in this file.

## [2.7.4] - 2026-12-19

### Fixed

- The FIGHT target board narrows and fades out over 0.4s as the attack starts,
  as in the original, instead of vanishing at once.

## [2.7.3] - 2026-12-18

### Fixed

- The end of the final attack plays: Sans throws the soul against each wall in
  turn, tiring as he goes. Delays given as a variable ($Wait1) were read as 0,
  so the whole slam loop ran in one frame.
- Sans starts sweating on the break turn and keeps sweating through phase 2.
- The MISS text fades after its timeout during the menu instead of staying on
  screen.

## [2.7.2] - 2026-12-18

### Fixed

- The menu reopens on the button chosen last turn (ITEM after a heal), as in the
  original, instead of always on FIGHT.
- Sans's sweat shows one level frame on top of his skull. The whole sprite sheet
  of three frames was drawn above the head, doubling its outline.

## [2.7.1] - 2026-12-18

### Fixed

- Blaster beams hit when they overlap the soul's 4x4 hitbox, as in the original,
  instead of only when they cover its centre. The beams were 2px too lenient on
  each side.

## [2.7.0] - 2026-12-18

### Changed

- The ending follows the original: after the final attack the menu stays off,
  Sans says "huff... puff..." then "alright, i guess you win." and the game
  returns to the main menu. The extra FIGHT turn and the 9999 hit are gone.

### Fixed: gameplay

- Karma keeps draining during the menu turn, as in the original.
- Menu bones keep moving and hitting across the whole battle loop, and the left
  one swings on the original timing (sine in degrees). They leave the screen
  when the attack starts instead of vanishing.
- Gaster blasters that spawn on their target face it at once. In the multi
  attacks they no longer turn from 90 degrees first, which delayed their shots.
- Blaster positions and angles are truncated to integers like the original.

### Fixed: visuals

- The final attack's side-scroller: Sans runs left at the original speed,
  speeding up, and wraps from the left edge back to the right.
- Bone stabs are drawn as long bones tiled between their caps, and the warning
  is one red frame instead of a grid of small squares.
- Sub-menu entries start 32px right of the soul, so it no longer covers the
  asterisk.
- Line breaks in Sans's bubble and other sprite-font text start a new line.

## [2.6.1] - 2026-12-18

### Fixed

- Menu bones use the original 14x44 sprite placed by its top-left corner. The
  left one sat 25px too high and stuck out over the top of the menu box.

## [2.6.0] - 2026-12-18

### Fixed: gameplay

- Attacks follow the original order: each turn plays the next attack of the
  phase whatever the menu action, and FIGHT swings only move to the break, the
  second phase and the final.
- The intro runs straight away, then opens the menu with "You feel like you're
  going to have a bad time." The music starts there.
- Menu bones no longer hit a hidden soul and never take the last HP.
- Every HeartMode change faces the soul down again with gravity, so the final no
  longer keeps a sideways gravity after a slam.
- Bullets left from an attack are removed when it ends.

### Fixed: visuals

- Sans speaks in the original bubble to his right, typed letter by letter, and
  the attack waits for confirm before going on.
- Sans rests with his hands in his pockets (legs and torso) with the Idle,
  HeadBob and Tired bobs, and stands 16px above the box.
- The box and the soul stay hidden until the intro shows them.
- The menu text follows KR and the FIGHT count like the original.
- The HUD reads `CHARA   LV 19`.

## [2.5.0] - 2026-12-17

Checked tick by tick against the original with a frame-exact trace harness
(docs/comparison/TRACE-2026-12-17.md).

### Fixed: gameplay

- Bones are anchored at their top-left corner like the original 9-patches.
  They sat 5px off on their thin axis, hitbox included.
- Contact damage hits at most one bone and one beam per tick, with the original
  4x4 soul hitbox. A bullet worth 3+ karma gives only 2 after its first hit.
- Attack timeline runs due lines before adding the frame time, so waits end on
  the original tick.
- The final's sine corridor works again (`pi` is predefined in the VM).
- Jumps leave the floor at full speed (no gravity on the jump tick).
- Gaster Blaster beams start at the mouth instead of extending behind the skull,
  and blasters spin in from 90 degrees.
- A slam hits the wall for 1 HP (never the last one) and only at 330 px/s or more.

### Fixed: sound

- Blaster charge and blast restart their previous sound and play at rate 1.2.
  The blast plays both GasterBlast layers.
- The `Sound` opcode honours its playback rate.
- A hard slam plays Slam and PlayerDamaged.

### Fixed: visuals

- Sans's head uses the original frames and order, and BlueEye flickers.
- The battle box frame is white, as in the original.
- Screen shake on blasts and hard slams.
- Gaster beams taper into the skull with the GasterBlast2/3 layers.
- Platforms and bones are drawn as 9-patches: no seam every 16px, and short
  bones keep their real length.

## [2.4.0] - 2026-08-15

### Fixed — Sans presentation

- **Dodge:** a FIGHT swing now makes Sans slide aside and back (BTS SansLegs
  DodgeState: 320->220 over 0.4s sine, 1.1s hold, 0.4s cosine return, degrees);
  the dodge MISS appears mid-dodge at (272,50) with a 1.5s timeout and the next
  attack starts once he is back (1.9s swing timeline).
- **Body poses:** SansBody poses are now the original per-frame animations
  (HandDown/HandUp/HandRight/HandLeft, played once at 15 fps holding the last
  frame) with the skull pinned to each frame's "Head" image point — including
  the per-frame head bob on the hand poses. The resting idle gets the original
  head micro-sway (-sin(720*t/1.2)*0.4). Frames ship in assets/sprites/sansbody/.
- **Strike slash:** the 6 frames now pivot around their C2 hotspots instead of
  being centered, so the slash sweeps like the original.
- **Bone tints:** exact original colors (blue 7.84/66.27/100, orange
  100/62.74/25.09 — Battle.xml Attack9Patch Tint).

### Build

- `scripts/build.sh port [version]` assembles the PortMaster port zip
  (dist/release/sansfight-port-v<V>.zip) from love2d/ + portmaster/; the port
  skeleton (Sans Fight.sh, port.json, sansfight.gptk) now lives in portmaster/.

### Fixed — UI / menu fidelity overhaul

All grounded in the C2 source (`Event sheets/Battle.xml`, `Layouts/BattleScreen.xml`,
caproj); full audit in `docs/comparison/UI-CHECK-2026-08-14.md`.

- **FIGHT flow:** enemy list ("* Sans") precedes the target board; the Target
  renders at its native 548x117 centered at (320,320); the choice bar (14x128,
  frame 1 of its sheet) sweeps ONCE at 360 px/s from a random side — letting it
  pass is an automatic MISS that starts the attack without advancing
  progression. On a swing the bar blinks (2-frame anim) and the 6-frame Strike
  slash plays at (320,128) scale 1.5. MISS is a static grey (75%) DamageFont at
  (272,76) with a 1s timeout that persists into the attack.
- **Box text:** narrator flavor, ACT-Check and item messages render as plain
  white DefaultFont scale-2 text at (48,272) with the 1/30s typewriter — no
  speech bubble. Flavor text now types out during the player menu (BTS
  MenuBattle InfoText) instead of a modal step before the attack; Sans-spoken
  lines keep the bubble.
- **Menus:** the soul is the menu cursor everywhere — on the selected button's
  heart point (+16,+21) and on sub-menu entries (+8,+12), drawn above the UI
  and always red in menus; MenuBoneLeft can now actually hit it. Sub-menus use
  the original 2x2 grid (64/320 x 272/304), "* <label>", DefaultFont scale 2.
  Inventory is the original 8 items (Pie, I.Noodles, Steak, 5x L. Hero; short
  names, full names in the eat message with the DB heal value), paged 4 per
  page with the "PAGE n" label at (384,336); items are deleted when eaten.
  Spare consumes the turn silently (dunked ending at the spare offer kept);
  the invented "Flee" option is gone. Button highlights reset during attacks;
  menu navigation SFX plays again (menuCursor key casing).
- **HUD:** original metrics — "CHARA LV19" BattleFont scale 3 at (32,402), HP
  and KR label sprites at (224/377,406), 110x21 bar at (256,400) whose yellow
  fill shows raw HP with the purple KR segment overlaying the doomed portion,
  and the readout at (416,400) shows raw HP zero-padded, magenta while KR>0.
  Buttons use their real 110x42 frames; combat-zone resize speed back to 480.
- **Sans:** body frames anchor by their C2 bottom hotspot (feet at y=224) and
  the skull pins to the current frame's "Head" image point, fixing the
  detached/offset head in HandUp/HandRight/HandLeft poses; sweat follows the
  skull.

### Fixed

- **BoneStab rise animation (sans_intro and bonestab attacks):** the stab wall is
  now a tiled NinePatch sized `zone width x Distance+8` that slides out of the
  border at `Distance*10` px/s, stays, then retracts, with the hitbox following
  the moving body — matching `Event sheets/Battle.xml` (BoneStabV/H creation and
  tween). Previously a single 24px row of tiles was drawn statically while an
  invisible full-depth hitbox appeared instantly, so the intro bones never rose
  to their 54px height. The warning is now the tiled overlay strip inset 8px
  from the zone edge (original BoneStabWarn sizing) instead of edge markers.
  Bone stabs also deal their original KR 6 (was 1). Covered by
  `tests/test_bone_stab.lua`.

## [2.3.0] - 2026-06-22

### Fidelity overhaul (tester round 2)

Each change is grounded in the Bad Time Simulator Construct 2 source
(`Event sheets/Battle.xml`); attack CSVs are unchanged (the fixes are all at the
interpreter / entity / render layer). Plan in
`docs/superpowers/plans/2026-06-18-fidelity-tester-r2.md`.

- **Attack lifecycle / the "loop" bug (A):** bones and platforms are now culled at
  the layout edge per travel direction (640x480) instead of a too-tight box that
  killed wide `*Repeat` walls at spawn; `EndAttack` no longer wipes in-flight
  projectiles (cleared when the next attack loads). Fixes the truncated/abrupt
  streams across bonegap/boneslide/platforms/platformblaster, platforms1/2 timing,
  and the empty sans_final side-scroller.
- **Gravity-relative jump (B):** in blue mode the jump (and variable-jump cut) now
  triggers on the d-pad direction opposite gravity, not a hardcoded up/confirm.
- **Bone-stab SFX (C):** the warning and stab sounds play from the BoneStab entity
  (sans_intro and others were silent).
- **Music on black screen (D):** megalovania pauses during BlackScreen frames and
  resumes after (sans_multi / sans_final gaps).
- **Platform texture (E):** the Platform2 outline overlay is drawn over the body,
  matching the original two-sprite platform.
- **Gaster blasters (F):** full beam thickness (the beam was half-height, making
  platformblaster dodgeable from the ground); blaster heads and beams render in the
  foreground over the battle UI (BTS CombatZone layer above the Buttons layer).
- **Intro zone + bones (G):** the combat-zone border is drawn with the red border
  sprite (it was wrongly hardcoded white); sine-bone intro geometry verified faithful.
- **FIGHT-gated progression (H):** the attack sequence advances only on a FIGHT
  swing; healing/checking no longer walks the fight to the final attack.
- **Player-turn menu bones (H):** bones attack the soul at the menu cursor
  positions (top-left FIGHT cursor, then the action-button row), gated by the
  HitAttempts progression as in the original.
- **Intro flow (I):** Sans says "ready?" (confirm to start) and "here we go."
  (confirm after the intro) before the music starts; the first real attack
  (sans_bonegap1, "sins crawling") now plays instead of being skipped.
- **Dialogue attribution (J):** narrator "* ..." lines render as the white
  combat-zone text box; only Sans-spoken lines use the speech bubble.
- **Final ending (K):** sans_final ends with the faithful beats - Sans tired,
  music stops, "huff... puff...", the finishing hit, "alright, i guess you win.",
  then back to the menu (replacing an out-of-context invented monologue).

## [2.2.1] - 2026-06-18

### Fixed

- **Gravity / slam attack movement:** the soul could no longer be steered while
  Sans slammed it around (the "gravity" attack). The port treated a slam as an
  exclusive mode (`updateSlam`) that took over the update loop and ignored all
  input, gravity and jumping until the soul hit a wall. The C2 original
  (`Event sheets/Battle.xml`, "SansSlam") only sets the gravity-axis velocity to
  `MaxFallSpeed` and flags the soul as slammed; the normal blue-mode physics keep
  running, so the player can still dodge perpendicular mid-slam. Reworked `slam`
  to match: it launches the soul along the gravity axis and the regular blue-mode
  update handles the flight, with the slam resolving (pin + optional impact
  damage) on wall contact in `checkGroundCollision`. Added `test_player_heart`
  covering mid-slam steering, wall pinning, and post-slam sliding.

## [2.2.0] - 2026-06-17

### Fidelity overhaul (tester round 1: R1-R9)

Each change is grounded in the original Construct 2 source (`Event sheets/Battle.xml`).
Full analysis in `docs/comparison/CATALOG.md`; plan in
`docs/superpowers/plans/2026-06-16-fidelity-tester-r1-r9.md`.

- **Damage / karma (R1):** per-frame contact damage (0.033s gate) with the KR "inertia"
  bar — karma accumulates on hits, is capped at `min(40, HP-1)`, and drains real HP on a
  5-tier curve (faster as KR grows). Fixes the HP bar that appeared to refill itself.
- **Blue-soul physics (R2):** original gravity curve (540/180/450/180 by fall speed),
  additive jump impulse 180, jump-hold cutoff 30, max-fall 750, perpendicular-axis control.
  Heavier, floatier arc matching the original.
- **Gravity direction + side-scroller (R3):** SansSlam now sets the soul's gravity
  direction; the soul rotates and falls toward it; the final side-scroller is supported.
- **Loop timing (R4):** verified (regression test) that the trailing `EndAttack` delay is
  honoured; the "cut short" feel is tracked to bone lifetime for round 2.
- **Gaster blasters (R5):** correct size scaling (2x/3x), screen-long beam with grow/hold/
  decay lifecycle and pulse, charge + fire sounds, recoil; beam damage routes through the
  karma model (dmg 1 / karma 10).
- **Blue / orange bones (R6):** blue bones only hurt while the soul moves; orange only while
  it is still — gated on real soul velocity, not button state.
- **Audio / music (R7):** Megalovania starts at the end of the intro, pauses at the break,
  resumes for the real battle.
- **Sans sprite (R8):** head stays attached on all poses; idle no longer clobbers held
  poses; scroll/pose state resets per attack (no more "falling apart" during gravity attacks).
- **Cosmetic / content (R9):** clean platform tiling; per-turn dialogue replaced with
  verbatim Bad Time Simulator text; Undertale-style final hit added.

## [2.1.1] - 2026-06-15

### Fixed (attack fidelity vs. the Construct 2 original)

Source-level audit of the port's opcode interpreter against the original
`Event sheets/Timeline.xml` + `Battle.xml`. The VM, sequencer and timing model were
confirmed faithful; the divergences below were in the opcode handlers and setup.
Full analysis in `docs/comparison/CATALOG.md`.

- BoneVRepeat / BoneHRepeat placement: repeated bones are now offset along their
  travel axis (`StartX - cos(dir*90)*spacing*i`, `StartY - sin(dir*90)*spacing*i`) as
  in the original, instead of always offsetting on +X. Affects every attack using
  BoneVRepeat (59 call sites).
- PlatformRepeat placement: same axis/sign fix.
- Platform reverse/bounce: a reverse platform now ping-pongs inside the combat zone
  (flipping 0<->2 / 1<->3 at the edges) instead of negating its speed once and flying
  off-screen. Restores the rideable platforms in the platform attacks.
- SineBones: reimplemented to the original formula (fixed 39px gap, sine amplitude 28
  at frequency i/3, columns entering from the zone edge by spacing*i).
- SansSlam: now forces the soul into blue (gravity) mode before slamming.
- Horizontal bones are no longer clipped to the combat zone (original keeps `BoneH` on
  the unclipped layer); vertical bones stay clipped.
- Combat-zone default is now the original menu box (33,251,608,391) instead of a small
  centered square, so attacks that skip their own resize play in the correct area.
- PortMaster launcher (`sansfight/launch.sh`) is now portable across firmwares and CPU
  architectures: it resolves the control folder, reads `$DEVICE_ARCH`, runs
  `love.$DEVICE_ARCH` from the PortMaster `love_11.5` runtime, logs to `run.log`, and
  prints a clear message when the runtime is missing instead of crashing silently. (The
  previous launcher hardcoded the aarch64 path, which crashed on other devices / when the
  runtime wasn't installed.)

### Changed

- Player level now reads LV 19 (the genocide Sans fight), was LV 1.
- Sans's idle pose holds the arms-down frame instead of cycling to HandUp, so he no
  longer appears to gesture continuously while idle.
- HP/KR readout matches the original: persistent `KR` label before the value, bar width
  110 (`floor(MaxHP*1.2)`), and the HP value zero-padded to two digits ("92 / 92").

## [2.1.0] - 2026-06-14

### Added (Normal Mode)
- Turn-based fight: player menu (FIGHT/ACT/ITEM/MERCY), Sans dialogue per
  turn, the full 25-turn attack order, damage numbers
- Endings: game over (heart shatter), get dunked on, victory; Practice HP floor
- Variable jump height in blue mode (hold to jump higher)

### Added (Attack VM)
- Attack CSV virtual machine: variables ($Name), labels, 10 jump opcodes,
  13 math opcodes, GetHeartPos
- `src/systems/attack_vm.lua` - Pure-Lua VM module
- Headless test suite (`love2d/tests/`, run with `lua5.4 tests/run_tests.lua`)

### Fixed
- Attack timing: the CSV time column is now treated as a relative delay
  (previously absolute, which broke multi-wave attacks)
- TLPause now blocks execution; TLResume fires when the combat zone
  resize completes instead of instantly
- Attack status indicators now reflect actually implemented commands

### Fixed (Layout)
- Vertical bones are anchored by their top edge (matching the original
  CSV convention), so they no longer poke above the combat zone
- Bottom menu buttons use the correct 112x44 frames at the original
  positions (32/184/344/496), spanning the full width
- Sans is centered above the combat zone at the original 2x scale, with
  the head correctly attached to the jacket collar
- Bone bullets are clipped to the combat zone instead of spilling past it

### Added (Bones & Platforms)
- BoneVRepeat/BoneHRepeat now spawn Count bones spaced by Spacing (they
  previously crashed by calling a nonexistent setGap)
- Platform and PlatformRepeat: moving platforms the heart can land on and
  ride in blue mode
- Unlocked attacks: bonegap1(fast), boneslideh/v, multi1, platforms1-4(hard),
  platformblaster(fast) (17 of 24 attacks now fully playable)

### Added (Stab, Sine, Sans)
- BoneStab: wall of bones that pops from a side (warning, stab, retract)
- SineBones: moving wall of bones with a sine-wave gap
- Sans animation commands (Head/Body/Torso/Sweat/X/Animation/Repeat)
- SansSlam heart-slam mechanic with SansSlamDamage toggle
- HeartMaxFallSpeed and CombatZoneSpeed setters
- All 24 attacks now report ready and run without errors

### Unlocked Attacks
- sans_bonegap2, sans_multi1, sans_randomblaster1, sans_randomblaster2

## [2.0.0] - 2025-12-13

### Added (Love2D Port)
- Full Love2D game engine port for better performance
- Dialogue system with speech bubbles and typewriter effect
- Centralized audio system (SFX + music support)
- Attack sequencer for CSV-based attack patterns
- Attack status indicators in Single Attack menu (ready/partial/not ready)
- Scrollable menu for long attack lists
- Gaster Blaster with beam collision detection
- Combat zone resize animations
- Heart teleportation support
- Blue soul mode with gravity and jumping

### Core Systems
- `src/systems/audio.lua` - Centralized audio management
- `src/systems/attack_parser.lua` - CSV attack file parser
- `src/systems/attack_sequencer.lua` - Timeline-based attack execution
- `src/ui/dialogue.lua` - Speech bubble system

### Test States
- Dialogue Test - Test speech bubbles with Sans quotes
- Audio Test - Test all SFX and music

### Supported Attack Commands
- HeartMode, HeartTeleport
- CombatZoneResize, CombatZoneResizeInstant
- BoneV, BoneH, BoneVRepeat, BoneHRepeat
- GasterBlaster
- Sound effects
- TLPause, TLResume
- EndAttack

### Known Limitations
- Some attack commands not yet implemented (BoneStab, SineBones, Platform)
- Sans character animations not yet implemented

## [1.0.1] - 2025-12-09

### Added
- `c2-export/` folder with C2 runtime files for standalone builds
- Build script now works out of the box without external dependencies

### Changed
- Renamed project to `sans-fight-handeld`
- Updated build output folder to `sans-fight-handeld`
- Updated installation path to `/userdata/roms/jsgames/`
- Package name and repository URL updated

### Optimized
- Resolution reduced from 640x480 to 320x240 for better performance
- Removed all console.log statements
- Removed debug monitoring code

## [1.0.0] - 2025-12-09

### Added
- JSGameLauncher port for Knulli/Batocera handheld devices
- Canvas 2D rendering (WebGL disabled for Mali GPU compatibility)
- Gamepad support via keyboard mapping
- Build script for generating release packages

### Changed
- Initial resolution: 640x480
- Canvas 2D rendering for Mali GPU compatibility

### Known Limitations
- No audio (stub implementation)

---

## Original Project History

### Previous Updates (from jcw87/c2-sans-fight)

- Orange bones support
- Platform gravity improvements
- Practice mode
- Gaster Blaster hitbox accuracy
- Screen shake and final attack slam
- Touch controls (mobile)
- Custom attacks documentation
- Various bug fixes and accuracy improvements
