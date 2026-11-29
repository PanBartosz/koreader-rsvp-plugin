describe("FastReader adaptive sessions #unit", function()
    local Harness = require("support/koreader")

    it("preserves punctuation, Polish quotes and paragraph boundaries", function()
        local h = Harness.new({ rolling = true,
            pages = { "„Żółw”, dr. Nowak: 3.14!\n\nNowy akapit…" } })
        local p = h.plugin
        assert.are.same({ "„Żółw”,", "dr.", "Nowak:", "3.14!", "Nowy", "akapit…" },
            p:extractWordsFromCurrentPage())
        assert.is_true(p.tokens[4].paragraph_end)
        assert.is_false(p.tokens[2].sentence_end)
        assert.is_true(p.tokens[6].sentence_end)
    end)

    it("presents real groups without swallowing a sentence boundary", function()
        local h = Harness.new({ pages = { "One two. Three four five." },
            settings = { chunk_size = 3, adaptive_pacing = false } })
        local p = h.plugin
        p:startRSVP()
        assert.are.equal(2, p.chunk_end)
        assert.is.near(0.48, h.queue[1].at, 0.000001)
        h:advance(0.48)
        assert.are.equal(3, p.current_word_index)
        assert.are.equal(5, p.chunk_end)
    end)

    it("gives punctuation and long Unicode words additional time", function()
        local h = Harness.new({ pages = { "Hi, przeciwieństwo. end" },
            settings = { adaptive_pacing = true } })
        local p = h.plugin
        p:startRSVP()
        assert.is_true(h.queue[1].at > 0.24)
        local first = h.queue[1].at
        h:advance(first)
        assert.is_true(h.queue[1].at - first > 0.48)
    end)

    it("pauses during a page transition without consuming the new page", function()
        local h = Harness.new({ pages = { "one", "two three" } })
        local p = h.plugin
        p:startRSVP()
        h:advance(0.24)
        p:pauseRSVP()
        h:advance(1)
        assert.is_true(p.paused)
        assert.is_nil(p.rsvp_timer)
        assert.are.equal("two", p.words[p.current_word_index])
        p:resumeRSVP()
        h:advance(0.24)
        assert.are.equal(2, p.current_word_index)
    end)

    it("stale callbacks cannot advance a restarted session", function()
        local h = Harness.new()
        local p = h.plugin
        p:startRSVP()
        local old_tick = p.rsvp_timer
        p:stopRSVP()
        p:startRSVP()
        local current = p.rsvp_timer
        old_tick()
        assert.are.equal(1, p.current_word_index)
        assert.are.equal(current, p.rsvp_timer)
        assert.are.equal(1, #h.queue)
    end)

    it("suspending pauses and waking does not silently resume", function()
        local h = Harness.new()
        local p = h.plugin
        p:startRSVP()
        p:onSuspend()
        assert.is_true(p.paused)
        h:advance(60)
        assert.are.equal(1, p.current_word_index)
        assert.is_nil(p.rsvp_timer)
    end)

    it("rewinds to a sentence and stays paused for context", function()
        local h = Harness.new({ pages = { "First sentence. Second longer sentence. End." } })
        local p = h.plugin
        p:startRSVP()
        p.current_word_index = 5
        p:rewindSentence()
        assert.are.equal(3, p.current_word_index)
        assert.is_true(p.paused)
        p:rewindSentence()
        assert.are.equal(1, p.current_word_index)
    end)

    it("persists a validated per-book cursor and rejects changed text", function()
        local h = Harness.new()
        local p = h.plugin
        p:startRSVP()
        h:advance(0.24)
        p:stopRSVP()
        local fresh = h:newPlugin()
        fresh:startRSVP()
        assert.are.equal(2, fresh.current_word_index)
        fresh:stopRSVP()
        h.pages[1] = "new revised content"
        fresh:startRSVP()
        assert.are.equal(1, fresh.current_word_index)
    end)

    it("rotation pauses before text geometry is changed", function()
        local h = Harness.new()
        h.plugin:startRSVP()
        h.plugin:onSetDimensions({ w = 800, h = 600 })
        assert.is_true(h.plugin.paused)
        h:advance(3)
        assert.are.equal(1, h.plugin.current_word_index)
    end)

    it("stops at a provider failure instead of silently skipping unread pages", function()
        local h = Harness.new({pages = {"one", "broken", "unread"}})
        local original = h.document.getPageText
        h.document.getPageText = function(doc, page)
            if page == 2 then error("damaged page") end
            return original(doc, page)
        end
        h.plugin:startRSVP()
        h:advance(0.5)
        assert.are.equal(2, h.page)
        assert.is_false(h.plugin.rsvp_enabled)
        assert.are.equal(0, #h.queue)
    end)

    it("skips an overlap using positions, without dropping it from the saved page", function()
        local h = Harness.new({rolling = true, pages = {"one two", "two three four"}})
        h.document.getTextFromPositions = function()
            return h.page == 1 and {text = "one two", pos0 = "1", pos1 = "3"}
                or {text = "two three four", pos0 = "2", pos1 = "5"}
        end
        h.document.compareXPointers = function(_, a, b)
            return tonumber(a) < tonumber(b) and 1 or (a == b and 0 or -1)
        end
        h.document.getTextFromXPointers = function(_, a, b)
            assert.are.equal("2", a)
            assert.are.equal("3", b)
            return "two"
        end
        local p = h.plugin
        p:startRSVP()
        h:advance(0.58)
        assert.are.same({"two", "three", "four"}, p.words)
        assert.are.equal(2, p.current_word_index)
        p:stopRSVP()
        p:startRSVP()
        assert.are.equal(2, p.current_word_index)
    end)
end)
