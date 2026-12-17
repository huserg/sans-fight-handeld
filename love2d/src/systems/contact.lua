-- Contact selection for one tick, matching the original PlayerDamage group:
-- behind one shared gate, each bullet family (bones/stabs/platforms, beams)
-- calls DamagePlayer once, with its first (oldest) overlapping bullet.

local shouldDamage = require("src.systems.bone_color")

local Contact = {}

-- The beam is a rectangle running forward from the mouth.
local function onBeam(px, py, beam)
    local dx, dy = beam.x2 - beam.x1, beam.y2 - beam.y1
    local len = math.sqrt(dx * dx + dy * dy)
    if len == 0 then return false end
    dx, dy = dx / len, dy / len
    local fx, fy = px - beam.x1, py - beam.y1
    local along = fx * dx + fy * dy
    if along < 0 or along > len then return false end
    local across = math.abs(fx * dy - fy * dx)
    return across <= beam.width / 2
end

-- heartBox = { x1, y1, x2, y2 }; moved = the soul moved this tick (colour gating).
-- Returns the bullets that deal damage this tick, at most one per family.
function Contact.hits(heartBox, entities, moved)
    local hx1, hy1, hx2, hy2 = heartBox[1], heartBox[2], heartBox[3], heartBox[4]
    local cx, cy = (hx1 + hx2) / 2, (hy1 + hy2) / 2
    local beamHit, solidHit

    for _, e in ipairs(entities) do
        if e.damage then
            if e.getBeamHitbox then
                if not beamHit then
                    local beam = e:getBeamHitbox()
                    if beam and onBeam(cx, cy, beam) then beamHit = e end
                end
            elseif e.getHitbox and not solidHit then
                local ex1, ey1, ex2, ey2 = e:getHitbox()
                if hx1 < ex2 and hx2 > ex1 and hy1 < ey2 and hy2 > ey1
                    and shouldDamage(e.color or 0, moved) then
                    solidHit = e
                end
            end
        end
    end

    local hits = {}
    if solidHit then hits[#hits + 1] = solidHit end
    if beamHit then hits[#hits + 1] = beamHit end
    return hits
end

return Contact
