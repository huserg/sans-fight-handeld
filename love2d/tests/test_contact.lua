-- Per-tick contact selection, matching the original PlayerDamage group: one gate,
-- then one DamagePlayer call per family with the first overlapping bullet.

local Contact = require("src.systems.contact")

local function bone(x, y, color)
    return {
        damage = 1, karma = 6, color = color or 0,
        getHitbox = function() return x - 5, y - 10, x + 5, y + 10 end,
    }
end

local function beam(y)
    return {
        damage = 1, karma = 10,
        getBeamHitbox = function() return { x1 = 0, y1 = y, x2 = 1000, y2 = y, width = 20 } end,
    }
end

local heartBox = { 318, 376, 322, 380 }

describe("Contact.hits", function()
    it("hits only the first overlapping bone in a tick", function()
        local a, b = bone(320, 378), bone(321, 378)
        local hits = Contact.hits(heartBox, { a, b }, false)
        assert_eq(#hits, 1, "one bone per tick")
        assert_eq(hits[1], a, "oldest first")
    end)

    it("lets a beam and a bone both hit in the same tick", function()
        local hits = Contact.hits(heartBox, { bone(320, 378), beam(378) }, false)
        assert_eq(#hits, 2)
    end)

    it("skips a blue bone while the soul is still and takes the next one", function()
        local blue, white = bone(320, 378, 1), bone(321, 378)
        local hits = Contact.hits(heartBox, { blue, white }, false)
        assert_eq(hits[1], white)
    end)

    it("ignores the area behind the beam's mouth", function()
        local b = beam(378)
        b.getBeamHitbox = function() return { x1 = 400, y1 = 378, x2 = 1400, y2 = 378, width = 20 } end
        assert_eq(#Contact.hits(heartBox, { b }, false), 0)
    end)

    -- The original overlaps the 4x4 PlayerHitbox with GasterBlastHit, not the soul's centre.
    it("hits when the soul's box edge enters the beam", function()
        local b = beam(378 - 11.5)   -- beam spans y 356.5..376.5, box top is 376
        assert_eq(#Contact.hits(heartBox, { b }, false), 1)
    end)

    it("misses when the box only touches the beam edge", function()
        local b = beam(378 - 12)     -- beam ends at y 376, the box top
        assert_eq(#Contact.hits(heartBox, { b }, false), 0)
    end)

    it("hits a diagonal beam crossing the box corner", function()
        -- 45 degree beam, centreline 9.5px from the box's top-right corner (322,376)
        -- and 12.3px from the soul's centre, half width 10.
        local a = 9.5 / math.sqrt(2)
        local cx, cy = 322 + a, 376 - a
        local b = {
            damage = 1, karma = 10,
            getBeamHitbox = function()
                return { x1 = cx - 100, y1 = cy - 100, x2 = cx + 100, y2 = cy + 100, width = 20 }
            end,
        }
        assert_eq(#Contact.hits(heartBox, { b }, false), 1)
    end)

end)
