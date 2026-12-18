-- MenuBoneLeft / MenuBoneBottom: a 14x44 sprite placed by its top-left corner,
-- colliding through its caproj polygon (2px inset on every side).

local MenuBone = {}
MenuBone.__index = MenuBone

local W, H = 14, 44
local INSET = 2

local image

function MenuBone.new(x, y)
    return setmetatable({
        x = x, y = y, damage = 1, dead = false,
        isMenuBone = true, clipToZone = false,
    }, MenuBone)
end

function MenuBone:setDamage(damage)
    self.damage = damage
end

function MenuBone:getHitbox()
    return self.x + INSET, self.y + INSET, self.x + W - INSET, self.y + H - INSET
end

function MenuBone:draw()
    if not image then
        image = love.graphics.newImage("assets/sprites/menubonebottom-sheet0.png")
        image:setFilter("nearest", "nearest")
    end
    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.draw(image, self.x, self.y)
end

return MenuBone
