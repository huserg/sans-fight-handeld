-- Contact selection for one tick, matching the original PlayerDamage group:
-- behind one shared gate, each bullet family (bones/stabs/platforms, beams)
-- calls DamagePlayer once, with its first (oldest) overlapping bullet.

local shouldDamage = require("src.systems.bone_color")

local Contact = {}

-- Strict overlap of the soul's box with the beam, a rectangle running forward from
-- the mouth (GasterBlastHit against the 4x4 PlayerHitbox), by separating axes.
local function boxOnBeam(x1, y1, x2, y2, beam)
    local dx, dy = beam.x2 - beam.x1, beam.y2 - beam.y1
    local len = math.sqrt(dx * dx + dy * dy)
    if len == 0 then return false end
    dx, dy = dx / len, dy / len
    local hw = beam.width / 2
    local bx, by = (x1 + x2) / 2, (y1 + y2) / 2
    local ex, ey = (x2 - x1) / 2, (y2 - y1) / 2
    local fx, fy = bx - beam.x1, by - beam.y1

    -- Beam axes: the box's half extent projected on each.
    local along = fx * dx + fy * dy
    local alongExtent = ex * math.abs(dx) + ey * math.abs(dy)
    if along + alongExtent <= 0 or along - alongExtent >= len then return false end
    local across = math.abs(fx * dy - fy * dx)
    if across >= hw + ex * math.abs(dy) + ey * math.abs(dx) then return false end

    -- Box axes: the beam's centre and half extent projected on x and y.
    local mx, my = beam.x1 + dx * len / 2, beam.y1 + dy * len / 2
    local rx = math.abs(dx) * len / 2 + math.abs(dy) * hw
    local ry = math.abs(dy) * len / 2 + math.abs(dx) * hw
    return math.abs(mx - bx) < rx + ex and math.abs(my - by) < ry + ey
end

-- heartBox = { x1, y1, x2, y2 }; moved = the soul moved this tick (colour gating).
-- Returns the bullets that deal damage this tick, at most one per family.
function Contact.hits(heartBox, entities, moved)
    local hx1, hy1, hx2, hy2 = heartBox[1], heartBox[2], heartBox[3], heartBox[4]
    local beamHit, solidHit

    for _, e in ipairs(entities) do
        if e.damage then
            if e.getBeamHitbox then
                if not beamHit then
                    local beam = e:getBeamHitbox()
                    if beam and boxOnBeam(hx1, hy1, hx2, hy2, beam) then beamHit = e end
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
