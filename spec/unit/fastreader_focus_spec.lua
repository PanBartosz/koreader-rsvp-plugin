describe("FastReader focused playback #unit", function()
    local Harness = require("support/koreader")

    it("paints only the word and focus markers while playing", function()
        local h = Harness.new({pages = {"„Żółw” czyta książkę"}})
        h.plugin:startRSVP()
        local painted = h:paint()
        assert.are.equal(1, #painted)
        assert.are.equal("„Żółw”", painted[1].text)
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
            assert.are.equal(250, p.rsvp_speed)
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
        assert.are.equal(1, #h.painted)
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
        assert.are.equal("książka", h:paint()[1].text)
        assert.are.equal(1, p.current_word_index)
        assert.is_nil(p.rsvp_timer)
    end)

    it("makes grouped reading and single-word recognition mutually exclusive", function()
        local h = Harness.new({settings = {chunk_size = 2, ovp_alignment_enabled = true}})
        local p = h.plugin
        assert.is_false(p.ovp_alignment_enabled)
        h:menu()[4].callback()
        assert.is_true(p.ovp_alignment_enabled)
        assert.are.equal(1, p.chunk_size)
        assert.are.equal(1, h.saved.chunk_size)
        p.chunk_size = 3
        p:saveSettings()
        assert.is_false(p.ovp_alignment_enabled)
        p:applyProfile("focus")
        assert.are.equal(1, p.chunk_size)
        assert.is_true(p.ovp_alignment_enabled)
        p:applyProfile("comfort")
        assert.are.equal(2, p.chunk_size)
        assert.is_false(p.ovp_alignment_enabled)
        p:startRSVP()
        h:paint()
        assert.are.equal(1, #h.draws) -- white canvas, no single-word marker on a group
    end)
end)

describe("FastReader natural timing #unit", function()
    local Pacing = dofile("fastreader/pacing.lua")
    local function duration(word, options)
        local _, tokens = Pacing.tokenize(word)
        local defaults = {adaptive_pacing = true, rsvp_speed = 300, pause_strength = 1,
            word_length_strength = 1, short_word_boost = 30, number_strength = 1,
            clause_pause = 0.4, sentence_pause = 1, paragraph_pause = 2, aside_pause = 0.15,
            minimum_word_ms = 120}
        for key, value in pairs(options or {}) do defaults[key] = value end
        return Pacing.duration(tokens, 1, #tokens, defaults, 0)
    end

    it("uses lexical length, with gradually longer dwell and no quote penalty", function()
        assert.is.near(0.2, duration("czyta"), 0.000001)
        assert.is.near(duration("czyta"), duration("„czyta”"), 0.000001)
        assert.is.near(0.22, duration("księga"), 0.000001)
        assert.is_true(duration("przeciwieństwo") > duration("księga"))
        assert.is_true(duration("przeciwieństwo") <= 0.4)
    end)

    it("can accelerate common Polish words without accelerating numbers", function()
        assert.is.near(0.2 / 1.3, duration("jest"), 0.000001)
        assert.is.near(0.2, duration("jest", {short_word_boost = 0}), 0.000001)
        assert.is_true(duration("123") > 0.2)
        assert.is_true(duration("123456") > duration("123"))
    end)

    it("keeps independent pause controls and a floor for short exposures", function()
        assert.is.near(0.12, duration("i", {rsvp_speed = 1000}), 0.000001)
        assert.is.near(0.2, duration("czyta.", {sentence_pause = 0}), 0.000001)
        assert.is.near(0.6, duration("czyta.", {sentence_pause = 2}), 0.000001)
        assert.is.near(0.2, duration("przeciwieństwo", {word_length_strength = 0}), 0.000001)
        assert.is.near(0.23, duration("(czyta)"), 0.000001)
        assert.is.near(0.2, duration("(czyta)", {aside_pause = 0}), 0.000001)
    end)

    it("sums every visible word's dwell and applies the boundary pause only once", function()
        assert.is.near(duration("i") + duration("przeciwieństwo."),
            duration("i przeciwieństwo."), 0.000001)
        assert.is.near(0.12, duration("i przeciwieństwo.",
            {adaptive_pacing = false, rsvp_speed = 1000}), 0.000001)
    end)

    it("does not count Polish combining accents or punctuation as extra letters", function()
        local _, tokens = Pacing.tokenize("ŻE „księga” ksie\204\168ga")
        assert.are.equal(2, tokens[1].length)
        assert.is_true(tokens[1].common)
        assert.are.equal(6, tokens[2].length)
        assert.are.equal(6, tokens[3].length)
    end)

    it("preserves fractional timing preferences and disabling the focused screen", function()
        local h = require("support/koreader").new({settings = {
            clause_pause = 0.4, aside_pause = 0.15, focus_mode = false,
            short_word_boost = 500, minimum_word_ms = -10, word_length_strength = 0 / 0,
        }})
        local p = h.plugin
        assert.are.equal(0.4, p.clause_pause)
        assert.are.equal(0.15, p.aside_pause)
        assert.are.equal(50, p.short_word_boost)
        assert.are.equal(0, p.minimum_word_ms)
        assert.are.equal(1, p.word_length_strength)
        p:saveSettings()
        local fresh = h:newPlugin()
        assert.are.equal(0.15, fresh.aside_pause)
        assert.is_false(fresh.focus_mode)
    end)
end)
