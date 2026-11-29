-- Preferences shared across books; reading cursors live in each book's sidecar.
local LuaSettings = require("luasettings")
local DataStorage = require("datastorage")
local Settings = {}

Settings.defaults = {
    tap_to_launch_enabled = false, rsvp_speed = 250, ovp_alignment_enabled = true,
    show_position_indicator = true, words_preview_count = 3,
    adaptive_pacing = true, chunk_size = 1, pause_strength = 1,
    warmup_words = 0, start_delay = 0, font_size = 32, font_face = "cfont",
    focus_style = "underline", refresh_mode = "fast", cleanup_every = 0,
    focus_mode = true, word_length_strength = 1, short_word_boost = 30,
    number_strength = 1, clause_pause = 0.4, sentence_pause = 1,
    paragraph_pause = 2, aside_pause = 0.15, minimum_word_ms = 120,
}
local ranges = {
    rsvp_speed = {50, 1000}, words_preview_count = {1, 10}, chunk_size = {1, 3},
    pause_strength = {0, 3}, warmup_words = {0, 30}, start_delay = {0, 3},
    font_size = {20, 60}, cleanup_every = {0, 100},
    word_length_strength = {0, 3}, short_word_boost = {0, 50}, number_strength = {0, 3},
    clause_pause = {0, 3}, sentence_pause = {0, 5}, paragraph_pause = {0, 8},
    aside_pause = {0, 2}, minimum_word_ms = {0, 500},
}
local fractions = { pause_strength = true, start_delay = true, word_length_strength = true,
    number_strength = true, clause_pause = true, sentence_pause = true,
    paragraph_pause = true, aside_pause = true }
local choices = {
    font_face = { cfont = true, infont = true, ["FreeSerif.ttf"] = true,
        ["AtkinsonHyperlegibleNext-Regular.ttf"] = true,
        ["Literata-Regular.ttf"] = true, ["Bookerly-Regular.ttf"] = true },
    focus_style = { underline = true, guides = true, none = true },
    refresh_mode = { fast = true, a2 = true, partial = true },
}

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
        elseif choices[key] and not choices[key][value] then value = default end
        self[key] = value
    end
    if self.chunk_size > 1 then self.ovp_alignment_enabled = false end
end

function Settings:saveSettings()
    if self.chunk_size > 1 then self.ovp_alignment_enabled = false end
    if not self.settings then return end
    for key in pairs(Settings.defaults) do self.settings:saveSetting(key, self[key]) end
    self.settings:flush()
end

function Settings:applyProfile(name)
    local profiles = {
        comfort = { chunk_size = 2, adaptive_pacing = true, pause_strength = 1,
            ovp_alignment_enabled = false,
            warmup_words = 8, start_delay = 0.6, words_preview_count = 1,
            refresh_mode = "fast", font_face = "cfont", focus_style = "underline" },
        focus = { chunk_size = 1, adaptive_pacing = true, pause_strength = 1,
            ovp_alignment_enabled = true,
            warmup_words = 8, start_delay = 0.6, words_preview_count = 1, focus_mode = true,
            word_length_strength = 1, short_word_boost = 30, number_strength = 1,
            clause_pause = 0.4, sentence_pause = 1, paragraph_pause = 2,
            aside_pause = 0.15, minimum_word_ms = 120,
            refresh_mode = "fast", focus_style = "guides" },
        constant = { chunk_size = 1, adaptive_pacing = false, warmup_words = 0,
            ovp_alignment_enabled = true,
            start_delay = 0, words_preview_count = 1, refresh_mode = "fast" },
    }
    for key, value in pairs(profiles[name] or {}) do self[key] = value end
    self:saveSettings()
end

return Settings
