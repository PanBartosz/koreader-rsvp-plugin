describe("Speeedy group ORP parity #unit", function()
    local Speeedy = dofile("fastreader/speeedy.lua")
    for _, row in ipairs(dofile("tests/reference/speeedy-orp-cases.lua")) do
        local case = row
        it(case.position .. ": " .. case.text, function()
            assert.are.same(case.expected, Speeedy.computeOrp(case.text, case.position))
        end)
    end
end)

describe("Speeedy grouped player #unit", function()
    local Harness = require("support/koreader")
    it("retains group size and ORP independently through menus and reload", function()
        local h = Harness.new({settings = {chunk_size = 5, ovp_alignment_enabled = true}})
        assert.are.equal(5, h.plugin.chunk_size)
        assert.is_true(h.plugin.ovp_alignment_enabled)
        h:menu()[4].callback()
        h:menu()[4].callback()
        assert.are.equal(5, h.plugin.chunk_size)
        local p = h:newPlugin()
        assert.are.equal(5, p.chunk_size)
        assert.is_true(p.ovp_alignment_enabled)
        p:applyProfile("comfort")
        assert.are.equal(2, p.chunk_size)
        assert.is_true(p.ovp_alignment_enabled)
    end)

    it("selects one pivot inside the second word and keeps the group on pause", function()
        local h = Harness.new({pages = {"i nagle przyszedł kot"},
            settings = {chunk_size = 2}})
        local p = h.plugin
        p:startRSVP()
        local w = p.rsvp_widget
        assert.are.same({before = "i n", pivot = "a", after = "gle"}, w.orp)
        h:paint()
        local x = w.focus_x
        assert.is_false(w.orp_widgets[1].bold)
        assert.is_true(w.orp_widgets[2].bold)
        assert.is_false(w.orp_widgets[3].bold)
        p:pauseRSVP()
        h:paint()
        assert.are.equal("i nagle", w.display_text)
        assert.are.equal(x, w.focus_x)
    end)

    it("keeps all five tokens and their timing when a wide group needs wrapping", function()
        local text = string.rep("abcdefghij ", 5) .. "next"
        local h = Harness.new({pages = {text}, settings = {chunk_size = 5,
            adaptive_pacing = false, rsvp_speed = 300}})
        h.plugin:startRSVP()
        assert.are.equal(5, h.plugin.chunk_end)
        assert.are.equal(5, h.plugin.rsvp_widget.display_end)
        assert.is.near(1, h.queue[1].at, 0.000001)
    end)

    it("uses color only with a compatible refresh and marks color refresh requests", function()
        for _, mode in ipairs({"fast", "a2", "partial"}) do
            local h = Harness.new({color = true, eink = true, pages = {"i nagle dalej"},
                settings = {chunk_size = 2, refresh_mode = mode}})
            h.plugin:startRSVP()
            h:paint()
            assert.are.equal(mode == "partial" and "#e63946" or "black", h.painted[2].color)
            assert.are.equal(mode == "partial", h.plugin.rsvp_widget.dithered)
        end
    end)

    it("shows peripheral words outside the group and keeps them in the refresh region", function()
        local h = Harness.new({pages = {"before i nagle after tail"}, settings = {chunk_size = 2}})
        h.plugin:startRSVP()
        h.plugin:seekWord(2)
        h.plugin:resumeRSVP()
        h:paint()
        assert.are.equal("before", h.painted[4].text)
        assert.are.equal("after", h.painted[5].text)
        local band = h.plugin.rsvp_widget.refresh_dimen
        assert.is_true(h.painted[4].y >= band.y)
        assert.is_true(h.painted[5].y < band.y + band.h)
    end)

    it("uses quality updates without triggering page-turn flash promotions", function()
        local h = Harness.new({color = true, settings = {refresh_mode = "partial"}})
        h.plugin:startRSVP()
        h:advance(0.24)
        assert.are.equal("[partial]", h.dirty[#h.dirty].mode)
    end)
end)
