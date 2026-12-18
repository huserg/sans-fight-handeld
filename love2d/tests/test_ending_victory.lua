-- Win sequence after sans_final (Battle.xml 1405-1498): Sans tired, two speech
-- lines each waiting for confirm, then the main menu. No extra hit or menu turn.

local Input = require("src.systems.input")
local Audio = require("src.systems.audio")
local SansSpeech = require("src.ui.sans_speech")
local EndingVictory = require("src.states.battle_phases.ending_victory")

local function makeBattle()
    local battle = {
        speech = SansSpeech.new(),
        combatZone = { update = function() end },
        sans = {
            x = 320, update = function() end, feetY = function() return 224 end,
            setAnimation = function(self, a) self.anim = a end,
            setHead = function(self, h) self.head = h end,
        },
        game = { setState = function(self, s) self.state = s end },
    }
    function battle:showSansText(text, onDone)
        self.speech:show(text, self.sans.x, self.sans:feetY(), onDone)
    end
    return battle
end

local function press(battle, ticks)
    local pressed = false
    Input.justPressed = function(_, b) return b == "confirm" and pressed end
    for _ = 1, ticks do EndingVictory:update(1 / 30, battle) end
    pressed = true
    EndingVictory:update(1 / 30, battle)
    pressed = false
    EndingVictory:update(1 / 30, battle)
end

describe("EndingVictory", function()
    it("plays huff... puff..., then the win line, then returns to the menu", function()
        Audio.stopAll = function() end
        local battle = makeBattle()
        EndingVictory:enter(battle)
        assert_eq(battle.sans.anim, "Tired")
        assert_eq(battle.sans.head, "Tired2")
        assert_eq(battle.speech.text, "huff... puff...")

        press(battle, 40)
        assert_eq(battle.speech.text, "alright, i guess\nyou win.")
        assert_eq(battle.game.state, nil)

        press(battle, 60)
        assert_eq(battle.game.state, "menu")
    end)
end)
