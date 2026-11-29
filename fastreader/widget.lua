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
local Speeedy = require("fastreader/speeedy")
local _ = require("fastreader/i18n")
local T = require("ffi/util").template
local ok, InputContainer = pcall(require, "ui/widget/container/inputcontainer")
if not ok then InputContainer = require("ui/widget/inputcontainer") end

local Widget = InputContainer:extend{ name = "fastreader_rsvp_widget", covers_fullscreen = true }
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

function Widget:init()
    self.word_widgets, self.orp_widgets, self.labels, self.context_hits = {}, {}, {}, {}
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
    local extra = self.plugin.peripheral_context and scaled(30) or 0
    self.refresh_dimen = Geom:new{ x = margin, y = self.box_dimen.y - extra,
        w = self.box_dimen.w, h = self.box_dimen.h + extra * 2 }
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
    if self.pivot_mask then self.pivot_mask:free(); self.pivot_mask = nil end
    for _, group in ipairs({ self.word_widgets, self.orp_widgets, self.labels }) do
        for _, widget in pairs(group or {}) do widget:free() end
    end
    if self.wrapped then self.wrapped:free(); self.wrapped = nil end
    self.word_widgets, self.orp_widgets, self.labels, self.context_hits = {}, {}, {}, {}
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
            bold = false, padding = 0, fgcolor = BB.COLOR_BLACK }
        self.word_widgets[index] = widget
    end
    return widget
end

-- Fast DU/A2 are monochrome waveforms. Never claim they can display a red pivot.
function Widget:usesColor()
    return Screen:isColorEnabled() and
        (not Device:hasEinkScreen() or self.plugin.refresh_mode == "partial")
end

function Widget:layoutOrp(face)
    local parts = {self.orp.before, self.orp.pivot, self.orp.after}
    local total, baseline, height = 0, 0, 0
    for i, text in ipairs(parts) do
        local widget = self.orp_widgets[i]
        if widget and widget.source_face ~= face then widget:free(); widget = nil end
        if not widget then
            widget = TextWidget:new{face = face, source_face = face, text = text,
                padding = 0, bold = i == 2, fgcolor = BB.COLOR_BLACK}
            self.orp_widgets[i] = widget
        else widget:setText(text) end
        local size = widget:getSize()
        total = total + size.w
        baseline = math.max(baseline, widget:getBaseline())
        height = math.max(height, size.h)
    end
    self.orp_width, self.orp_baseline, self.orp_height = total, baseline, height
    self.anchor_offset = self.orp_widgets[1]:getSize().w + self.orp_widgets[2]:getSize().w / 2
end

function Widget:updateWord(words, index)
    self.words, self.current_index = words, index
    if not words[index] then return end
    if self.pivot_mask then self.pivot_mask:free(); self.pivot_mask = nil end
    local p, box = self.plugin, self.box_dimen
    local available = box.w - self.text_padding * 2
    self.display_end = math.max(index, math.min(#words, p.chunk_end or index))
    p.chunk_end = self.display_end
    self.display_text = table.concat(words, " ", index, self.display_end)
    self.orp = Speeedy.computeOrp(self.display_text, p.pivot_position)
    local size = p.font_size
    local target = math.floor(self.dimen.w * (0.5 + p.pivot_offset / 100))
    local face
    repeat
        face = getFace(p.font_face, size)
        self:layoutOrp(face)
        local left, right = self.anchor_offset, self.orp_width - self.anchor_offset
        local fits = p.ovp_alignment_enabled
            and left <= target - box.x - self.text_padding
            and right <= box.x + box.w - self.text_padding - target
            or not p.ovp_alignment_enabled and width(self.display_text, face, false) <= available
        if fits or size <= 16 then break end
        size = size - 1
    until false
    self.anchor_face, self.anchor_target = face, target
    local widget = self:getWordWidget(1)
    if widget.source_face ~= face then
        widget:free(); self.word_widgets[1] = nil
        widget = self:getWordWidget(1); widget.source_face = face
    end
    widget:setMaxWidth(nil)
    widget:setText(self.display_text)
    if self.wrapped then self.wrapped:free(); self.wrapped = nil end
    self.overflow = false
    local fits = p.ovp_alignment_enabled
        and self.anchor_offset <= target - box.x - self.text_padding
        and self.orp_width - self.anchor_offset <= box.x + box.w - self.text_padding - target
        or not p.ovp_alignment_enabled and widget:getSize().w <= available
    if not fits then
        self.wrapped = TextBoxWidget:new{ text = self.display_text, face = face,
            bold = false, alignment = "center", width = available,
            height = box.h - scaled(42), height_overflow_show_ellipsis = true }
        self.overflow = #self.wrapped.vertical_string_list > self.wrapped.lines_per_page
        if self.overflow then self.plugin:pauseRSVP() end
    end
    self.dithered = self:usesColor() and p.ovp_alignment_enabled and not self.wrapped or false
end

function Widget:paintPivot(bb, part, x, y, color)
    if not self:usesColor() then part:paintTo(bb, x, y); return end
    -- TextWidget's fgcolor path converts RGB to luminance. Reuse its native
    -- glyph shaping as a coverage mask, then use KOReader's actual RGB blitter.
    local size = part:getSize()
    if size.w == 0 or size.h == 0 then return end
    if not self.pivot_mask then
        self.pivot_mask = BB.new(size.w, size.h, BB.TYPE_BB8)
        self.pivot_mask:fill(BB.COLOR_WHITE)
        part:paintTo(self.pivot_mask, 0, 0)
        self.pivot_mask:invert()
    end
    bb:colorblitFromRGB32(self.pivot_mask, x, y, 0, 0, size.w, size.h, color)
end

function Widget:paintPeripheral(bb)
    if not self.plugin.peripheral_context then return end
    local box, count = self.box_dimen, self.plugin.peripheral_context_count
    local previous = table.concat(self.words, " ", math.max(1, self.current_index - count),
        self.current_index - 1)
    local following = table.concat(self.words, " ", self.display_end + 1,
        math.min(#self.words, self.display_end + count))
    for i, text in ipairs({previous, following}) do
        if text ~= "" then
            local label = self:label("peripheral" .. i, text,
                math.max(10, math.floor(self.plugin.font_size * 0.38)), false,
                box.w - self.text_padding * 2)
            -- Pale context is useful on LCD/color; keep adequate contrast in DU.
            label.fgcolor = self:usesColor() and BB.COLOR_LIGHT_GRAY or BB.COLOR_BLACK
            local size = label:getSize()
            local y = i == 1 and box.y - scaled(26) or box.y + box.h + scaled(3)
            local x = math.max(box.x + self.text_padding, math.min(self.anchor_target - size.w / 2,
                box.x + box.w - self.text_padding - size.w))
            label:paintTo(bb, math.floor(x), y)
        end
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
    local pad = self.text_padding
    -- Render the text first; it is a single measured group, including punctuation.
    if self.words and self.words[self.current_index] then
        local word = self:getWordWidget(1)
        local color = self:usesColor() and BB.colorFromString(p.pivot_color) or BB.COLOR_BLACK
        if self.wrapped then
            self.focus_x = nil
            self.wrapped:paintTo(bb, box.x + pad, box.y + scaled(8))
        elseif p.ovp_alignment_enabled then
            local x = math.floor(self.anchor_target - self.anchor_offset)
            local y = box.y + math.floor((box.h - self.orp_height) / 2) - scaled(6)
            self.focus_x = x + self.anchor_offset
            for i, part in ipairs(self.orp_widgets) do
                local py = y + self.orp_baseline - part:getBaseline()
                if i == 2 then self:paintPivot(bb, part, x, py, color)
                else part:paintTo(bb, x, py) end
                x = x + part:getSize().w
            end
            local cx = math.floor(self.focus_x)
            local paint = self:usesColor() and bb.paintRectRGB32 or bb.paintRect
            if p.focus_style == "guides" then
                paint(bb, cx, box.y + scaled(8), 2, scaled(12), color)
                paint(bb, cx, box.y + box.h - scaled(20), 2, scaled(12), color)
            elseif p.focus_style == "underline" then
                local pivot_w = self.orp_widgets[2]:getSize().w
                paint(bb, math.floor(cx - pivot_w / 2), y + self.orp_height + scaled(4),
                    math.max(2, pivot_w), scaled(2), color)
            end
        else
            self.focus_x = nil
            word:paintTo(bb, box.x + math.floor((box.w - word:getSize().w) / 2),
                box.y + math.floor((box.h - word:getSize().h) / 2) - scaled(6))
        end
    end
    if not p.paused then self:paintPeripheral(bb) end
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
