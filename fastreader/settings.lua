-- Preferences shared across books; reading cursors live in each book's sidecar.
local LuaSettings = require("luasettings")
local DataStorage = require("datastorage")
local Settings = {}

Settings.defaults = {
    tap_to_launch_enabled = false, rsvp_speed = 300, ovp_alignment_enabled = true,
    show_position_indicator = true, words_preview_count = 3,
    adaptive_pacing = true, chunk_size = 1, pause_strength = 1,
    warmup_words = 0, start_delay = 0, font_size = 32, font_face = "cfont",
    focus_style = "guides", refresh_mode = "fast", cleanup_every = 0,
    focus_mode = true,
    smart_speed = false, sentence_pause_multiplier = 2, paragraph_pause_multiplier = 1.8,
    context_pause_on_close = true, comma_as_pause = false,
    speed_ramp_enabled = false, speed_ramp_target = 500,
    pivot_color = "#e63946", pivot_position = "balanced", pivot_offset = -10,
    peripheral_context = true, peripheral_context_count = 1,
    -- Inactive RC1/RC2 keys retained for compatibility, cleared on load/save.
    word_length_strength = 0, short_word_boost = 0, number_strength = 0,
    clause_pause = 0, sentence_pause = 0, paragraph_pause = 0, aside_pause = 0,
    minimum_word_ms = 0,
}
local ranges = {
    rsvp_speed = {50, 1600}, words_preview_count = {1, 10}, chunk_size = {1, 5},
    pivot_offset = {-30, 30}, peripheral_context_count = {1, 3},
    pause_strength = {0, 3}, warmup_words = {0, 30}, start_delay = {0, 3},
    font_size = {20, 60}, cleanup_every = {0, 100},
    sentence_pause_multiplier = {0, 5}, paragraph_pause_multiplier = {1, 5},
    speed_ramp_target = {50, 1600},
    word_length_strength = {0, 3}, short_word_boost = {0, 50}, number_strength = {0, 3},
    clause_pause = {0, 3}, sentence_pause = {0, 5}, paragraph_pause = {0, 8},
    aside_pause = {0, 2}, minimum_word_ms = {0, 500},
}
local fractions = { sentence_pause_multiplier = true, paragraph_pause_multiplier = true,
    pause_strength = true, start_delay = true, word_length_strength = true,
    number_strength = true, clause_pause = true, sentence_pause = true,
    paragraph_pause = true, aside_pause = true }
local choices = {
    font_face = { cfont = true, infont = true, ["FreeSerif.ttf"] = true,
        ["AtkinsonHyperlegibleNext-Regular.ttf"] = true,
        ["Literata-Regular.ttf"] = true, ["Bookerly-Regular.ttf"] = true },
    focus_style = { underline = true, guides = true, none = true },
    refresh_mode = { fast = true, a2 = true, partial = true },
    pivot_position = { early = true, balanced = true, late = true },
}

local legacy_timing = {"pause_strength", "warmup_words", "start_delay", "word_length_strength",
    "short_word_boost", "number_strength", "clause_pause", "sentence_pause", "paragraph_pause",
    "aside_pause", "minimum_word_ms"}
local function clearLegacy(self)
    for _, key in ipairs(legacy_timing) do self[key] = 0 end
end

function Settings:load()
    self.settings_file = DataStorage:getSettingsDir() .. "/fastreader.lua"
    self.settings = LuaSettings:open(self.settings_file)
    for key, default in pairs(Settings.defaults) do
        local value = self.settings:readSetting(key)
        if type(value) ~= type(default) then value = default end
        local range = ranges[key]
        if range then
            if value ~= value then value = default end
            value = math.max(range[1], math.min(range[2], value))
            if not fractions[key] then value = math.floor(value) end
        elseif key == "pivot_color" and not value:match("^#%x%x%x%x%x%x$") then value = default
        elseif choices[key] and not choices[key][value] then value = default end
        self[key] = value
    end
    clearLegacy(self)
end

function Settings:saveSettings()
    clearLegacy(self)
    if not self.settings then return end
    for key in pairs(Settings.defaults) do self.settings:saveSetting(key, self[key]) end
    self.settings:flush()
end

function Settings:applyProfile(name)
    if name ~= "focus" and name ~= "comfort" and name ~= "speeedy"
        and name ~= "constant" then return end
    -- Reset every active timing control together; no hidden carry-over from RC2.
    self.smart_speed = name == "focus" or name == "comfort"
    self.adaptive_pacing = name ~= "constant"
    self.sentence_pause_multiplier, self.paragraph_pause_multiplier = 2, 1.8
    self.context_pause_on_close, self.comma_as_pause = true, false
    self.speed_ramp_enabled, self.speed_ramp_target = false, 500
    self.chunk_size = name == "comfort" and 2 or 1
    self.ovp_alignment_enabled = true
    self.focus_mode, self.focus_style = true, "guides"
    self.pivot_color, self.pivot_position, self.pivot_offset = "#e63946", "balanced", -10
    self.peripheral_context, self.peripheral_context_count = true, 1
    self.words_preview_count, self.refresh_mode = 1, "fast"
    if name == "speeedy" then self.rsvp_speed = 300 end
    self:saveSettings()
end

return Settings
