describe("FastReader focused playback #unit", function()
    local Harness = require("support/koreader")

    it("paints the group, pivot and peripheral word without controls while playing", function()
        local h = Harness.new({pages = {"„Żółw” czyta książkę"}})
        h.plugin:startRSVP()
        local painted = h:paint()
        assert.are.equal(4, #painted)
        assert.are.equal("„Żółw”", h:paintedWord())
        local widget = h.plugin.rsvp_widget
        assert.is_true(widget.box_dimen.y > 800 * 0.3)
    end)

    it("a tap on a hidden control pauses without changing settings or leaving", function()
        for _, control in ipairs({"speed_up", "settings_button", "back_button"}) do
            local h = Harness.new()
            local p = h.plugin
            p:startRSVP()
            local w = p.rsvp_widget
            local rect = w[control]
            w:onTap(nil, {pos = {x = rect.x + 2, y = rect.y + 2}})
            assert.is_true(p.paused)
            assert.is_true(p.rsvp_enabled)
            assert.are.equal(300, p.rsvp_speed)
            assert.is_nil(p.player_menu)
            assert.are.equal(0, #h.queue)
            p:stopRSVP()
        end
    end)

    it("keeps the focus position when controls appear and disappear", function()
        local h = Harness.new({pages = {"Hello reading"}})
        local p = h.plugin
        p:startRSVP()
        local first = h:paint()[1]
        p:pauseRSVP()
        local paused = h:paint()[1]
        assert.are.equal(first.x, paused.x)
        assert.are.equal(first.y, paused.y)
        assert.is_true(#h.painted > 1)
        p:resumeRSVP()
        local resumed = h:paint()[1]
        assert.are.equal(first.x, resumed.x)
        assert.are.equal(first.y, resumed.y)
        assert.are.equal(4, #h.painted)
        assert.is_nil(h.dirty[#h.dirty].region)
    end)

    it("quotes do not move the recognition point", function()
        local positions = {}
        for _, text in ipairs({"czyta", "„czyta”", "(czyta)", "czyta!!!"}) do
            local h = Harness.new({pages = {text}, settings = {focus_style = "guides"}})
            h.plugin:startRSVP()
            h:paint()
            positions[#positions + 1] = h.plugin.rsvp_widget.focus_x
            h.plugin:stopRSVP()
        end
        assert.is_number(positions[1])
        for _, value in ipairs(positions) do assert.are.equal(positions[1], value) end
    end)

    it("keeps the current word visible immediately after rotation while paused", function()
        local h = Harness.new({pages = {"książka dalej"}})
        local p = h.plugin
        p:startRSVP()
        h:paint()
        p:onSetDimensions({w = 800, h = 600})
        assert.is_true(p.paused)
        assert.are.equal("książka", h:paintedWord())
        assert.are.equal(1, p.current_word_index)
        assert.is_nil(p.rsvp_timer)
    end)

    it("hides guides independently without removing the group pivot", function()
        local h = Harness.new({pages = {"i nagle dalej"}, settings = {
            chunk_size = 2, ovp_alignment_enabled = true, focus_style = "none"}})
        h.plugin:startRSVP()
        assert.are.equal("i nagle", h:paintedWord())
        assert.are.equal("a", h.painted[2].text)
        assert.is_true(h.painted[2].bold)
        assert.are.equal(1, #h.draws)
    end)
end)

describe("FastReader Speeedy preference persistence #unit", function()
    it("preserves fractional pause multipliers and saved false values", function()
        local h = require("support/koreader").new({settings = {
            sentence_pause_multiplier = 1.2, paragraph_pause_multiplier = 1.8,
            context_pause_on_close = false, focus_mode = false, smart_speed = true,
            speed_ramp_target = 9000,
        }})
        local p = h.plugin
        assert.are.equal(1.2, p.sentence_pause_multiplier)
        assert.are.equal(1.8, p.paragraph_pause_multiplier)
        assert.are.equal(1600, p.speed_ramp_target)
        p:saveSettings()
        local fresh = h:newPlugin()
        assert.are.equal(1.2, fresh.sentence_pause_multiplier)
        assert.is_false(fresh.focus_mode)
        assert.is_false(fresh.context_pause_on_close)
        assert.is_true(fresh.smart_speed)
    end)
end)
