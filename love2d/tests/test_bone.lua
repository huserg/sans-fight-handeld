-- Bone geometry: the original BoneV/BoneH keep their exact length.

love = love or {}
love.graphics = love.graphics or {}
love.graphics.newImage = function(path)
    local w, h = 10, 24
    if path:find("boneh") then w, h = 24, 10 end
    return { setFilter = function() end, getDimensions = function() return w, h end }
end
love.graphics.newQuad = function() return {} end
package.loaded["src.core.assets_config"] = {
    sprites = { boneH = { path = "boneh.png" }, boneV = { path = "bonev.png" } },
}
package.loaded["src.entities.bone"] = nil
local Bone = require("src.entities.bone")

describe("Bone length", function()
    it("keeps a short sine-corridor bone at its real length", function()
        local b = Bone.new(100, 100, 5, "vertical", 0)
        local _, y1, _, y2 = b:getHitbox()
        assert_eq(y2 - y1, 5)
    end)
end)

package.loaded["src.entities.bone"] = nil
package.loaded["src.core.assets_config"] = nil
