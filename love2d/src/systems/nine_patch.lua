-- 9-patch drawing like the original NinePatch plugin with Stretch edges and
-- fill: the margins keep their size, edges and centre stretch to fit.

local NinePatch = {}
NinePatch.__index = NinePatch

function NinePatch.new(image, left, right, top, bottom)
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
    return setmetatable({ image = image, cols = cols, rows = rows, quads = quads }, NinePatch)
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
                love.graphics.draw(self.image, self.quads[r][c], xs[c], ys[r], 0,
                    ws[c] / self.cols[c][2], hs[r] / self.rows[r][2])
            end
        end
    end
end

return NinePatch
