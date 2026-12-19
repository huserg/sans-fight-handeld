-- Battle.xml Target State 2: once the attack starts the board narrows by
-- 960 px/s and loses 240 opacity points (of 100) per second, then is destroyed.

local TargetFade = require("src.entities.target_fade")
local PlayerTurn = require("src.states.battle_phases.player_turn")

local image = { getDimensions = function() return 548, 117 end }

describe("Target fade-out", function()
    it("narrows and fades at the original rates", function()
        local fade = TargetFade.new(image, 320, 320)
        fade:update(0.2)
        assert_eq(string.format("%.0f %.2f", fade.width, fade.alpha), "356 0.52")
        assert_eq(fade.dead, false)
        fade:update(0.22)
        assert_true(fade.dead)
    end)

    it("outlives the switch to the attack phase", function()
        local battle = { entities = {} }
        function battle:addEntity(e) table.insert(self.entities, e) end
        local turn = setmetatable({ targetSprite = image }, { __index = PlayerTurn })
        turn:fadeTarget(battle)
        assert_eq(#battle.entities, 1)
        assert_true(battle.entities[1].persistent)
    end)
end)
