-- Sans speech bubble against RPGText.xml (SansText / RPGText typewriter).
local Stubs = require("tests.stubs")
Stubs.install()
package.loaded["src.ui.sans_speech"] = nil
local SansSpeech = require("src.ui.sans_speech")

local TICK = 1 / 60

describe("SansSpeech", function()
    it("sits at SansLegs + (64, -128) with text at bubble + (32, 16)", function()
        local s = SansSpeech.new()
        s:show("ready?", 320, 224)
        assert_eq(s.x .. "," .. s.y, "384,96")
        assert_eq(s:textX() .. "," .. s:textY(), "416,112")
    end)

    it("types one letter per 1/30 s with the SansSpeak voice", function()
        local s = SansSpeech.new()
        Stubs.sfx = {}
        s:show("ready?", 320, 224)
        for _ = 1, 4 do s:update(TICK) end
        assert_eq(s:visibleText(), "re")
        assert_eq(#Stubs.sfx, 2)
        assert_eq(Stubs.sfx[1].name, "sansSpeak")
    end)

    it("ignores confirm until the line is complete, then closes and calls back", function()
        local s = SansSpeech.new()
        local done = 0
        s:show("hi", 320, 224, function() done = done + 1 end)
        s:confirm()
        assert_true(s:isActive())
        for _ = 1, 4 do s:update(TICK) end
        s:confirm()
        assert_eq(s:isActive(), false)
        assert_eq(done, 1)
    end)

    it("cancel shows the whole line at once", function()
        local s = SansSpeech.new()
        s:show("here we go.", 320, 224)
        s:cancel()
        assert_eq(s:visibleText(), "here we go.")
    end)
end)
