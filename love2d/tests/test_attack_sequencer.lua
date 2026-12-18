local Stubs = require("tests.stubs")
Stubs.install()

local AttackParser = require("src.systems.attack_parser")
local AttackSequencer = require("src.systems.attack_sequencer")

local function makeSequencer(csv)
    local battle = Stubs.makeBattle()
    local sequencer = AttackSequencer.new(battle)
    local events, labels = AttackParser.parseCSV(csv)
    sequencer:loadProgram(events, labels)
    return sequencer, battle
end

describe("AttackSequencer delays", function()
    it("treats the time column as a delay after the previous line", function()
        Stubs.FakeBone.spawned = {}
        local sequencer = makeSequencer(
            "0.5,BoneV,100,300,30,0,180\n" ..
            "0.3,BoneV,200,300,30,0,180\n" ..
            "0,EndAttack,,\n")

        sequencer:update(0.5)
        assert_eq(#Stubs.FakeBone.spawned, 0, "a frame's time counts from the next frame")
        sequencer:update(0.3)
        assert_eq(#Stubs.FakeBone.spawned, 1, "first bone once 0.5s have elapsed")
        sequencer:update(0.1)
        assert_eq(#Stubs.FakeBone.spawned, 2, "second bone 0.3s after first")
        assert_true(sequencer:isFinished())
    end)

    it("reads a $variable in the time column (sans_final slam loop $Wait1)", function()
        Stubs.FakeBone.spawned = {}
        local sequencer = makeSequencer(
            "0,SET,Wait,0.5,,\n" ..
            "$Wait,BoneV,100,300,30,0,180\n" ..
            "0,EndAttack,,\n")

        sequencer:update(0.3)
        sequencer:update(0.1)
        assert_eq(#Stubs.FakeBone.spawned, 0, "still waiting on $Wait")
        sequencer:update(0.1)
        sequencer:update(0)
        assert_eq(#Stubs.FakeBone.spawned, 1)
    end)

    it("runs due lines before adding the frame time, like the original Timeline", function()
        Stubs.FakeBone.spawned = {}
        local sequencer = makeSequencer(
            "0.5,BoneV,100,300,30,0,180\n" ..
            "0,EndAttack,,\n")
        sequencer:update(0.25)
        sequencer:update(0.25)
        assert_eq(#Stubs.FakeBone.spawned, 0, "not on the frame that reaches 0.5s")
        sequencer:update(0.25)
        assert_eq(#Stubs.FakeBone.spawned, 1, "on the following frame")
    end)

    it("executes several zero-delay lines in one frame", function()
        Stubs.FakeBone.spawned = {}
        local sequencer = makeSequencer(
            "0,BoneV,100,300,30,0,180\n" ..
            "0,BoneV,120,300,30,0,180\n" ..
            "0,BoneV,140,300,30,0,180\n" ..
            "0,EndAttack,,\n")
        sequencer:update(0.016)
        assert_eq(#Stubs.FakeBone.spawned, 3)
        assert_true(sequencer:isFinished())
    end)

    it("finishes when running past the last line without EndAttack", function()
        local sequencer = makeSequencer("0,SET,A,1\n")
        sequencer:update(0.016)
        assert_true(sequencer:isFinished())
    end)

    it("honours a trailing EndAttack delay (long/looping attacks)", function()
        -- A wall spawned in one tick, then a 7s delay before EndAttack during
        -- which the bones fly across; the attack must not finish early.
        local sequencer = makeSequencer(
            "0,BoneV,200,300,30,0,180\n" ..
            "7,EndAttack,,\n")

        local elapsed = 0
        while elapsed < 6.9 do
            sequencer:update(0.1)
            elapsed = elapsed + 0.1
        end
        assert_true(not sequencer:isFinished(), "not finished before the 7s delay elapses")

        for _ = 1, 3 do sequencer:update(0.1) end
        assert_true(sequencer:isFinished(), "finished once the 7s delay elapses")
    end)
end)

describe("AttackSequencer pause semantics", function()
    it("TLPause blocks execution until the zone resize completes", function()
        Stubs.FakeBone.spawned = {}
        local sequencer, battle = makeSequencer(
            "0,CombatZoneResize,133,251,508,391,TLResume\n" ..
            "0,TLPause,,\n" ..
            "0,BoneV,100,300,30,0,180\n" ..
            "0,EndAttack,,\n")

        sequencer:update(0.016)
        assert_eq(#Stubs.FakeBone.spawned, 0, "paused while resizing")

        sequencer:update(0.016)
        assert_eq(#Stubs.FakeBone.spawned, 0, "still paused")

        battle.combatZone.resizing = false
        sequencer:update(0.016)
        assert_eq(#Stubs.FakeBone.spawned, 1, "resumed after resize finished")
        assert_true(sequencer:isFinished())
    end)
end)

describe("AttackSequencer VM integration", function()
    it("substitutes $vars into spawn handler params", function()
        Stubs.FakeBone.spawned = {}
        local sequencer = makeSequencer(
            "0,SET,X,250\n" ..
            "0,SET,Speed,180\n" ..
            "0,BoneV,$X,300,30,0,$Speed\n" ..
            "0,EndAttack,,\n")
        sequencer:update(0.016)
        assert_eq(#Stubs.FakeBone.spawned, 1)
        assert_eq(Stubs.FakeBone.spawned[1].x, 255)
        assert_eq(Stubs.FakeBone.spawned[1].vx, 180)
    end)

    it("runs a counted loop to completion (Loops.csv pattern)", function()
        Stubs.FakeBone.spawned = {}
        local sequencer = makeSequencer(
            "0,SET,LoopVar,5\n" ..
            "0,:StartLoop,,\n" ..
            "0,JMPZ,EndLoop,$LoopVar\n" ..
            "0,SUB,LoopVar,$LoopVar,1\n" ..
            "0,BoneV,100,300,30,0,180\n" ..
            "0,JMPABS,StartLoop,\n" ..
            "0,:EndLoop,,\n" ..
            "0,EndAttack,,\n")
        sequencer:update(0.016)
        assert_eq(#Stubs.FakeBone.spawned, 5, "loop body ran 5 times")
        assert_true(sequencer:isFinished())
    end)

    it("respects delays on lines reached by backward jumps", function()
        Stubs.FakeBone.spawned = {}
        local sequencer = makeSequencer(
            "0,SET,LoopVar,2\n" ..
            "0,:StartLoop,,\n" ..
            "0,JMPZ,EndLoop,$LoopVar\n" ..
            "0,SUB,LoopVar,$LoopVar,1\n" ..
            "0.5,BoneV,100,300,30,0,180\n" ..
            "0,JMPABS,StartLoop,\n" ..
            "0,:EndLoop,,\n" ..
            "0,EndAttack,,\n")
        sequencer:update(0.016)
        assert_eq(#Stubs.FakeBone.spawned, 0, "first bone waits its delay")
        sequencer:update(0.5)
        assert_eq(#Stubs.FakeBone.spawned, 0, "frame time counts from the next frame")
        sequencer:update(0.5)
        assert_eq(#Stubs.FakeBone.spawned, 1)
        sequencer:update(0.5)
        assert_eq(#Stubs.FakeBone.spawned, 2)
        assert_true(sequencer:isFinished())
    end)

    it("jumps to absolute numeric line targets", function()
        Stubs.FakeBone.spawned = {}
        local sequencer = makeSequencer(
            "0,JMPABS,3,\n" ..
            "0,BoneV,100,300,30,0,180\n" ..
            "0,EndAttack,,\n")
        sequencer:update(0.016)
        assert_eq(#Stubs.FakeBone.spawned, 0, "line 2 skipped by jump to line 3")
        assert_true(sequencer:isFinished())
    end)

    it("GetHeartPos stores the heart position into named vars", function()
        local sequencer, battle = makeSequencer(
            "0,GetHeartPos,HX,HY\n" ..
            "0,SansText,$HX,\n" ..
            "0,SansText,$HY,\n" ..
            "0,EndAttack,,\n")
        battle.playerHeart.x = 123
        battle.playerHeart.y = 456
        sequencer:update(0.016)
        battle.dismissSansText()
        sequencer:update(0.016)
        assert_eq(battle.sansTexts[1], 123)
        assert_eq(battle.sansTexts[2], 456)
    end)

    it("HeartTeleport shows the hidden soul (Battle.xml HeartTeleport Set visible)", function()
        local sequencer, battle = makeSequencer("0,HeartTeleport,320,304\n0,EndAttack,,\n")
        battle.hideHeart = true
        sequencer:update(0.016)
        assert_eq(battle.hideHeart, false)
    end)

    it("SansText pauses the timeline until the line is dismissed (RPGText.xml TLPause)", function()
        local sequencer, battle = makeSequencer(
            "0,SansText,ready?,\n" ..
            "0,SansText,here we go.,\n" ..
            "0,EndAttack,,\n")
        sequencer:update(0.5)
        assert_eq(#battle.sansTexts, 1)
        battle.dismissSansText()
        sequencer:update(0.016)
        assert_eq(#battle.sansTexts, 2)
    end)
end)

describe("Real attack files", function()
    it("VM-based attacks now report ready status", function()
        -- Run from love2d/ so attacks/ resolves
        assert_eq(AttackParser.getAttackStatus("sans_bonegap2"), "ready")
        assert_eq(AttackParser.getAttackStatus("sans_randomblaster1"), "ready")
        assert_eq(AttackParser.getAttackStatus("sans_multi1"), "ready")
        assert_eq(AttackParser.getAttackStatus("sans_platforms1"), "ready")
    end)

    it("previously partial attacks are now ready", function()
        assert_eq(AttackParser.getAttackStatus("sans_bonestab1"), "ready")
        assert_eq(AttackParser.getAttackStatus("sans_final"), "ready")
        assert_eq(AttackParser.getAttackStatus("sans_intro"), "ready")
        assert_eq(AttackParser.getAttackStatus("sans_multi2"), "ready")
        assert_eq(AttackParser.getAttackStatus("sans_multi3"), "ready")
    end)

    it("sans_bonegap2 runs to completion without unknown commands", function()
        Stubs.FakeBone.spawned = {}
        local battle = Stubs.makeBattle()
        local sequencer = AttackSequencer.new(battle)
        assert_true(sequencer:loadAttack("sans_bonegap2"), "load")

        -- The attack starts with CombatZoneResize which sets resizing=true.
        -- Clear it each frame to simulate the resize animation completing,
        -- matching real game-engine behaviour (zone:update eventually sets
        -- resizing=false and TLResume fires via pendingResumeOnResize).
        local elapsed = 0
        while not sequencer:isFinished() and elapsed < 120 do
            battle.combatZone.resizing = false
            sequencer:update(0.016)
            elapsed = elapsed + 0.016
        end
        assert_true(sequencer:isFinished(), "attack ended within 120s")
        assert_true(#Stubs.FakeBone.spawned > 0, "bones were spawned")
    end)
end)

describe("Bone anchoring", function()
    -- The original BoneV/BoneH are 9-patches anchored at their top-left corner:
    -- a 10px-thick bone at x covers x..x+10 (runtime bounding box).
    it("anchors vertical bones by their top-left corner", function()
        Stubs.FakeBone.spawned = {}
        local sequencer = makeSequencer(
            "0,BoneV,200,300,30,0,180\n" ..
            "0,EndAttack,,\n")
        sequencer:update(0.016)
        assert_eq(#Stubs.FakeBone.spawned, 1)
        assert_eq(Stubs.FakeBone.spawned[1].x, 205, "center x = left 200 + thickness/2")
        assert_eq(Stubs.FakeBone.spawned[1].y, 315, "center y = top 300 + length/2")
    end)
end)

describe("Bone repeat", function()
    it("BoneVRepeat spawns Count vertical bones spaced by Spacing", function()
        Stubs.FakeBone.spawned = {}
        local sequencer = makeSequencer(
            "0,BoneVRepeat,100,200,30,0,120,4,50\n" ..
            "0,EndAttack,,\n")
        sequencer:update(0.016)
        assert_eq(#Stubs.FakeBone.spawned, 4, "four bones")
        assert_eq(Stubs.FakeBone.spawned[1].x, 105, "first at startX (left edge)")
        -- dir 0: offset runs along -X (original: StartX - cos(0)*spacing*i)
        assert_eq(Stubs.FakeBone.spawned[4].x, -45, "fourth at startX - 3*spacing")
        assert_eq(Stubs.FakeBone.spawned[1].y, 215, "y is top edge + height/2")
    end)

    it("BoneHRepeat spawns Count horizontal bones spaced down Y", function()
        Stubs.FakeBone.spawned = {}
        local sequencer = makeSequencer(
            "0,BoneHRepeat,130,-10,200,1,300,3,183\n" ..
            "0,EndAttack,,\n")
        sequencer:update(0.016)
        assert_eq(#Stubs.FakeBone.spawned, 3, "three bones")
        assert_eq(Stubs.FakeBone.spawned[1].y, -5, "first at startY (top edge)")
        -- dir 1: offset runs along -Y (original: StartY - sin(90)*spacing*i)
        assert_eq(Stubs.FakeBone.spawned[3].y, -371, "third at startY - 2*spacing")
        assert_eq(Stubs.FakeBone.spawned[1].x, 230, "x is left edge + width/2")
    end)
end)

describe("Sound opcode", function()
    it("plays the named sound at the given playback rate", function()
        local sequencer = makeSequencer(
            "0,Sound,GasterBlaster,1.4\n" ..
            "0,Sound,Flash,\n" ..
            "0,EndAttack,,\n")
        sequencer:update(0.016)
        assert_eq(Stubs.sfx[1].name, "gasterBlaster")
        assert_eq(Stubs.sfx[1].pitch, 1.4, "rate from the second parameter")
        assert_eq(Stubs.sfx[2].name, "flash")
        assert_eq(Stubs.sfx[2].pitch, nil, "no rate when the parameter is empty")
    end)
end)

describe("GasterBlaster opcode", function()
    it("shakes the screen with intensity 5 when a blaster fires", function()
        local sequencer, battle = makeSequencer(
            "0,GasterBlaster,1,100,100,200,200,0,0.5,0.2\n" ..
            "0,EndAttack,,\n")
        sequencer:update(0.016)
        local blaster = Stubs.FakeBlaster.spawned[#Stubs.FakeBlaster.spawned]
        blaster.onFire()
        assert_eq(battle.shake.last, 5)
    end)
end)

describe("SineBones", function()
    it("keeps a 1px top bone like the original (cap-only bone)", function()
        Stubs.FakeBone.spawned = {}
        local sequencer, battle = makeSequencer(
            "0,SineBones,1,20,100,1\n" ..
            "0,EndAttack,,\n")
        battle.combatZone.getBounds = function() return 133, 251, 508, 391 end
        sequencer:update(0.016)
        assert_eq(#Stubs.FakeBone.spawned, 2, "top and bottom bones")
        assert_eq(Stubs.FakeBone.spawned[1].length, 1)
    end)
end)
