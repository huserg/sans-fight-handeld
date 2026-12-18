-- Battle.xml: the break turn (HitAttempts 13) makes Sans sweat at level 2, and
-- DamageFont texts keep their Timeout running outside the attack phase.

local Battle = require("src.states.battle")
local DamageNumber = require("src.ui.damage_number")

describe("Battle break and overlays", function()
    it("sets SansSweat 2 when the break attack starts", function()
        local battle = setmetatable({
            turnManager = {
                startAttack = function() return "sans_spare" end,
                isSpare = function() return true end,
            },
            sans = { setSweatLevel = function(self, l) self.sweat = l end },
            sequencer = { loadAttack = function() return true end },
            entities = {},
        }, { __index = Battle })
        battle.setPhase = function() end
        battle:startNextAttack()
        assert_eq(battle.sans.sweat, 2)
    end)

    it("expires a MISS during the menu turn", function()
        local battle = setmetatable({ entities = {} }, { __index = Battle })
        battle:addEntity(DamageNumber.new("MISS", 272, 76, 1))
        battle:updateOverlays(0.6)
        assert_eq(#battle.entities, 1)
        battle:updateOverlays(0.6)
        assert_eq(#battle.entities, 0)
    end)
end)
