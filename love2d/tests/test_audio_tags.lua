-- Tagged sound playback, as the original Audio "Stop tag" + "Play with tag".

local played = {}
local function fakeSource(name)
    local src = { name = name, playing = false, pitch = 1 }
    function src:clone() return fakeSource(self.name) end
    function src:setVolume() end
    function src:setPitch(p) self.pitch = p end
    function src:play() self.playing = true; played[#played + 1] = self end
    function src:stop() self.playing = false end
    return src
end

love = love or {}
love.audio = { newSource = function(path) return fakeSource(path) end }
package.loaded["src.core.assets_config"] = {
    audio = {
        sfx = { gasterBlast = { path = "blast" }, flash = { path = "flash" } },
        music = {},
    },
}
package.loaded["src.systems.audio"] = nil
local Audio = require("src.systems.audio")

describe("Audio tags", function()
    it("stops the previous sound with the same tag before playing", function()
        local first = Audio:playSfx("gasterBlast", nil, 1.2, "GasterBlast")
        local second = Audio:playSfx("gasterBlast", nil, 1.2, "GasterBlast")
        assert_eq(first.playing, false, "previous blast stopped")
        assert_eq(second.playing, true)
        assert_eq(second.pitch, 1.2, "playback rate")
    end)

    it("leaves untagged sounds overlapping", function()
        local a = Audio:playSfx("flash")
        local b = Audio:playSfx("flash")
        assert_eq(a.playing and b.playing, true)
    end)

    it("stopTag stops the tagged sound", function()
        local s = Audio:playSfx("flash", nil, nil, "X")
        Audio:stopTag("X")
        assert_eq(s.playing, false)
    end)
end)

package.loaded["src.systems.audio"] = nil
package.loaded["src.core.assets_config"] = nil
