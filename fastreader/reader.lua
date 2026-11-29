-- Session state and navigation. Exactly one dwell timer belongs to a session.
local InfoMessage = require("ui/widget/infomessage")
local UIManager = require("ui/uimanager")
local Screen = require("device").screen
local logger = require("logger")
local RSVPWidget = require("fastreader/widget")
local Pacing = require("fastreader/pacing")
local _ = require("fastreader/i18n")
local Reader = {}

function Reader:cancelTick()
    if self.rsvp_timer then UIManager:unschedule(self.rsvp_timer) end
    self.rsvp_timer = nil
end

function Reader:scheduleTick(delay)
    self:cancelTick()
    if not self.rsvp_enabled or self.paused or self.pending_resume_task then return end
    local task
    task = function()
        if self.rsvp_timer ~= task then return end -- stale callbacks cannot touch a new session
        self.rsvp_timer = nil
        self:rsvpTick()
    end
    self.rsvp_timer = task
    UIManager:scheduleIn(delay or Pacing.duration(self.tokens, self.current_word_index,
        self.chunk_end, self, self.elapsed_words), task)
end

function Reader:prepareChunk()
    self.chunk_end = Pacing.chunkEnd(self.tokens, self.current_word_index, self.chunk_size)
end

function Reader:showRSVPWord(current_word)
    if not current_word or current_word == "" then return end
    self:prepareChunk()
    if not self.rsvp_widget then
        self.rsvp_widget = RSVPWidget:new{ plugin = self }
        self.rsvp_widget:updateWord(self.words, self.current_word_index)
        UIManager:show(self.rsvp_widget, self.rsvp_widget.dithered and "[partial]" or "ui")
        return
    end
    if self.rsvp_widget.dimen.w ~= Screen:getWidth()
        or self.rsvp_widget.dimen.h ~= Screen:getHeight() then
        self:onSetDimensions({ w = Screen:getWidth(), h = Screen:getHeight() })
    end
    self.rsvp_widget:updateWord(self.words, self.current_word_index)
    self.frames_since_clean = (self.frames_since_clean or 0) + 1
    local mode = self.refresh_mode == "partial" and "[partial]" or self.refresh_mode
    if self.paused then mode = "ui"
    elseif self.cleanup_every > 0 and self.frames_since_clean >= self.cleanup_every then
        mode = "flashui"
        self.frames_since_clean = 0
    end
    UIManager:setDirty(self.rsvp_widget, mode, self.rsvp_widget.refresh_dimen)
end

function Reader:onSetDimensions(dimen)
    if not self.rsvp_widget then return end
    if dimen and (self.rsvp_widget.dimen.w ~= dimen.w or self.rsvp_widget.dimen.h ~= dimen.h) then
        self:pauseRSVP()
        self.needs_reanchor = true
    end
    self.rsvp_widget:onSetDimensions(dimen)
end
Reader.onScreenResize = Reader.onSetDimensions

function Reader:startRSVP()
    if self.rsvp_enabled then return end
    self:enableContinuousView()
    self.continuation_end = nil
    self.words = self:extractWordsFromCurrentPage()
    if #self.words == 0 then
        if not self.extraction_failed then
            UIManager:show(InfoMessage:new{ text = _("No readable text on this page."), timeout = 3 })
        end
        return
    end
    self.loaded_page_hash = self:getCurrentPageHash()
    self.rsvp_enabled, self.paused = true, false
    self.elapsed_words, self.frames_since_clean = 0, 0
    self.needs_reanchor = false
    local resume = self:shouldResumeFromLastPosition()
    self.current_word_index = resume and self.last_word_index or 1
    self.elapsed_words = resume and (self.last_timing_index or self.current_word_index - 1) or 0
    self:showRSVPWord(self.words[self.current_word_index])
    if self.show_position_indicator and not self.focus_mode and self.current_word_index > 1 then
        self:showPositionIndicator()
    end
    self:scheduleTick()
end

function Reader:pauseRSVP()
    if not self.rsvp_enabled then return end
    self.paused = true
    self:cancelTick()
    self:hidePositionIndicator()
    self:updateLastReadPosition()
    if self.rsvp_widget then UIManager:setDirty(self.rsvp_widget, self.rsvp_widget.dithered and "[partial]" or "ui") end
end

function Reader:resumeRSVP()
    if not self.rsvp_enabled then return end
    if self.needs_reanchor then
        -- Reflow changes page content. Match a short exact phrase, only when unique.
        local phrase = table.concat(self.words, " ", self.current_word_index,
            math.min(#self.words, self.current_word_index + 3))
        local words = self:extractWordsFromCurrentPage()
        if #words == 0 then self:stopRSVP(); return end
        local match, count = 1, 0
        for i = 1, #words do
            if table.concat(words, " ", i, math.min(#words, i + 3)) == phrase then
                match, count = i, count + 1
            end
        end
        self.words, self.current_word_index = words, count == 1 and match or 1
        self.loaded_page_hash = self:getCurrentPageHash()
        self.needs_reanchor = false
        if count ~= 1 then
            self:showRSVPWord(self.words[self.current_word_index])
            UIManager:show(InfoMessage:new{
                text = _("Layout changed. Position could not be matched safely. " ..
                    "Check the context, then press Play to continue from this page."),
            })
            return
        end
    end
    self.paused = false
    if not self.pending_resume_task then
        self:showRSVPWord(self.words[self.current_word_index])
        self:scheduleTick()
    end
    if self.rsvp_widget then UIManager:setDirty(self.rsvp_widget, self.rsvp_widget.dithered and "[partial]" or "ui") end
end

function Reader:togglePause()
    if self.paused then self:resumeRSVP() else self:pauseRSVP() end
end

function Reader:seekWord(index)
    if not self.rsvp_enabled or self.pending_resume_task then return end
    self:pauseRSVP()
    local next_index = math.max(1, math.min(#self.words, index))
    self.elapsed_words = math.max(0, self.elapsed_words + next_index - self.current_word_index)
    self.current_word_index = next_index
    self:showRSVPWord(self.words[self.current_word_index])
    self:updateLastReadPosition()
end

function Reader:rewindSentence()
    self:seekWord(Pacing.sentenceStart(self.tokens, self.current_word_index, true))
end

function Reader:nextSentence()
    for i = self.current_word_index, #self.tokens - 1 do
        if self.tokens[i].sentence_end then self:seekWord(i + 1); return end
    end
    self:seekWord(#self.words)
end

function Reader:changeSpeed(delta)
    self.rsvp_speed = math.max(50, math.min(1600, self.rsvp_speed + delta))
    self:saveSettings()
    if self.rsvp_enabled then
        if self.rsvp_widget then UIManager:setDirty(self.rsvp_widget, self.rsvp_widget.dithered and "[partial]" or "ui") end
        self:scheduleTick()
    end
end

function Reader:stopRSVP()
    if not self.rsvp_enabled then return end
    self:updateLastReadPosition()
    self.rsvp_enabled, self.paused = false, false
    self:cancelTick()
    if self.pending_resume_task then UIManager:unschedule(self.pending_resume_task) end
    self.pending_resume_task = nil
    if self.rsvp_widget then
        local widget = self.rsvp_widget
        UIManager:close(widget, "ui")
        widget:freeWidgets()
        self.rsvp_widget = nil
    end
    self:hidePositionIndicator()
    if self.player_menu then UIManager:close(self.player_menu); self.player_menu = nil end
    if self.long_word_viewer then UIManager:close(self.long_word_viewer); self.long_word_viewer = nil end
    self:restoreOriginalView()
end

function Reader:rsvpTick()
    if not self.rsvp_enabled or self.paused or #self.words == 0 then return end
    -- Recompute after explicit navigation; a caller may have changed the cursor.
    if self.rsvp_widget.current_index ~= self.current_word_index then self:prepareChunk() end
    local consumed = self.chunk_end - self.current_word_index + 1
    self.current_word_index = self.chunk_end + 1
    self.elapsed_words = self.elapsed_words + consumed
    if self.current_word_index <= #self.words then
        self:showRSVPWord(self.words[self.current_word_index])
        self:scheduleTick()
    else
        self:goToNextPageAndContinueRSVP()
    end
end

function Reader:continueRSVPWithNewPage()
    if not self.rsvp_enabled then return end
    local words = self:extractWordsFromCurrentPage()
    if self.extraction_failed then self:stopRSVP(); return end
    if #words == 0 or self.page_start_index > #words then
        self:goToNextPageAndContinueRSVP(); return
    end
    self.words, self.current_word_index = words, self.page_start_index
    self.loaded_page_hash = self:getCurrentPageHash()
    self.last_page_hash, self.last_word_index = nil, 1
    self:showRSVPWord(self.words[self.current_word_index])
    self:updateLastReadPosition()
    self:scheduleTick()
end

function Reader:toggleRSVP()
    if self.rsvp_enabled then self:stopRSVP() else self:startRSVP() end
end

function Reader:shouldResumeFromLastPosition()
    local saved = self.ui.doc_settings and self.ui.doc_settings:readSetting("fastreader_cursor")
    if type(saved) == "table" then
        self.last_page_hash, self.last_word_index = saved.page, saved.index
        self.last_text_fingerprint = saved.fingerprint
        local timing = saved.timing_index
        self.last_timing_index = type(timing) == "number" and timing >= 0
            and timing < math.huge and timing == math.floor(timing) and timing or nil
    end
    return self.last_page_hash == self:getCurrentPageHash()
        and type(self.last_word_index) == "number" and self.last_word_index > 1
        and self.last_word_index <= #self.words
        and self.last_word_index == math.floor(self.last_word_index)
        and self.last_text_fingerprint == Pacing.fingerprint(self.words)
end

function Reader:updateLastReadPosition()
    if #self.words == 0 or self.pending_resume_task or self.needs_reanchor then return end
    local page = self:getCurrentPageHash()
    if self.loaded_page_hash and self.loaded_page_hash ~= page then return end
    self.last_page_hash = page
    self.last_word_index = self.current_word_index
    self.last_text_fingerprint = Pacing.fingerprint(self.words)
    if self.ui.doc_settings then
        self.ui.doc_settings:saveSetting("fastreader_cursor", {
            page = self.last_page_hash, index = self.last_word_index,
            fingerprint = self.last_text_fingerprint, timing_index = self.elapsed_words,
        })
        self.ui.doc_settings:flush()
    end
end

function Reader:goToNextPageAndContinueRSVP()
    if self.page_selection and self.page_selection.pos1 then
        local endpoint = self.page_selection.pos1
        local doc = self.ui.document
        if not self.continuation_end or not doc.compareXPointers
            or doc:compareXPointers(self.continuation_end, endpoint) == 1 then
            self.continuation_end = endpoint
        end
    end
    -- Try to go to next page
    local success

    if self.ui.paging then
        -- For paged documents (PDF, DjVu, etc.)
        local current_page = self.ui.paging.current_page
        local total_pages = self.ui.document:getPageCount()

        if current_page < total_pages then
            self.ui.paging:onGotoPage(current_page + 1)
            success = true
            logger.info("FastReader: Moved to page " .. (current_page + 1))
        else
            logger.info("FastReader: Already at last page")
            self:stopRSVP()
            UIManager:show(InfoMessage:new{
                text = _("End of document reached"),
                timeout = 2,
            })
            return
        end

    elseif self.ui.rolling then
        -- For reflowable documents (EPUB, FB2, etc.)
        -- Try to scroll down by one screen
        local Event = require("ui/event")
        local previous_page_hash = self:getCurrentPageHash()
        local ret = self.ui:handleEvent(Event:new("GotoViewRel", 1))
        -- ReaderRolling consumes this event even when already at the end.
        if ret and self:getCurrentPageHash() ~= previous_page_hash then
            success = true
            logger.info("FastReader: Scrolled to next screen in rolling mode")
        else
            logger.info("FastReader: Could not scroll further in rolling mode")
            self:stopRSVP()
            UIManager:show(InfoMessage:new{
                text = _("End of document reached"),
                timeout = 2,
            })
            return
        end
    else
        logger.warn("FastReader: Unknown document type")
        self:stopRSVP()
        return
    end

    if success then
        -- Small delay to let the page render, then extract words and continue
        if self.pending_resume_task then
            UIManager:unschedule(self.pending_resume_task)
        end
        local task
        task = function()
            if self.pending_resume_task ~= task then return end
            self.pending_resume_task = nil
            self:continueRSVPWithNewPage()
        end
        self.pending_resume_task = task
        UIManager:scheduleIn(0.1, task)
    end
end

function Reader:getCurrentPageHash()
    -- Create a hash to identify current page content and position
    local hash_data = ""

    if self.ui.paging then
        -- For paged documents, use page number
        hash_data = "page_" .. tostring(self.ui.paging.current_page)
    elseif self.ui.rolling then
        -- For rolling documents, use xpointer or position
        local xpointer = self.ui.rolling:getBookLocation()
        hash_data = "rolling_" .. tostring(xpointer or "unknown")
    end

    -- Add document file path to make hash unique per document
    if self.ui.document and self.ui.document.file then
        hash_data = hash_data .. "_" .. self.ui.document.file
    end

    return hash_data
end

function Reader:enableContinuousView()
    -- Save original view mode
    if self.ui.rolling then
        -- Already in continuous mode for reflowable documents
        logger.info("FastReader: Document already in rolling mode")
        return true
    elseif self.ui.paging then
        -- For paged documents, save original mode
        self.original_view_mode = "paging"
        logger.info("FastReader: Document in paging mode, will use page-by-page navigation")

        -- Try to enable scroll mode if document supports it
        if self.ui.document.provider == "crengine" then
            -- This is a reflowable document in paging mode, could switch to scroll
            logger.info("FastReader: Could potentially switch to scroll mode for crengine document")
        elseif self.ui.document.provider == "mupdf" then
            -- PDF document - can't really switch to continuous, but we'll handle page navigation
            logger.info("FastReader: PDF document - will use page-by-page navigation")
        end

        return true
    end
    logger.warn("FastReader: Unknown document type")
    return false
end

function Reader:restoreOriginalView()
    if self.original_view_mode and self.original_view_mode == "paging" then
        -- Restore paging mode if it was originally used
        -- Implementation would depend on KOReader's internal APIs
        self.original_view_mode = nil
    end
end


return Reader
