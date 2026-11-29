describe("FastReader extraction #unit", function()
    local Harness = require("support/koreader")
    it("preserves punctuation, Unicode and internal word structure", function()
        local h = Harness.new({string_page_text = true,
            pages = {"  (Hello!),\tworld...\n--- can't well-known 42. Привет! Żółw"}})
        assert.are.same({"(Hello!),", "world...", "---", "can't", "well-known", "42.",
            "Привет!", "Żółw"}, h.plugin:extractWordsFromCurrentPage())
    end)

    it("reads native MuPDF line and word boxes in order", function()
        local h = Harness.new({pages = {{
            {{word = "Hello,", x0 = 10}, {word = "world!", x0 = 70}, x0 = 10},
            {{word = "日本語"}}, size = 256,
        }}})
        assert.are.same({"Hello,", "world!", "日本語"}, h.plugin:extractWordsFromCurrentPage())
        h.plugin:startRSVP()
        assert.are.equal("Hello,", h:paint()[1].text)
    end)

    it("selects the native screen range without drawing a highlight", function()
        local h = Harness.new({rolling = true})
        h.document.getTextFromPositions = function(_, a, b, no_highlight)
            assert.are.same({x = 0, y = 0}, a)
            assert.are.same({x = 600, y = 800}, b)
            assert.is_true(no_highlight)
            return {text = "screen text", pos0 = "start", pos1 = "finish"}
        end
        h.document.getTextFromXPointers = function() error("unnecessary fallback") end
        assert.are.same({"screen", "text"}, h.plugin:extractWordsFromCurrentPage())
        assert.are.equal("finish", h.plugin.page_selection.pos1)
    end)

    it("uses a string XPointer fallback only with a complete known range", function()
        local h = Harness.new({rolling = true})
        h.document.getTextFromPositions = function() return {pos0 = "start", pos1 = "end"} end
        h.document.getTextFromXPointers = function(_, first, last, draw)
            assert.are.equal("start", first)
            assert.are.equal("end", last)
            assert.is_false(draw)
            return "fallback, works!"
        end
        assert.are.same({"fallback,", "works!"}, h.plugin:extractWordsFromCurrentPage())
    end)

    it("rejects the old same-XPointer fallback that could skip all but one character", function()
        local h = Harness.new({rolling = true})
        h.document.getTextFromPositions = function() return {pos0 = "same", pos1 = "same"} end
        h.document.getTextFromXPointers = function() error("must not select one character") end
        assert.are.same({}, h.plugin:extractWordsFromCurrentPage())
        assert.is_true(h.plugin.extraction_failed)
    end)

    it("distinguishes crengine paragraph breaks from PDF line wraps", function()
        local a = Harness.new({rolling = true, pages = {"First paragraph\nSecond paragraph"}})
        a.plugin:extractWordsFromCurrentPage()
        assert.is_true(a.plugin.tokens[2].paragraph_end)
        local b = Harness.new({pages = {"First line\nSecond line"}})
        b.plugin:extractWordsFromCurrentPage()
        assert.is_false(b.plugin.tokens[2].paragraph_end)
    end)

    for _, rolling in ipairs({false, true}) do
        local is_rolling = rolling
        it("treats native blank pages as empty rather than provider failures: " ..
            tostring(is_rolling), function()
            local h = Harness.new({rolling = is_rolling, pages = {" \n\t"}})
            assert.are.same({}, h.plugin:extractWordsFromCurrentPage())
            assert.is_false(h.plugin.extraction_failed)
            h.plugin:startRSVP()
            assert.is_false(h.plugin.rsvp_enabled)
            assert.are.equal(0, #h.queue)
        end)

        it("reports a provider exception without starting a timer: " ..
            tostring(is_rolling), function()
            local h = Harness.new({rolling = is_rolling})
            local method = is_rolling and "getTextFromPositions" or "getPageText"
            h.document[method] = function() error("broken provider") end
            h.plugin:startRSVP()
            assert.is_true(h.plugin.extraction_failed)
            assert.is_false(h.plugin.rsvp_enabled)
            assert.are.equal(0, #h.queue)
            assert.are.equal("Cannot extract text from this document type", h.shown[1].widget.text)
        end)
    end

    it("handles unsupported and missing documents safely", function()
        local h = Harness.new()
        h.ui.paging = nil
        assert.are.same({}, h.plugin:extractWordsFromCurrentPage())
        assert.is_true(h.plugin.extraction_failed)
        h.ui.document = nil
        assert.are.same({}, h.plugin:extractWordsFromCurrentPage())
    end)
end)
