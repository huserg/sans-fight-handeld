-- 9-patch drawing like the original NinePatch plugin: the margins keep their size,
-- edges and centre stretch to fit, or repeat at native size in "tile" mode.

local NinePatch = {}
NinePatch.__index = NinePatch

function NinePatch.new(image, left, right, top, bottom, mode)
    local iw, ih = image:getDimensions()
    local cols = { { 0, left }, { left, iw - left - right }, { iw - right, right } }
    local rows = { { 0, top }, { top, ih - top - bottom }, { ih - bottom, bottom } }
    local quads = {}
    for r, row in ipairs(rows) do
        quads[r] = {}
        for c, col in ipairs(cols) do
            quads[r][c] = love.graphics.newQuad(col[1], row[1], col[2], row[2], iw, ih)
        end
    end
    return setmetatable({ image = image, cols = cols, rows = rows, quads = quads,
        tile = (mode == "tile"), partial = {} }, NinePatch)
end

-- Quad for the top-left w x h of a piece, cached for the cut-off last tiles.
function NinePatch:partialQuad(r, c, w, h)
    local key = r .. "," .. c .. "," .. w .. "," .. h
    if not self.partial[key] then
        local iw, ih = self.image:getDimensions()
        self.partial[key] = love.graphics.newQuad(self.cols[c][1], self.rows[r][1], w, h, iw, ih)
    end
    return self.partial[key]
end

function NinePatch:drawTiled(r, c, x, y, w, h)
    local sw, sh = self.cols[c][2], self.rows[r][2]
    for ty = 0, h - 1, sh do
        for tx = 0, w - 1, sw do
            local pw, ph = math.min(sw, w - tx), math.min(sh, h - ty)
            local quad = (pw == sw and ph == sh) and self.quads[r][c] or self:partialQuad(r, c, pw, ph)
            love.graphics.draw(self.image, quad, x + tx, y + ty)
        end
    end
end

function NinePatch:draw(x, y, w, h)
    local left, right = self.cols[1][2], self.cols[3][2]
    local top, bottom = self.rows[1][2], self.rows[3][2]
    local xs = { x, x + left, x + w - right }
    local ws = { left, w - left - right, right }
    local ys = { y, y + top, y + h - bottom }
    local hs = { top, h - top - bottom, bottom }
    -- A piece with no source pixels or no room is skipped. When the patch is
    -- smaller than its margins the end pieces overlap, as in the original.
    for r = 1, 3 do
        for c = 1, 3 do
            if self.cols[c][2] > 0 and self.rows[r][2] > 0 and ws[c] > 0 and hs[r] > 0 then
                if self.tile then
                    self:drawTiled(r, c, xs[c], ys[r], ws[c], hs[r])
                else
                    love.graphics.draw(self.image, self.quads[r][c], xs[c], ys[r], 0,
                        ws[c] / self.cols[c][2], hs[r] / self.rows[r][2])
                end
            end
        end
    end
end

return NinePatch
