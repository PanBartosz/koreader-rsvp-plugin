-- A quiet, monochrome player. Only the focus band refreshes while playing.
local UIManager = require("ui/uimanager")
local TextWidget = require("ui/widget/textwidget")
local TextBoxWidget = require("ui/widget/textboxwidget")
local Font = require("ui/font")
local Geom = require("ui/geometry")
local RenderText = require("ui/rendertext")
local BB = require("ffi/blitbuffer")
local Device = require("device")
local Screen = Device.screen
local GestureRange = require("ui/gesturerange")
local Pacing = require("fastreader/pacing")
local _ = require("fastreader/i18n")
local T = require("ffi/util").template
local ok, InputContainer = pcall(require, "ui/widget/container/inputcontainer")
if not ok then InputContainer = require("ui/widget/inputcontainer") end

local Widget = InputContainer:extend{ name = "fastreader_rsvp_widget" }
local function scaled(n) return Screen:scaleBySize(n) end
local function getFace(name, size)
    return Font:getFace(name, size) or Font:getFace("cfont", size)
end
local function width(text, face, bold)
    return math.floor(RenderText:sizeUtf8Text(0, 100000, face, text, true, bold).x or 0)
end
local function inside(rect, pos)
    return pos.x >= rect.x and pos.x < rect.x + rect.w
        and pos.y >= rect.y and pos.y < rect.y + rect.h
end
local function anchor(word, face)
    local chars, core = Pacing.coreChars(word)
    local count = #core
    local pivot = count <= 1 and 1 or (count <= 5 and 2 or (count <= 9 and 3 or 4))
    local index = core[pivot] or 1
    local left = width(table.concat(chars, "", 1, index - 1), face, true)
    local letter = width(chars[index] or "", face, true)
    return left + letter / 2, left, letter
end

function Widget:init()
    self.word_widgets, self.labels, self.context_hits = {}, {}, {}
    self:updateDimensions()
    self.key_events = { Close = { { "Back" }, doc = "close RSVP reader" } }
end

function Widget:updateDimensions(dimen)
    local sw, sh = (dimen and dimen.w) or Screen:getWidth(),
        (dimen and dimen.h) or Screen:getHeight()
    self.dimen = Geom:new{ x = 0, y = 0, w = sw, h = sh }
    local margin = scaled(24)
    self.text_padding = scaled(18)
    self.box_dimen = Geom:new{ x = margin, y = math.floor(sh * 0.38),
        w = sw - margin * 2, h = math.min(scaled(120), math.floor(sh * 0.24)) }
    self.anchor_face = getFace(self.plugin.font_face, self.plugin.font_size)
    self.secondary_face = getFace(self.plugin.font_face, math.max(16, self.plugin.font_size - 6))
    local h = math.min(scaled(44), math.floor(sh / 12))
    self.controls = {}
    local available = math.min(sw - margin * 2, scaled(360))
    local left = math.floor((sw - available) / 2)
    for i = 1, 3 do
        self.controls[i] = Geom:new{ x = left + math.floor((i - 1) * available / 3),
            y = sh - margin - h * 2 - scaled(8), w = math.floor(available / 3), h = h }
    end
    self.back_button = Geom:new{ x = margin, y = scaled(12), w = scaled(100), h = h }
    self.controls[4] = self.back_button -- retain the existing exit control contract
    self.settings_button = Geom:new{ x = sw - margin - scaled(110), y = scaled(12),
        w = scaled(110), h = h }
    self.speed_down = Geom:new{ x = left, y = sh - margin - h, w = scaled(64), h = h }
    self.speed_up = Geom:new{ x = left + available - scaled(64), y = sh - margin - h,
        w = scaled(64), h = h }
    self.speed_label = Geom:new{ x = left + scaled(64), y = sh - margin - h,
        w = available - scaled(128), h = h }
    self.ges_events = {
        Tap = { GestureRange:new{ ges = "tap", range = self.dimen } },
        Swipe = { GestureRange:new{ ges = "swipe", range = self.dimen } },
        Hold = { GestureRange:new{ ges = "hold", range = self.dimen } },
    }
end

function Widget:handleResize(dimen)
    local sw, sh = (dimen and dimen.w) or Screen:getWidth(),
        (dimen and dimen.h) or Screen:getHeight()
    if self.dimen.w == sw and self.dimen.h == sh then return end
    if self.plugin.rsvp_enabled then
        self.plugin:pauseRSVP()
        self.plugin.needs_reanchor = true
    end
    self:freeWidgets()
    self:updateDimensions(dimen)
    if self.words and self.current_index then self:updateWord(self.words, self.current_index) end
    UIManager:setDirty(nil, "full")
end
function Widget:onSetDimensions(dimen) self:handleResize(dimen); return false end
Widget.onScreenResize = Widget.onSetDimensions

function Widget:onTap(arg, ges)
    local p, pos = self.plugin, ges and ges.pos
    -- Hidden controls must not remain invisible touch targets.
    if p.focus_mode and not p.paused then p:pauseRSVP(); return true end
    if pos then
        if self.overflow and inside(self.box_dimen, pos) then
            local viewer = require("ui/widget/textviewer"):new{
                title = _("Long word"), text = self.display_text,
                close_callback = function() p.long_word_viewer = nil end,
            }
            p.long_word_viewer = viewer
            UIManager:show(viewer)
            return true
        end
        if inside(self.speed_down, pos) then p:changeSpeed(-10); return true end
        if inside(self.speed_up, pos) then p:changeSpeed(10); return true end
        if inside(self.settings_button, pos) then p:showPlayerSettings(); return true end
        for i, rect in ipairs(self.controls) do
            if inside(rect, pos) then
                if i == 1 then p:rewindSentence()
                elseif i == 2 then p:togglePause()
                elseif i == 3 then p:nextSentence()
                else p:stopRSVP() end
                return true
            end
        end
        if p.paused then
            for _, hit in ipairs(self.context_hits) do
                if inside(hit, pos) then p:seekWord(hit.index); return true end
            end
        end
    end
    p:togglePause()
    return true
end

function Widget:onSwipe(_, ges)
    if ges and ges.direction == "west" then self.plugin:rewindSentence()
    elseif ges and ges.direction == "east" then self.plugin:nextSentence()
    elseif ges and ges.direction == "north" then self.plugin:changeSpeed(10)
    elseif ges and ges.direction == "south" then self.plugin:changeSpeed(-10) end
    return true
end
function Widget:onHold() self.plugin:pauseRSVP(); return true end
function Widget:onClose() self.plugin:stopRSVP(); return true end
function Widget:onKeyPress(key)
    if self.plugin:onKeyPress(key) then return true end
    if InputContainer.onKeyPress then return InputContainer.onKeyPress(self, key) end
end

function Widget:freeWidgets()
    for _, group in ipairs({ self.word_widgets, self.labels }) do
        for _, widget in pairs(group or {}) do widget:free() end
    end
    if self.wrapped then self.wrapped:free(); self.wrapped = nil end
    self.word_widgets, self.labels, self.context_hits = {}, {}, {}
end

function Widget:label(id, text, size, bold, max_width)
    local face = Font:getFace("cfont", size)
    local widget = self.labels[id]
    if widget and (widget.face ~= face or widget.bold ~= bold) then
        widget:free(); widget = nil
    end
    if not widget then
        widget = TextWidget:new{ text = text, face = face, bold = bold, padding = 0 }
        self.labels[id] = widget
    else widget:setText(text) end
    widget:setMaxWidth(max_width)
    return widget
end

function Widget:centerLabel(bb, id, text, rect, size, bold)
    local label = self:label(id, text, size, bold, rect.w - scaled(8))
    local dim = label:getSize()
    label:paintTo(bb, math.floor(rect.x + (rect.w - dim.w) / 2),
        math.floor(rect.y + (rect.h - dim.h) / 2))
end

function Widget:getWordWidget(index)
    local widget = self.word_widgets[index]
    if not widget then
        widget = TextWidget:new{ text = "", face = self.anchor_face,
            bold = true, padding = 0, fgcolor = BB.COLOR_BLACK }
        self.word_widgets[index] = widget
    end
    return widget
end

function Widget:updateWord(words, index)
    self.words, self.current_index = words, index
    if not words[index] then return end
    local p, available = self.plugin, self.box_dimen.w - self.text_padding * 2
    local finish = math.max(index, math.min(#words, p.chunk_end or index))
    -- Reduce the group, never hide words behind an ellipsis or charge time for invisible words.
    local face = getFace(p.font_face, p.font_size)
    while finish > index and width(table.concat(words, " ", index, finish), face, true) > available do
        finish = finish - 1
    end
    self.display_end, p.chunk_end = finish, finish
    self.display_text = table.concat(words, " ", index, finish)
    local size = p.font_size
    while size > 16 and width(self.display_text, face, true) > available do
        size = size - 1
        face = getFace(p.font_face, size)
    end
    self.anchor_face = face
    local widget = self:getWordWidget(1)
    if widget.face ~= face then widget:free(); self.word_widgets[1] = nil end
    widget = self:getWordWidget(1)
    widget:setMaxWidth(nil)
    widget:setText(self.display_text)
    if self.wrapped then self.wrapped:free(); self.wrapped = nil end
    self.overflow = false
    if widget:getSize().w > available then
        self.wrapped = TextBoxWidget:new{ text = self.display_text, face = face,
            bold = true, alignment = "center", width = available,
            height = self.box_dimen.h - scaled(42), height_overflow_show_ellipsis = true }
        self.overflow = #self.wrapped.vertical_string_list > self.wrapped.lines_per_page
        if self.overflow then self.plugin:pauseRSVP() end
    end
end

function Widget:paintContext(bb)
    self.context_hits = {}
    local p, box = self.plugin, self.box_dimen
    local x0, y = box.x + self.text_padding, box.y + box.h + scaled(30)
    local limit = self.controls[1].y - scaled(16)
    local face, line_h = Font:getFace("cfont", 18), scaled(26)
    local first = Pacing.sentenceStart(p.tokens, self.current_index, false)
    -- Keep the cursor visible even inside an exceptionally long sentence.
    first = math.max(first, self.current_index - 8)
    local x = x0
    for i = first, #self.words do
        local label = self:label("context" .. i, self.words[i], 18,
            i >= self.current_index and i <= self.display_end, box.w - 2 * self.text_padding)
        local w = label:getSize().w
        if x + w > box.x + box.w - self.text_padding then x, y = x0, y + line_h end
        if y + line_h > limit then break end
        if i >= self.current_index and i <= self.display_end then
            bb:paintRect(x, y + line_h - scaled(3), w, scaled(2), BB.COLOR_BLACK)
        end
        label:paintTo(bb, x, y)
        self.context_hits[#self.context_hits + 1] = { x = x, y = y, w = w,
            h = line_h, index = i }
        x = x + w + width(" ", face, false)
    end
end

function Widget:paintTo(bb)
    local p, box = self.plugin, self.box_dimen
    local sw, sh = self.dimen.w, self.dimen.h
    bb:paintRect(0, 0, sw, sh, BB.COLOR_WHITE)
    local pad, available = self.text_padding, box.w - 2 * self.text_padding
    -- Render the text first; it is a single measured group, including punctuation.
    if self.words and self.words[self.current_index] then
        local word = self:getWordWidget(1)
        local w = word:getSize().w
        local xpos = box.x + math.floor((box.w - w) / 2)
        local offset, letter_start, letter_width = anchor(self.display_text, self.anchor_face)
        if p.ovp_alignment_enabled and self.display_end == self.current_index then
            xpos = math.floor(box.x + box.w * 0.46 - offset)
            xpos = math.max(box.x + pad, math.min(xpos, box.x + box.w - pad - w))
        end
        local ypos = box.y + math.floor((box.h - word:getSize().h) / 2) - scaled(6)
        self.focus_x = math.floor(xpos + offset)
        if self.wrapped then
            self.wrapped:paintTo(bb, box.x + pad, box.y + scaled(8))
        else
            word:paintTo(bb, xpos, ypos)
            if p.ovp_alignment_enabled and self.display_end == self.current_index
                and p.focus_style == "underline" then
                bb:paintRect(math.floor(xpos + letter_start), ypos + word:getSize().h + scaled(4),
                    math.max(2, letter_width), scaled(2), BB.COLOR_BLACK)
            elseif p.ovp_alignment_enabled and self.display_end == self.current_index
                and p.focus_style == "guides" then
                local cx = math.floor(xpos + offset)
                bb:paintRect(cx, box.y + scaled(8), 2, scaled(12), BB.COLOR_BLACK)
                bb:paintRect(cx, box.y + box.h - scaled(20), 2, scaled(12), BB.COLOR_BLACK)
            end
        end
    end
    if p.focus_mode and not p.paused then
        self.context_hits = {}
        return
    end
    self:centerLabel(bb, "back", _("‹ Book"), self.back_button, 16)
    self:centerLabel(bb, "settings", _("Settings"), self.settings_button, 16)
    self:centerLabel(bb, "slower", "−10", self.speed_down, 20)
    self:centerLabel(bb, "faster", "+10", self.speed_up, 20)
    self:centerLabel(bb, "speed", T(_("%1 WPM"), p.rsvp_speed), self.speed_label, 18)
    local title = p.ui.doc_props and p.ui.doc_props.title or ""
    self:centerLabel(bb, "book", title,
        { x = self.back_button.x + self.back_button.w, y = scaled(12),
            w = self.settings_button.x - self.back_button.x - self.back_button.w,
            h = self.back_button.h }, 14)
    if p.paused then
        self:centerLabel(bb, "state", self.overflow and _("Long word · tap to read in full")
            or T(_("Paused · %1 / %2 on this page"), self.current_index, #self.words),
            { x = box.x, y = box.y + box.h + scaled(4), w = box.w, h = scaled(22) }, 13)
        self:paintContext(bb)
    else
        self.context_hits = {}
        local preview = {}
        for i = self.display_end + 1, math.min(#self.words,
            self.display_end + p.words_preview_count - 1) do preview[#preview + 1] = self.words[i] end
        self:centerLabel(bb, "preview", table.concat(preview, " "),
            { x = box.x + pad, y = box.y + box.h + scaled(8),
                w = available, h = scaled(26) }, 16)
    end
    local labels = { _("Rewind"), p.paused and _("Play") or _("Pause"), _("Next") }
    for i = 1, 3 do
        local rect = self.controls[i]
        if i == 2 then bb:paintBorder(rect.x, rect.y, rect.w, rect.h, 1,
            BB.COLOR_BLACK, 0, false) end
        self:centerLabel(bb, "button" .. i, labels[i], rect, 18, i == 2)
    end
end

return Widget
