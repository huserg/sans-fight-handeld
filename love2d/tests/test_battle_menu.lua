local BattleMenu = require("src.ui.battle_menu")

describe("BattleMenu", function()
    it("moves selection left/right across 4 buttons, clamped", function()
        local m = BattleMenu.new()
        assert_eq(m.selected, 1)
        m:move(1); assert_eq(m.selected, 2)
        m:move(1); m:move(1); m:move(1); assert_eq(m.selected, 4) -- clamped
        m:move(-1); assert_eq(m.selected, 3)
    end)

    it("FIGHT opens the enemy list, then yields fight_start", function()
        local m = BattleMenu.new()
        m:confirm()
        assert_eq(m.level, "fight")
        local action = m:confirm()
        assert_eq(action.kind, "fight_start")
        m:cancel()
        assert_eq(m.level, "root")
    end)

    it("ACT goes enemy list -> Check like the original", function()
        local m = BattleMenu.new()
        m.selected = 2
        m:confirm()
        assert_eq(m.level, "act")
        assert_eq(m:confirm(), nil)          -- "* Sans" descends
        assert_eq(m.level, "act_sans")
        local action = m:confirm()
        assert_eq(action.kind, "act_check")
        m:cancel()
        assert_eq(m.level, "act")            -- nested cancel pops one level
        m:cancel()
        assert_eq(m.level, "root")
    end)

    it("MERCY exposes Spare only (no flee in BTS)", function()
        local m = BattleMenu.new()
        m.selected = 4
        m:confirm()
        assert_eq(m.level, "mercy")
        local opts = m:getSubOptions()
        assert_eq(#opts, 1)
        assert_eq(m:confirm().kind, "spare")
    end)

    it("starts with the original 8-item inventory over 2 pages", function()
        local items = BattleMenu.defaultItems()
        assert_eq(#items, 8)
        assert_eq(items[1].name, "Butterscotch Pie")
        assert_eq(items[1].short, "Pie")
        assert_eq(items[4].short, "L. Hero")
        assert_eq(items[8].short, "L. Hero")
        local total = 0
        for _, item in ipairs(items) do total = total + item.heal end
        assert_eq(total, 99 + 90 + 60 + 5 * 40)

        local m = BattleMenu.new(items)
        m.selected = 3
        m:confirm()
        assert_eq(m.level, "item")
        assert_eq(m:itemPage(), 0)
        for _ = 1, 7 do m:move(1) end
        assert_eq(m.subCursor, 8)
        assert_eq(m:itemPage(), 1)
    end)

    it("item confirm returns the slot index; the list shrinks when items are removed", function()
        local items = BattleMenu.defaultItems()
        local m = BattleMenu.new(items)
        m.selected = 3
        m:confirm()
        m:move(1)
        local action = m:confirm()
        assert_eq(action.kind, "item")
        assert_eq(action.index, 2)

        table.remove(items, action.index)   -- battle eats the item
        local m2 = BattleMenu.new(items)
        m2.selected = 3
        m2:confirm()
        assert_eq(#m2:getSubOptions(), 7)
    end)

    it("refuses to open an empty inventory", function()
        local m = BattleMenu.new({})
        m.selected = 3
        assert_eq(m:confirm(), nil)
        assert_eq(m.level, "root")
    end)
    it("reopens on the button chosen last turn", function()
        local m = BattleMenu.new(nil, 3)
        assert_eq(m.selected, 3)
        assert_eq(BattleMenu.new().selected, 1)
    end)

end)
