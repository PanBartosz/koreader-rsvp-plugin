-- Reader-facing controls and settings dialogs.
local InfoMessage = require("ui/widget/infomessage")
local UIManager = require("ui/uimanager")
local Screen = require("device").screen
local _ = require("fastreader/i18n")
local T = require("ffi/util").template
local Menu = {}
local FontList = require("fontlist")
local function typefaces()
    local fonts = {
        {"cfont", _("Sans serif")}, {"FreeSerif.ttf", _("Serif")}, {"infont", _("Monospace")},
    }
    local optional = {
        {"AtkinsonHyperlegibleNext-Regular.ttf", "Atkinson Hyperlegible Next"},
        {"Literata-Regular.ttf", "Literata"}, {"Bookerly-Regular.ttf", "Bookerly"},
    }
    for _, font in ipairs(optional) do
        for _, path in ipairs(FontList:getFontList()) do
            if path:sub(-#font[1]) == font[1] then fonts[#fonts + 1] = font; break end
        end
    end
    return fonts
end

function Menu:addToMainMenu(menu_items)
    menu_items.fastreader = {
        text = _("FastReader"),
        sorting_hint = "more_tools",
        sub_item_table = {
            {
                text = _("Start/Stop RSVP"),
                callback = function()
                    self:toggleRSVP()
                end,
            },
            {
                text = _("Tap on Text to Launch RSVP"),
                checked_func = function()
                    return self.tap_to_launch_enabled
                end,
                callback = function()
                    self.tap_to_launch_enabled = not self.tap_to_launch_enabled
                    self:saveSettings()

                    if self.tap_to_launch_enabled then
                        UIManager:show(InfoMessage:new{
                            text = _("Tap-to-launch RSVP enabled. Tap on text to start RSVP reading."),
                            timeout = 3,
                        })
                    else
                        UIManager:show(InfoMessage:new{
                            text = _("Tap-to-launch RSVP disabled"),
                            timeout = 2,
                        })
                    end
                end,
                help_text = _("When enabled, tapping on text will automatically start RSVP reading without going through the menu."),
            },
            {
                text = _("Show Reading Position"),
                checked_func = function()
                    return self.show_position_indicator
                end,
                callback = function()
                    self.show_position_indicator = not self.show_position_indicator
                    self:saveSettings()

                    if self.show_position_indicator then
                        UIManager:show(InfoMessage:new{
                            text = _("Position indicator enabled. Shows reading progress when resuming."),
                            timeout = 3,
                        })
                    else
                        UIManager:show(InfoMessage:new{
                            text = _("Position indicator disabled"),
                            timeout = 2,
                        })
                    end
                end,
                help_text = _("When enabled, shows reading position indicator when resuming RSVP on the same page."),
            },
            {
                text = _("Optimal Alignment (OVP)"),
                checked_func = function()
                    return self.ovp_alignment_enabled
                end,
                callback = function()
                    self.ovp_alignment_enabled = not self.ovp_alignment_enabled
                    self:saveSettings()

                    if self.ovp_alignment_enabled then
                        UIManager:show(InfoMessage:new{
                            text = _("Optimal alignment enabled. Words align to the focus crosshair."),
                            timeout = 3,
                        })
                    else
                        UIManager:show(InfoMessage:new{
                            text = _("Optimal alignment disabled. Words center in the widget."),
                            timeout = 3,
                        })
                    end
                end,
                help_text = _("One Speeedy recognition point for the whole group, including multiple words."),
            },
            {
                text_func = function()
                    return T(_("Context words each side: %1"), self.peripheral_context_count)
                end,
                keep_menu_open = true,
                callback = function(touchmenu_instance)
                    local SpinWidget = require("ui/widget/spinwidget")
                    local spin_widget = SpinWidget:new{
                        title_text = _("Peripheral context"),
                        info_text = _("Number of context words outside each side of the group (1-3)"),
                        width = math.floor(Screen:getWidth() * 0.6),
                        value = self.peripheral_context_count,
                        value_min = 1,
                        value_max = 3,
                        value_step = 1,
                        value_hold_step = 2,
                        default_value = 1,
                        unit = _("words"),
                        callback = function(spin)
                            self.peripheral_context_count = spin.value
                            self:saveSettings()
                            touchmenu_instance:updateItems()
                            UIManager:show(InfoMessage:new{
                                text = T(_("Context words each side: %1"), self.peripheral_context_count),
                                timeout = 2,
                            })
                        end
                    }
                    UIManager:show(spin_widget)
                end,
                help_text = _("Previous and following words are context only; they are not part of the active group."),
            },
            {
                text = _("RSVP Speed"),
                sub_item_table = {
                    {
                        text_func = function()
                            return T(_("Current: %1 WPM"), self.rsvp_speed)
                        end,
                        keep_menu_open = true,
                        callback = function(touchmenu_instance)
                            local SpinWidget = require("ui/widget/spinwidget")
                            local spin_widget = SpinWidget:new{
                                title_text = _("RSVP Reading Speed"),
                                info_text = _("Words per minute (50-1000)"),
                                width = math.floor(Screen:getWidth() * 0.6),
                                value = self.rsvp_speed,
                                value_min = 50,
                                value_max = 1600,
                                value_step = 25,
                                value_hold_step = 100,
                                default_value = 300,
                                unit = "WPM",
                                callback = function(spin)
                                    self.rsvp_speed = spin.value
                                    self:saveSettings()
                                    touchmenu_instance:updateItems()
                                    UIManager:show(InfoMessage:new{
                                        text = T(_("RSVP speed set to %1 WPM"), self.rsvp_speed),
                                        timeout = 1,
                                    })
                                end
                            }
                            UIManager:show(spin_widget)
                        end,
                        separator = true,
                    },
                    {
                        text = _("100 WPM (Very slow)"),
                        callback = function()
                            self.rsvp_speed = 100
                            self:saveSettings()
                            UIManager:show(InfoMessage:new{
                                text = _("RSVP speed set to 100 WPM"),
                                timeout = 1,
                            })
                        end,
                    },
                    {
                        text = _("150 WPM (Slow)"),
                        callback = function()
                            self.rsvp_speed = 150
                            self:saveSettings()
                            UIManager:show(InfoMessage:new{
                                text = _("RSVP speed set to 150 WPM"),
                                timeout = 1,
                            })
                        end,
                    },
                    {
                        text = _("200 WPM (Normal)"),
                        callback = function()
                            self.rsvp_speed = 200
                            self:saveSettings()
                            UIManager:show(InfoMessage:new{
                                text = _("RSVP speed set to 200 WPM"),
                                timeout = 1,
                            })
                        end,
                    },
                    {
                        text = _("250 WPM (Fast)"),
                        callback = function()
                            self.rsvp_speed = 250
                            self:saveSettings()
                            UIManager:show(InfoMessage:new{
                                text = _("RSVP speed set to 250 WPM"),
                                timeout = 1,
                            })
                        end,
                    },
                    {
                        text = _("300 WPM (Very fast)"),
                        callback = function()
                            self.rsvp_speed = 300
                            self:saveSettings()
                            UIManager:show(InfoMessage:new{
                                text = _("RSVP speed set to 300 WPM"),
                                timeout = 1,
                            })
                        end,
                    },
                    {
                        text = _("400 WPM (Extreme)"),
                        callback = function()
                            self.rsvp_speed = 400
                            self:saveSettings()
                            UIManager:show(InfoMessage:new{
                                text = _("RSVP speed set to 400 WPM"),
                                timeout = 1,
                            })
                        end,
                    },
                    {
                        text = _("500 WPM (Ultra fast)"),
                        callback = function()
                            self.rsvp_speed = 500
                            self:saveSettings()
                            UIManager:show(InfoMessage:new{
                                text = _("RSVP speed set to 500 WPM"),
                                timeout = 1,
                            })
                        end,
                    },
                },
            },
        },
    }
    local items = menu_items.fastreader.sub_item_table
    for _, item in ipairs(Menu.comfortItems(self)) do items[#items + 1] = item end
end

local function update(self)
    self:saveSettings()
    if self.rsvp_widget then
        self.rsvp_widget:freeWidgets()
        self.rsvp_widget:updateDimensions()
        self:showRSVPWord(self.words[self.current_word_index])
        UIManager:setDirty(self.rsvp_widget, self.rsvp_widget.dithered and "[partial]" or "ui")
    end
end

local function number(self, label, key, min, max, step)
    return {
        text_func = function() return T(label .. ": %1", self[key]) end,
        keep_menu_open = true,
        callback = function(menu)
            UIManager:show(require("ui/widget/spinwidget"):new{
                title_text = label, value = self[key], value_min = min, value_max = max,
                value_step = step or 1, value_hold_step = step or 1,
                precision = (step or 1) < 1 and "%.2f" or "%d",
                callback = function(spin)
                    self[key] = spin.value
                    update(self)
                    if menu then menu:updateItems() end
                end,
            })
        end,
    }
end

local function choice(self, label, key, choices)
    local items = {}
    for _, option in ipairs(choices) do
        local value, title = option[1], option[2]
        items[#items + 1] = {
            text = title, checked_func = function() return self[key] == value end,
            radio = true, callback = function() self[key] = value; update(self) end,
        }
    end
    return { text = label, sub_item_table = items }
end

function Menu:comfortItems()
    local profiles = {}
    for _, profile in ipairs({ {"comfort", _("E-ink comfort · groups of two")},
        {"focus", _("Speeedy + Smart Speed")}, {"speeedy", _("Speeedy factory timing")},
        {"constant", _("Constant timing")} }) do
        local key, name = profile[1], profile[2]
        profiles[#profiles + 1] = { text = name, callback = function()
            self:applyProfile(key)
            update(self)
        end }
    end
    return {
        { text = _("Reading profiles"), sub_item_table = profiles,
            help_text = _("Speeedy factory timing resets to 300 WPM with Smart Speed off. Other profiles keep your WPM.") },
        number(self, _("Words per group"), "chunk_size", 1, 5),
        { text = _("Smart Speed"), checked_func = function() return self.smart_speed end,
            callback = function()
                self.smart_speed = not self.smart_speed
                self.adaptive_pacing = true
                update(self)
            end,
            help_text = _("Speeedy rules: short/common words at 130% speed, 6–7 characters at 90%, " ..
                "8 or more at 75%. Numbers use the same rules. Punctuation pauses are separate.") },
        { text = _("Speeedy timing"), sub_item_table = {
            number(self, _("Punctuation pause multiplier"), "sentence_pause_multiplier", 0, 5, 0.1),
            number(self, _("Paragraph multiplier"), "paragraph_pause_multiplier", 1, 5, 0.1),
            { text = _("Comma as sentence pause"),
                checked_func = function() return self.comma_as_pause end,
                callback = function() self.comma_as_pause = not self.comma_as_pause; update(self) end },
            { text = _("Pause after closing aside"),
                checked_func = function() return self.context_pause_on_close end,
                callback = function()
                    self.context_pause_on_close = not self.context_pause_on_close; update(self)
                end },
            { text = _("Speed ramp (30 words)"),
                checked_func = function() return self.speed_ramp_enabled end,
                callback = function() self.speed_ramp_enabled = not self.speed_ramp_enabled; update(self) end },
            number(self, _("Ramp target WPM"), "speed_ramp_target", 50, 1600, 10),
            { text = _("Constant timing"),
                checked_func = function() return not self.adaptive_pacing end,
                callback = function() self.adaptive_pacing = not self.adaptive_pacing; update(self) end },
            { text = _("How timing works"), callback = function()
                UIManager:show(InfoMessage:new{ text = _("Uses the Speeedy timing algorithm. " ..
                    "The punctuation multiplier scales extra time: default 2 means 3× for a period " ..
                    "and 1.8× for a comma. Paragraphs multiply the first word by 1.8; closing asides " ..
                    "multiply by 1.15. These factors stack. Smart Speed is optional. " ..
                    "No minimum exposure, numeric bonus or extra warm-up is added.") })
            end },
        } },
        { text = _("Hide controls while reading"), checked_func = function() return self.focus_mode end,
            callback = function() self.focus_mode = not self.focus_mode; update(self) end,
            help_text = _("The group, focus marker and optional peripheral context remain. Tap to pause and show controls.") },
        { text = _("Typography"), sub_item_table = {
            { text = _("Recognition point (whole group)"),
                checked_func = function() return self.ovp_alignment_enabled end,
                callback = function()
                    self.ovp_alignment_enabled = not self.ovp_alignment_enabled
                    update(self)
                end },
            choice(self, _("Pivot position"), "pivot_position", {
                {"early", _("Early")}, {"balanced", _("Balanced")}, {"late", _("Late")},
            }),
            number(self, _("Pivot offset (%)"), "pivot_offset", -30, 30),
            choice(self, _("Pivot highlight color"), "pivot_color", {
                {"#e63946", _("Speeedy red")}, {"#000000", _("Black")},
                {"#457b9d", _("Blue")},
            }),
            { text = _("Peripheral context"), checked_func = function() return self.peripheral_context end,
                callback = function() self.peripheral_context = not self.peripheral_context; update(self) end },
            number(self, _("Context words each side"), "peripheral_context_count", 1, 3),
            number(self, _("Text size"), "font_size", 20, 60),
            choice(self, _("Typeface"), "font_face", typefaces()),
            choice(self, _("Focus marker"), "focus_style", {
                {"underline", _("Underline")}, {"guides", _("Guide ticks")}, {"none", _("None")},
            }),
        } },
        { text = _("E-ink refresh"), help_text = _("DU/A2 show a bold black pivot. Color / quality uses the selected color on a color screen and may refresh more slowly."), sub_item_table = {
            choice(self, _("Refresh mode"), "refresh_mode", {
                {"fast", _("Fast DU · monochrome pivot")},
                {"a2", _("A2 · experimental, more ghosting")},
                {"partial", _("Color / quality · slower")},
            }),
            number(self, _("Clean every N groups (0 = off)"), "cleanup_every", 0, 100),
            { text = _("Clean screen now"), callback = function()
                UIManager:setDirty(nil, "full")
            end },
        } },
        { text = _("Controls and help"), callback = function()
            UIManager:show(InfoMessage:new{ text = _(
                "Tap: pause / play. While paused, tap a context word to select it.\n" ..
                "Rewind / Next: sentence navigation on this page. Book: return to normal reading.\n" ..
                "Page forward: pause / play. Page back: rewind sentence.\n" ..
                "Swipe up/down: ±10 WPM. Swipe left/right: previous/next sentence.\n" ..
                "Rotation and sleep pause playback. Settings also leave playback paused.\n" ..
                "WPM is the base rate; Speeedy word and punctuation rules determine the exposure time.") })
        end },
    }
end

function Menu:showPlayerSettings()
    self:pauseRSVP()
    local TouchMenu = require("ui/widget/touchmenu")
    local tab = { icon = "appbar.settings", text = _("FastReader") }
    tab[1] = number(self, _("Base WPM"), "rsvp_speed", 50, 1600, 10)
    for _, item in ipairs(Menu.comfortItems(self)) do tab[#tab + 1] = item end
    local menu
    menu = TouchMenu:new{
        width = Screen:getWidth(), tab_item_table = {tab}, last_index = 1,
        close_callback = function()
            UIManager:close(menu)
            self.player_menu = nil
            if self.rsvp_widget then UIManager:setDirty(self.rsvp_widget, self.rsvp_widget.dithered and "[partial]" or "ui") end
        end,
    }
    self.player_menu = menu
    UIManager:show(menu)
end

return Menu
