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
}
local ranges = {
    rsvp_speed = {50, 1000}, words_preview_count = {1, 10}, chunk_size = {1, 3},
    pause_strength = {0, 3}, warmup_words = {0, 30}, start_delay = {0, 3},
    font_size = {20, 60}, cleanup_every = {0, 100},
}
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
            if key ~= "pause_strength" and key ~= "start_delay" then value = math.floor(value) end
        elseif choices[key] and not choices[key][value] then value = default end
        self[key] = value
    end
end

function Settings:saveSettings()
    if not self.settings then return end
    for key in pairs(Settings.defaults) do self.settings:saveSetting(key, self[key]) end
    self.settings:flush()
end

function Settings:applyProfile(name)
    local profiles = {
        comfort = { chunk_size = 2, adaptive_pacing = true, pause_strength = 1,
            warmup_words = 8, start_delay = 0.6, words_preview_count = 1,
            refresh_mode = "fast", font_face = "cfont", focus_style = "underline" },
        focus = { chunk_size = 1, adaptive_pacing = true, pause_strength = 1,
            warmup_words = 6, start_delay = 0.6, words_preview_count = 1,
            refresh_mode = "fast", font_face = "cfont", focus_style = "underline" },
        constant = { chunk_size = 1, adaptive_pacing = false, warmup_words = 0,
            start_delay = 0, words_preview_count = 1, refresh_mode = "fast" },
    }
    for key, value in pairs(profiles[name] or {}) do self[key] = value end
    self:saveSettings()
end

return Settings
