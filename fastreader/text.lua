-- Extract the native visible page, retaining its source range for scroll overlap.
local InfoMessage = require("ui/widget/infomessage")
local UIManager = require("ui/uimanager")
local Screen = require("device").screen
local Pacing = require("fastreader/pacing")
local logger = require("logger")
local _ = require("gettext")
local Text = {}

function Text:extractWordsFromCurrentPage()
    self.tokens, self.page_start_index = {}, 1
    self.page_selection, self.extraction_failed = nil, false
    local document = self.ui.document
    if not document then self.extraction_failed = true; return {} end
    local ok, result = pcall(function()
        if self.ui.rolling then
            local selection = document:getTextFromPositions({x = 0, y = 0},
                {x = Screen:getWidth(), y = Screen:getHeight()}, true)
            if not selection then return "" end -- native image/blank page
            self.page_selection = selection
            if type(selection.text) == "string" then return selection.text end
            -- A fallback is safe only with two known endpoints. Asking for the
            -- same XPointer twice returns one character, not the visible page!
            if selection.pos0 and selection.pos1 and selection.pos0 ~= selection.pos1
                and document.getTextFromXPointers then
                return document:getTextFromXPointers(selection.pos0, selection.pos1, false)
            end
            error("No text or valid selection range")
        elseif self.ui.paging then
            local page = self.ui.paging.current_page
            if not page or not document.getPageText then error("No page text provider") end
            local page_text = document:getPageText(page)
            if type(page_text) == "table" then
                local words = {}
                for _, line in ipairs(page_text) do
                    for _, box in ipairs(line) do
                        if type(box.word) == "string" then words[#words + 1] = box.word end
                    end
                end
                return table.concat(words, " ")
            end
            return page_text or ""
        end
        error("Unsupported document provider")
    end)
    if not ok or type(result) ~= "string" then
        self.extraction_failed = true
        logger.warn("FastReader: text extraction failed", result)
        UIManager:show(InfoMessage:new{
            text = _("Cannot extract text from this document type"), timeout = 3,
        })
        return {}
    end
    local words, tokens = Pacing.tokenize(result, self.ui.rolling ~= nil)
    self.tokens = tokens
    local selection, previous = self.page_selection, self.continuation_end
    if selection and previous and selection.pos0 and selection.pos1
        and document.compareXPointers and document.getTextFromXPointers then
        -- Keep the full page for context and restart fingerprints; advance only
        -- the cursor over text already shown on an overlapping scroll screen.
        local overlap_ok, overlap = pcall(function()
            if document:compareXPointers(selection.pos0, previous) ~= 1 then return nil end
            local endpoint = previous
            if document:compareXPointers(selection.pos1, previous) == 1 then
                endpoint = selection.pos1
            end
            return document:getTextFromXPointers(selection.pos0, endpoint, false)
        end)
        if overlap_ok and type(overlap) == "string" then
            local prefix = Pacing.tokenize(overlap, true)
            local matches = #prefix <= #words
            for i, word in ipairs(prefix) do
                if words[i] ~= word then matches = false; break end
            end
            if matches then self.page_start_index = #prefix + 1 end
        end
    end
    return words
end

return Text
