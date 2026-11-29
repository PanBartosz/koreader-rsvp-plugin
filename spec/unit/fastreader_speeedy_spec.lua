describe("FastReader Speeedy timing parity #unit", function()
    local Pacing = dofile("fastreader/pacing.lua")
    local cases = dofile("tests/reference/speeedy-cases.lua")
    for _, source in ipairs(cases) do
        local case = source
        it(case.name, function()
            local _, tokens = Pacing.tokenize(table.concat(case.words, " "))
            tokens[1].paragraph_start = case.paragraph_start
            local seconds = Pacing.duration(tokens, 1, #tokens, case.options, case.index)
            assert.is.near(case.expected_ms, seconds * 1000, 0.000001)
        end)
    end
end)

describe("FastReader Speeedy configuration #unit", function()
    local Harness = require("support/koreader")
    it("uses Speeedy factory timing until Smart Speed is explicitly selected", function()
        local p = Harness.new().plugin
        assert.are.equal(300, p.rsvp_speed)
        assert.is_false(p.smart_speed)
        assert.are.equal(2, p.sentence_pause_multiplier)
        assert.are.equal(1.8, p.paragraph_pause_multiplier)
        assert.is_true(p.context_pause_on_close)
        assert.is_false(p.comma_as_pause)
        assert.is_false(p.speed_ramp_enabled)
        assert.are.equal(500, p.speed_ramp_target)
        p:applyProfile("focus")
        assert.is_true(p.smart_speed)
        assert.are.equal(1, p.chunk_size)
        assert.is_true(p.focus_mode)
    end)

    it("ignores RC2 extras instead of adding hidden delay to the port", function()
        local h = Harness.new({pages = {"hello again"}, settings = {
            rsvp_speed = 300, smart_speed = true, start_delay = 0.6, warmup_words = 8,
            minimum_word_ms = 500, number_strength = 3, word_length_strength = 3,
        }})
        h.plugin:startRSVP()
        assert.is.near(0.2, h.queue[1].at, 0.000001)
        assert.are.equal(0, h.plugin.start_delay)
        assert.are.equal(0, h.plugin.minimum_word_ms)
    end)

    it("keeps the ramp index through pause, seeking and same-book restart", function()
        local h = Harness.new({pages = {string.rep("hello ", 40)}, settings = {
            rsvp_speed = 300, speed_ramp_enabled = true, speed_ramp_target = 500,
        }})
        local p = h.plugin
        p:startRSVP()
        h:advance(0.2)
        assert.are.equal(1, p.elapsed_words)
        p:pauseRSVP()
        p:resumeRSVP()
        assert.are.equal(1, p.elapsed_words)
        p:seekWord(10)
        assert.are.equal(9, p.elapsed_words)
        p:stopRSVP()
        p:startRSVP()
        assert.are.equal(9, p.elapsed_words)
    end)

    it("marks the first word of a new paragraph instead of delaying the preceding word", function()
        local Pacing = dofile("fastreader/pacing.lua")
        local _, tokens = Pacing.tokenize("hello.\n\nworld")
        assert.is_false(tokens[1].paragraph_start)
        assert.is_true(tokens[2].paragraph_start)
        local options = {rsvp_speed = 300}
        assert.is.near(0.6, Pacing.duration(tokens, 1, 1, options), 0.000001)
        assert.is.near(0.36, Pacing.duration(tokens, 2, 2, options), 0.000001)
    end)
end)
