-- Sub-menu layout (Menus.xml CreateMenuItem): the soul sits at item+(8,12) and
-- the entry text starts at item.X+32, so the soul never covers the asterisk.

local PlayerTurn = require("src.states.battle_phases.player_turn")

describe("PlayerTurn sub-menu layout", function()
    it("draws entry text 32px right of its grid cell", function()
        local x, y = PlayerTurn.itemTextPos(0)
        assert_eq(x .. "," .. y, "96,272")
        x, y = PlayerTurn.itemTextPos(3)
        assert_eq(x .. "," .. y, "352,304")
    end)
    it("remembers the root button for the next turn", function()
        local battle = {
            combatZone = { setSize = function() end },
            battleUI = {},
            menuBones = { stop = function() end },
        }
        local turn = setmetatable({ menu = { selected = 3 } }, { __index = PlayerTurn })
        turn:exit(battle)
        assert_eq(battle.menuButton, 3)
    end)

end)
