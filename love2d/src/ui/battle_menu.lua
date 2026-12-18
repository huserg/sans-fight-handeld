-- Battle menu navigation model.
-- Pure logic: new/move/confirm/cancel contain no love.* calls and are headless-testable.
--
-- Menu structure mirrors the original (Event sheets/Battle.xml):
--   FIGHT -> enemy list ("* Sans") -> target board
--   ACT   -> enemy list ("* Sans") -> "* Check"
--   ITEM  -> inventory, 4 slots per page ("PAGE n" label)
--   MERCY -> "* Spare" only (no flee in BTS)

local BattleMenu = {}
BattleMenu.__index = BattleMenu

-- Sub-menu option lists, keyed by level name.
local SUB_MENUS = {
    fight    = { { kind = "fight_start", label = "Sans" } },
    act      = { { kind = "open_act",    label = "Sans" } },
    act_sans = { { kind = "act_check",   label = "Check" } },
    mercy    = { { kind = "spare",       label = "Spare" } },
}

-- Slot names indexed by root selection (1..4).
local LEVEL_BY_SLOT = { "fight", "act", "item", "mercy" }

-- Parent level used when cancelling out of a nested level.
local PARENT_LEVEL = { act_sans = "act" }

BattleMenu.ITEMS_PER_PAGE = 4

-- Initial inventory, matching the original ItemDB + PlayerItems
-- (Event sheets/Items.xml + Battle.xml:18-62): IDs {0,1,2,3,3,3,3,3}.
-- Items are removed from the table when eaten (BTS PlayerItems.Delete).
function BattleMenu.defaultItems()
    local db = {
        { name = "Butterscotch Pie", short = "Pie",       heal = 99 },
        { name = "Instant Noodles",  short = "I.Noodles", heal = 90 },
        { name = "Face Steak",       short = "Steak",     heal = 60 },
        { name = "Legendary Hero",   short = "L. Hero",   heal = 40 },
    }
    local ids = { 1, 2, 3, 4, 4, 4, 4, 4 }
    local items = {}
    for _, id in ipairs(ids) do
        local entry = db[id]
        table.insert(items, { name = entry.name, short = entry.short, heal = entry.heal })
    end
    return items
end

-- Constructor.
-- @param items  optional shared item table (from battle.items); when nil, a
--               fresh default inventory is used so standalone instances work.
function BattleMenu.new(items, selected)
    local self = setmetatable({}, BattleMenu)
    self.selected  = selected or 1  -- root cursor (1=FIGHT, 2=ACT, 3=ITEM, 4=MERCY)
    self.level     = "root"   -- current menu depth
    self.subCursor = 1        -- cursor within the active sub-menu
    self.items     = items or BattleMenu.defaultItems()
    return self
end

-- Returns the options table for the active sub-menu.
-- For "item", builds it dynamically from self.items.
local function getSubOptions(self)
    if self.level == "item" then
        local opts = {}
        for i, item in ipairs(self.items) do
            table.insert(opts, { kind = "item", index = i, label = item.short })
        end
        return opts
    end
    return SUB_MENUS[self.level]
end

BattleMenu.getSubOptions = getSubOptions

-- 0-based page of the current item cursor ("PAGE n" shows page+1).
function BattleMenu:itemPage()
    return math.floor((self.subCursor - 1) / BattleMenu.ITEMS_PER_PAGE)
end

-- Move the cursor by `dir` (+1 right/down, -1 left/up), clamped to valid range.
function BattleMenu:move(dir)
    if self.level == "root" then
        self.selected = math.max(1, math.min(4, self.selected + dir))
    else
        local opts = getSubOptions(self)
        local n = opts and #opts or 1
        self.subCursor = math.max(1, math.min(n, self.subCursor + dir))
    end
end

-- Confirm the current selection.
-- At root: open the matching sub-menu (refused when the inventory is empty,
-- matching the BTS menu pop on an empty ITEM list), return nil.
-- On a branch entry (enemy list under ACT): descend, return nil.
-- On a leaf: return an action descriptor.
function BattleMenu:confirm()
    if self.level == "root" then
        local target = LEVEL_BY_SLOT[self.selected]
        if target == "item" and #self.items == 0 then return nil end
        self.level     = target
        self.subCursor = 1
        return nil
    end

    local opts   = getSubOptions(self)
    local chosen = opts and opts[self.subCursor]
    if not chosen then return nil end

    if chosen.kind == "open_act" then
        self.level     = "act_sans"
        self.subCursor = 1
        return nil
    end
    if chosen.kind == "item" then
        return { kind = "item", index = chosen.index }
    end
    return { kind = chosen.kind }
end

-- Cancel: pop one level (nested levels return to their parent first).
function BattleMenu:cancel()
    if self.level == "root" then return end
    local parent = PARENT_LEVEL[self.level]
    if parent then
        self.level = parent
    else
        self.level = "root"
    end
    self.subCursor = 1
end

return BattleMenu
