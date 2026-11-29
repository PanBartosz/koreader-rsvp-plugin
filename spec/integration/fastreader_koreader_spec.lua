-- luacheck: globals disable_plugins load_plugin G_reader_settings
describe("FastReader KOReader integration #integration", function()
    local ReaderUI, DocumentRegistry, UIManager, Screen, DataStorage, LuaSettings
    local MockTime, Event, Key, Geom, Blitbuffer, saved_settings, ffiUtil, util
    local reader, plugin, fixture_dir

    local function has_task(callback)
        for _, task in ipairs(UIManager._task_queue) do
            if task.action == callback then return true end
        end
        return false
    end

    local function start()
        plugin:startRSVP()
        assert.is_true(plugin.rsvp_enabled)
        assert.is.truthy(plugin.rsvp_widget)
    end

    local function advance(seconds)
        MockTime:increase(seconds)
        UIManager:_checkTasks()
    end

    local function find_text_tap()
        -- Use the real provider independently of the plugin's hit detector.
        reader.view:paintTo(Screen.bb, 0, 0)
        local margin = Screen:scaleBySize(40)
        for y = margin, Screen:getHeight() - margin * 2, Screen:scaleBySize(30) do
            for x = margin, Screen:getWidth() - margin, Screen:scaleBySize(30) do
                local position = reader.view:screenToPageTransform(Geom:new{ x = x, y = y })
                local result = position
                    and reader.document:getTextFromPositions(position, position)
                if result and result.text and result.text:match("%S") then
                    return { ges = "tap", pos = Geom:new{ x = x, y = y } }
                end
            end
        end
        error("fixture must contain a visible text hit")
    end

    setup(function()
        require("commonrequire")
        disable_plugins()
        load_plugin("fastreader.koplugin")
        ReaderUI = require("apps/reader/readerui")
        DocumentRegistry = require("document/documentregistry")
        UIManager = require("ui/uimanager")
        Screen = require("device").screen
        DataStorage = require("datastorage")
        LuaSettings = require("luasettings")
        MockTime = require("mock_time")
        Event = require("ui/event")
        Key = require("device/key")
        Geom = require("ui/geometry")
        Blitbuffer = require("ffi/blitbuffer")
        util = require("util")
        ffiUtil = require("ffi/util")
        saved_settings = util.tableDeepCopy(G_reader_settings.data)
    end)

    teardown(function()
        G_reader_settings:reset(saved_settings)
        disable_plugins()
    end)

    for _, format in ipairs({ "epub", "pdf" }) do
        local kind = format
        describe(kind, function()
            before_each(function()
                UIManager:quit()
                G_reader_settings:reset{
                    document_metadata_folder = "doc",
                    end_document_action = "nothing",
                    reader_footer_mode = 0,
                }
                local settings = DataStorage:getSettingsDir() .. "/fastreader.lua"
                os.remove(settings)
                os.remove(settings .. ".old")
                MockTime:install()
                local file = kind == "epub" and "juliet.epub" or "paper.pdf"
                fixture_dir = DataStorage:getDataDir() .. "/fastreader-integration"
                assert.is_true(util.makePath(fixture_dir))
                assert.is_nil(ffiUtil.copyFile("spec/front/unit/data/" .. file,
                    fixture_dir .. "/" .. file))
                reader = ReaderUI:new{
                    dimen = Screen:getSize(),
                    document = DocumentRegistry:openDocument(fixture_dir .. "/" .. file),
                }
                if reader.rolling then reader.rolling:onGotoPage(10) end
                if reader.paging then reader.paging:onGotoPage(1) end
                plugin = reader.fastreader
                -- These legacy timer cases deliberately exercise the constant-rate profile.
                -- Adaptive/group timing has separate provider-backed cases below.
                plugin.adaptive_pacing = false
                plugin.rsvp_speed = 250
                UIManager:show(reader)
                UIManager:_checkTasks()
            end)

            after_each(function()
                if plugin then plugin:stopRSVP() end
                if reader then reader:onClose() end
                UIManager:quit()
                MockTime:uninstall()
                if fixture_dir then assert.is_true(ffiUtil.purgeDir(fixture_dir)) end
                reader, plugin = nil, nil
                fixture_dir = nil
            end)

            it("loads through PluginLoader and registers real tap zones", function()
                assert.is.table(plugin)
                assert.are.equal(reader, plugin.ui)
                assert.are.equal("readerfastreader", plugin.name)
                local meta = dofile("plugins/fastreader.koplugin/_meta.lua")
                for _, field in ipairs({ "fullname", "description", "version",
                    "author", "license", "url" }) do
                    assert.is.string(meta[field])
                    assert.are.equal(meta[field], plugin[field])
                end
                assert.is.truthy(reader._zones.fastreader_tap_to_launch)
                if kind == "epub" then assert.is.truthy(reader.rolling)
                else assert.is.truthy(reader.paging) end
            end)

            it("extracts provider text and displays it in a real TextWidget", function()
                start()
                assert.is_true(plugin.rsvp_enabled)
                assert.is_true(#plugin.words > 1)
                assert.is_true(has_task(plugin.rsvp_timer))
                assert.is_true(UIManager:isWidgetShown(plugin.rsvp_widget))
                plugin.rsvp_widget:paintTo(Screen.bb, 0, 0)
                local word = plugin.rsvp_widget.word_widgets[1]
                assert.are.equal(plugin.words[1], word.text)
                assert.is_true(word:getSize().w > 0)
            end)

            it("persists menu changes through real LuaSettings files", function()
                local items = {}
                plugin:addToMainMenu(items)
                local menu = items.fastreader.sub_item_table
                menu[2].callback() -- tap-to-launch
                menu[3].callback() -- position indicator
                menu[4].callback() -- OVP
                menu[6].sub_item_table[2].callback() -- 100 WPM
                local saved = LuaSettings:open(plugin.settings_file)
                assert.is_true(saved:readSetting("tap_to_launch_enabled"))
                assert.is_false(saved:readSetting("show_position_indicator"))
                assert.is_false(saved:readSetting("ovp_alignment_enabled"))
                assert.are.equal(100, saved:readSetting("rsvp_speed"))
                local file = reader.document.file
                reader:onClose()
                reader = ReaderUI:new{
                    dimen = Screen:getSize(),
                    document = DocumentRegistry:openDocument(file),
                }
                plugin = reader.fastreader
                -- These legacy timer cases deliberately exercise the constant-rate profile.
                -- Adaptive/group timing has separate provider-backed cases below.
                plugin.adaptive_pacing = false
                UIManager:show(reader)
                local reloaded = plugin
                assert.is_false(reloaded.show_position_indicator)
                assert.is_false(reloaded.ovp_alignment_enabled)
                assert.is_true(reloaded.tap_to_launch_enabled)
                assert.are.equal(100, reloaded.rsvp_speed)
            end)

            it("advances on the real UIManager queue using configured WPM", function()
                plugin.rsvp_speed = 120
                start()
                local timer = plugin.rsvp_timer
                advance(0.499)
                assert.are.equal(1, plugin.current_word_index)
                assert.is_true(has_task(timer))
                advance(0.001)
                assert.are.equal(2, plugin.current_word_index)
                assert.is_false(has_task(timer))
                assert.is_true(has_task(plugin.rsvp_timer))
                assert.are.equal(2, plugin.rsvp_widget.current_index)
            end)

            it("routes pause, resume and previous-word keys through the visible widget", function()
                start()
                advance(0.24)
                assert.are.equal(2, plugin.current_word_index)
                UIManager:sendEvent(Event:new("KeyPress", Key:new("Press", {})))
                assert.is_nil(plugin.rsvp_timer)
                advance(1)
                assert.are.equal(2, plugin.current_word_index)
                UIManager:sendEvent(Event:new("KeyPress", Key:new("LPgBack", {})))
                assert.are.equal(1, plugin.current_word_index)
                UIManager:sendEvent(Event:new("KeyPress", Key:new("Press", {})))
                assert.is_true(has_task(plugin.rsvp_timer))
                advance(0.24)
                assert.are.equal(2, plugin.current_word_index)
            end)

            for _, key in ipairs({ "Menu", "Back" }) do
                local button = key
                it("routes " .. button .. " through UIManager and removes RSVP", function()
                    start()
                    local widget, timer = plugin.rsvp_widget, plugin.rsvp_timer
                    UIManager:sendEvent(Event:new("KeyPress", Key:new(button, {})))
                    assert.is_false(plugin.rsvp_enabled)
                    assert.is_nil(plugin.rsvp_widget)
                    assert.is_false(UIManager:isWidgetShown(widget))
                    assert.is_false(has_task(timer))
                end)
            end

            it("leaves unrelated keys to the underlying InputContainer", function()
                start()
                local timer = plugin.rsvp_timer
                UIManager:sendEvent(Event:new("KeyPress", Key:new("UnboundKey", {})))
                assert.is_true(plugin.rsvp_enabled)
                assert.are.equal(timer, plugin.rsvp_timer)
                assert.are.equal(1, plugin.current_word_index)
            end)

            it("launches from a provider text hit and pauses on the next tap", function()
                local gesture = find_text_tap()
                plugin.tap_to_launch_enabled = true
                UIManager:sendEvent(Event:new("Gesture", gesture))
                assert.is_true(plugin.rsvp_enabled)
                local widget = plugin.rsvp_widget
                UIManager:sendEvent(Event:new("Gesture", {
                    ges = "tap", pos = Geom:new{ x = 5, y = 5 },
                }))
                assert.is_true(plugin.rsvp_enabled)
                assert.is_true(plugin.paused)
                assert.is_true(UIManager:isWidgetShown(widget))
            end)

            it("paints long Unicode words within the box using actual font metrics", function()
                start()
                local widget = plugin.rsvp_widget
                widget:updateWord({ string.rep("Привет", 40), "日本語", "café" }, 1)
                local bb = Blitbuffer.new(Screen:getWidth(), Screen:getHeight(),
                    Blitbuffer.TYPE_BB8)
                finally(function() bb:free() end)
                bb:fill(Blitbuffer.COLOR_WHITE)
                widget:paintTo(bb, 0, 0)
                local box = widget.refresh_dimen
                assert.are.equal(255, bb:getPixel(box.x, box.y).a)
                local ink = 0
                -- Exclude fixation ticks as well as the border: only text can
                -- make pixels dark in this horizontal band.
                local pad = widget.text_padding
                local guide_height = Screen:scaleBySize(12)
                for y = box.y + pad + guide_height,
                    box.y + box.h - pad - guide_height - 1 do
                    for x = box.x + pad, box.x + box.w - pad - 1 do
                        if bb:getPixel(x, y).a < 255 then ink = ink + 1 end
                    end
                end
                assert.is_true(ink > 0)
                for y = 0, bb:getHeight() - 1 do
                    assert.are.equal(255, bb:getPixel(box.x - 1, y).a)
                    assert.are.equal(255, bb:getPixel(box.x + box.w, y).a)
                end
                widget:updateWord({ "日本語", "café" }, 1)
                widget:paintTo(bb, 0, 0)
                assert.are.equal("日本語", widget.word_widgets[1].text)
            end)

            it("rebuilds real word widgets on resize and frees them on stop", function()
                start()
                local widget = plugin.rsvp_widget
                widget:paintTo(Screen.bb, 0, 0)
                local previous = widget.word_widgets[1]
                plugin:onSetDimensions(Geom:new{ w = 800, h = 600 })
                assert.are.equal(800, widget.dimen.w)
                assert.are.equal(600, widget.dimen.h)
                assert.are.equal(plugin.words[plugin.current_word_index],
                    widget.word_widgets[1].text)
                local bb = Blitbuffer.new(800, 600, Blitbuffer.TYPE_BB8)
                finally(function() bb:free() end)
                widget:paintTo(bb, 0, 0)
                assert.are_not.equal(previous, widget.word_widgets[1])
                plugin:stopRSVP()
                assert.are.same({}, widget.word_widgets)
                assert.is_false(UIManager:isWidgetShown(widget))
            end)

            it("crosses a real page boundary and resumes after rendering", function()
                start()
                local page_hash = plugin:getCurrentPageHash()
                plugin.current_word_index = #plugin.words
                advance(0.24)
                assert.are_not.equal(page_hash, plugin:getCurrentPageHash())
                assert.is_true(has_task(plugin.pending_resume_task))
                advance(0.1)
                assert.is_nil(plugin.pending_resume_task)
                assert.are.equal(1, plugin.current_word_index)
                assert.is_true(#plugin.words > 0)
                assert.is_true(has_task(plugin.rsvp_timer))
            end)

            it("cancels the real pending page continuation when stopped", function()
                start()
                plugin.current_word_index = #plugin.words
                advance(0.24)
                local pending = plugin.pending_resume_task
                assert.is_true(has_task(pending))
                plugin:stopRSVP()
                assert.is_false(has_task(pending))
                advance(1)
                assert.is_false(plugin.rsvp_enabled)
                assert.is_nil(plugin.rsvp_widget)
            end)

            it("resumes on the same page and closes its real position indicator", function()
                plugin.focus_mode = false
                start()
                advance(0.24)
                plugin:stopRSVP()
                start()
                assert.are.equal(2, plugin.current_word_index)
                local indicator = plugin.position_indicator_widget
                local timer = plugin.indicator_timer
                assert.is_true(UIManager:isWidgetShown(indicator))
                plugin:stopRSVP()
                assert.is_false(UIManager:isWidgetShown(indicator))
                assert.is_nil(plugin.indicator_timer)
                assert.is_false(has_task(timer))
            end)

            it("expires the real position indicator on the UIManager timer", function()
                plugin.focus_mode = false
                start()
                advance(0.24)
                plugin:stopRSVP()
                start()
                local indicator = plugin.position_indicator_widget
                local timer = plugin.indicator_timer
                assert.is_truthy(indicator)
                assert.is_truthy(timer)
                assert.is_true(UIManager:isWidgetShown(indicator))
                assert.is_true(has_task(timer))
                advance(2.999)
                assert.is_true(plugin.rsvp_enabled)
                assert.are.equal(indicator, plugin.position_indicator_widget)
                assert.is_true(UIManager:isWidgetShown(indicator))
                assert.is_true(has_task(timer))
                advance(0.001)
                assert.is_true(plugin.rsvp_enabled)
                assert.is_false(UIManager:isWidgetShown(indicator))
                assert.is_nil(plugin.position_indicator_widget)
                assert.is_nil(plugin.indicator_timer)
                assert.is_false(has_task(timer))
            end)

            it("starts at the first word after navigating to a different page", function()
                start()
                advance(0.24)
                plugin:stopRSVP()
                if reader.rolling then reader.rolling:onGotoPage(11)
                else reader.paging:onGotoPage(2) end
                start()
                assert.are.equal(1, plugin.current_word_index)
                assert.is_nil(plugin.position_indicator_widget)
            end)

            if kind == "epub" then
                it("continues across actual scroll-view screens", function()
                    reader:handleEvent(Event:new("SetViewMode", "scroll"))
                    start()
                    local position = reader.rolling.current_pos
                    plugin.current_word_index = #plugin.words
                    advance(0.24)
                    assert.is_true(reader.rolling.current_pos > position)
                    assert.is_true(has_task(plugin.pending_resume_task))
                    advance(0.1)
                    assert.is_true(plugin.rsvp_enabled)
                    assert.are.equal(plugin.page_start_index, plugin.current_word_index)
                    assert.is_true(has_task(plugin.rsvp_timer))
                end)

                it("stops at end of book in actual scroll view", function()
                    reader:handleEvent(Event:new("SetViewMode", "scroll"))
                    reader.rolling:onGotoPercent(100)
                    start()
                    plugin.current_word_index = #plugin.words
                    advance(0.24)
                    assert.is_false(plugin.rsvp_enabled)
                    assert.is_nil(plugin.pending_resume_task)
                end)

                it("uses the real XPointer API with two valid selection endpoints", function()
                    local selected = reader.document:getTextFromPositions(
                        {x = 0, y = 0}, {x = Screen:getWidth(), y = Screen:getHeight()}, true)
                    local raw = reader.document:getTextFromXPointers(
                        selected.pos0, selected.pos1, false)
                    local selection = stub(reader.document, "getTextFromPositions")
                    selection.returns({pos0 = selected.pos0, pos1 = selected.pos1})
                    finally(function() selection:revert() end)
                    local pacing = dofile("plugins/fastreader.koplugin/fastreader/pacing.lua")
                    local expected = pacing.tokenize(raw, true)
                    assert.is_true(#expected > 1)
                    assert.are.same(expected, plugin:extractWordsFromCurrentPage())
                end)

                it("avoids repeating the native scroll overlap", function()
                    reader:handleEvent(Event:new("SetViewMode", "scroll"))
                    reader.view.page_overlap_enable = true
                    start()
                    plugin.current_word_index = #plugin.words
                    advance(0.24)
                    advance(0.1)
                    assert.is_true(plugin.rsvp_enabled)
                    assert.is_true(plugin.current_word_index > 1)
                    assert.are.equal(plugin.page_start_index, plugin.current_word_index)
                    local index = plugin.current_word_index
                    plugin:stopRSVP()
                    start()
                    assert.are.equal(index, plugin.current_word_index)
                end)
            end

            it("stops at the actual end of book instead of repeating its last page", function()
                local last_page = reader.document:getPageCount()
                if reader.rolling then reader.rolling:onGotoPage(last_page)
                else reader.paging:onGotoPage(last_page) end
                start()
                assert.is_true(plugin.rsvp_enabled)
                plugin.current_word_index = #plugin.words
                advance(0.24)
                assert.is_false(plugin.rsvp_enabled)
                assert.is_nil(plugin.pending_resume_task)
                assert.is_nil(plugin.rsvp_widget)
            end)

            it("advances by a whole visible group and preserves punctuation", function()
                plugin.chunk_size = 2
                start()
                local finish = plugin.chunk_end
                local text = table.concat(plugin.words, " ", 1, finish)
                plugin.rsvp_widget:paintTo(Screen.bb, 0, 0)
                assert.are.equal(text, plugin.rsvp_widget.word_widgets[1].text)
                advance(0.24 * finish - 0.001)
                assert.are.equal(1, plugin.current_word_index)
                advance(0.001)
                assert.are.equal(finish + 1, plugin.current_word_index)
            end)

            it("uses adaptive dwell time on punctuation with the real scheduler", function()
                plugin.adaptive_pacing = true
                start()
                local target
                for i, token in ipairs(plugin.tokens) do
                    if token.sentence_end and i < #plugin.words then target = i; break end
                end
                assert.is_number(target)
                plugin:seekWord(target)
                plugin:resumeRSVP()
                advance(0.24)
                assert.are.equal(target, plugin.current_word_index)
                advance(1)
                assert.is_true(plugin.current_word_index > target)
            end)

            it("persists its cursor across actual ReaderUI close and reopen", function()
                start()
                advance(0.24)
                local file, index = reader.document.file, plugin.current_word_index
                reader:onClose()
                reader = ReaderUI:new{
                    dimen = Screen:getSize(), document = DocumentRegistry:openDocument(file),
                }
                plugin = reader.fastreader
                UIManager:show(reader)
                UIManager:_checkTasks()
                start()
                assert.are.equal(index, plugin.current_word_index)
                assert.is_true(index > 1)
            end)

            it("routes suspend to pause and ignores a stale session callback", function()
                start()
                local stale = plugin.rsvp_timer
                UIManager:broadcastEvent(Event:new("Suspend"))
                assert.is_true(plugin.paused)
                assert.is_nil(plugin.rsvp_timer)
                advance(30)
                assert.are.equal(1, plugin.current_word_index)
                plugin:stopRSVP()
                start()
                local timer = plugin.rsvp_timer
                stale()
                assert.are.equal(timer, plugin.rsvp_timer)
                assert.are.equal(1, plugin.current_word_index)
            end)

            it("selects a context word through real gesture dispatch", function()
                start()
                plugin:pauseRSVP()
                local widget = plugin.rsvp_widget
                widget:paintTo(Screen.bb, 0, 0)
                local hit = widget.context_hits[2]
                assert.is_table(hit)
                UIManager:sendEvent(Event:new("Gesture", {
                    ges = "tap", pos = Geom:new{x = hit.x + 1, y = hit.y + 1},
                }))
                assert.are.equal(hit.index, plugin.current_word_index)
                assert.is_true(plugin.paused)
                assert.is_nil(plugin.rsvp_timer)
            end)

            it("hides chrome and gates hidden controls through native gesture dispatch", function()
                start()
                local widget = plugin.rsvp_widget
                local bb = Blitbuffer.new(Screen:getWidth(), Screen:getHeight(),
                    Blitbuffer.TYPE_BB8)
                finally(function() bb:free() end)
                widget:paintTo(bb, 0, 0)
                local box = widget.refresh_dimen
                local outside_ink = 0
                for y = 0, bb:getHeight() - 1 do
                    if y < box.y or y >= box.y + box.h then
                        for x = 0, bb:getWidth() - 1 do
                            if bb:getPixel(x, y).a ~= 255 then outside_ink = outside_ink + 1 end
                        end
                    end
                end
                assert.are.equal(0, outside_ink)
                local focus_x = widget.focus_x
                local rect = widget.settings_button
                local function tap()
                    UIManager:sendEvent(Event:new("Gesture", {
                        ges = "tap", pos = Geom:new{x = rect.x + 2, y = rect.y + 2},
                    }))
                end
                tap()
                assert.is_true(plugin.paused)
                assert.is_nil(plugin.player_menu)
                assert.is_nil(plugin.rsvp_timer)
                widget:paintTo(bb, 0, 0)
                assert.are.equal(focus_x, widget.focus_x)
                tap()
                assert.is_true(UIManager:isWidgetShown(plugin.player_menu))
                plugin.player_menu.close_callback()
                plugin:resumeRSVP()
                widget:paintTo(bb, 0, 0)
                assert.are.equal(focus_x, widget.focus_x)
                assert.are.equal(0, #widget.context_hits)
            end)

            it("uses short and long word dwell with the real scheduler", function()
                plugin.adaptive_pacing = true
                plugin.smart_speed = true
                plugin.rsvp_speed = 300
                start()
                local short, long
                for i, token in ipairs(plugin.tokens) do
                    if not token.sentence_end and not token.paragraph_end
                        and not token.clause_end and not token.aside_end and not token.number
                        and i < #plugin.tokens then
                        if token.length <= 3 and token.length > 0 then short = i end
                        if token.length >= 8 then long = i end
                    end
                end
                assert.is_number(short)
                assert.is_number(long)
                plugin:seekWord(short)
                plugin:resumeRSVP()
                advance(0.14)
                assert.are.equal(short, plugin.current_word_index)
                advance(0.02)
                assert.are.equal(short + 1, plugin.current_word_index)
                plugin:seekWord(long)
                plugin:resumeRSVP()
                advance(0.25)
                assert.are.equal(long, plugin.current_word_index)
                advance(0.16)
                assert.are.equal(long + 1, plugin.current_word_index)
            end)

            it("opens real player settings, applies a profile and closes cleanly", function()
                start()
                plugin:showPlayerSettings()
                local menu = plugin.player_menu
                assert.is_true(UIManager:isWidgetShown(menu))
                assert.is_true(plugin.paused)
                menu.tab_item_table[1][2].sub_item_table[1].callback()
                assert.are.equal(2, plugin.chunk_size)
                assert.is_true(plugin.adaptive_pacing)
                menu.close_callback()
                assert.is_nil(plugin.player_menu)
                assert.is_false(UIManager:isWidgetShown(menu))
                assert.is_true(plugin.paused)
            end)

            it("renders the player and pause context at portrait and landscape sizes", function()
                plugin:applyProfile("focus")
                start()
                plugin:pauseRSVP()
                local widget = plugin.rsvp_widget
                local GetText = require("gettext")
                local saved_lang = GetText.current_lang
                finally(function() GetText.current_lang = saved_lang end)
                GetText.current_lang = os.getenv("FASTREADER_QA_LANG") or "pl"
                for i, word in ipairs(plugin.words) do
                    if word == "your" and plugin.words[i + 1] == "swords;" then
                        plugin:seekWord(i)
                        break
                    end
                end
                local saved_screen = {w = Screen:getWidth(), h = Screen:getHeight()}
                for _, size in ipairs({{600, 800}, {800, 600}}) do
                    local w, h = size[1], size[2]
                    widget:handleResize({w = w, h = h})
                    widget:updateWord(plugin.words, plugin.current_word_index)
                    local bb = Blitbuffer.new(w, h, Blitbuffer.TYPE_BB8)
                    finally(function() bb:free() end)
                    widget:paintTo(bb, 0, 0)
                    assert.is_true(#widget.context_hits > 0)
                    for _, hit in ipairs(widget.context_hits) do
                        assert.is_true(hit.y + hit.h <= widget.controls[1].y)
                        assert.is_true(hit.x + hit.w <= w)
                    end
                    local qa = os.getenv("FASTREADER_QA_DIR")
                    if qa then bb:writePNG(qa .. "/" .. kind .. "-pause-" .. w .. ".png") end
                    plugin.paused = false
                    widget:paintTo(bb, 0, 0)
                    if qa then bb:writePNG(qa .. "/" .. kind .. "-play-" .. w .. ".png") end
                    plugin.paused = true
                end
                if os.getenv("FASTREADER_QA_DIR") then
                    widget:handleResize(saved_screen)
                    widget:updateWord(plugin.words, plugin.current_word_index)
                    plugin:showPlayerSettings()
                    UIManager:forceRePaint()
                    local image_path = os.getenv("FASTREADER_QA_DIR")
                        .. "/" .. kind .. "-settings.png"
                    Screen.bb:writePNG(image_path)
                    plugin.player_menu.close_callback()
                end
            end)

            it("renders grouped ORP with real color pixels and a fixed pivot on pause", function()
                local old_color = Screen.isColorEnabled
                Screen.isColorEnabled = function() return true end
                finally(function() Screen.isColorEnabled = old_color end)
                plugin.chunk_size = 2
                plugin.refresh_mode = "partial"
                start()
                local widget = plugin.rsvp_widget
                assert.is_true(widget.dithered)
                assert.are.equal(2, plugin.chunk_end)
                assert.are.equal(table.concat(plugin.words, " ", 1, 2), widget.display_text)
                for _, size in ipairs({{600, 800}, {800, 600}}) do
                    widget:handleResize({w = size[1], h = size[2]})
                    widget:updateWord(plugin.words, plugin.current_word_index)
                    plugin.paused = false
                    local bb = Blitbuffer.new(size[1], size[2], Blitbuffer.TYPE_BBRGB32)
                    finally(function() bb:free() end)
                    widget:paintTo(bb, 0, 0)
                    assert.is_nil(widget.wrapped)
                    local red, black = 0, 0
                    for y = widget.box_dimen.y, widget.box_dimen.y + widget.box_dimen.h - 1 do
                        for x = widget.box_dimen.x, widget.box_dimen.x + widget.box_dimen.w - 1 do
                            local pixel = bb:getPixel(x, y)
                            if pixel:getR() > pixel:getG() + 50
                                and y >= widget.box_dimen.y + Screen:scaleBySize(25)
                                and y < widget.box_dimen.y + widget.box_dimen.h
                                    - Screen:scaleBySize(25) then red = red + 1 end
                            if pixel:getR() < 80 and pixel:getG() < 80 then black = black + 1 end
                        end
                    end
                    assert.is_true(widget:usesColor())
                    assert.is_true(red > 20, "red=" .. red .. " pivot=" .. plugin.pivot_color)
                    assert.is_true(black > 20)
                    local x = widget.focus_x
                    local qa = os.getenv("FASTREADER_QA_DIR")
                    if qa then
                        bb:writePNG(qa .. "/" .. kind .. "-group-color-" .. size[1] .. ".png")
                    end
                    plugin:pauseRSVP()
                    widget:paintTo(bb, 0, 0)
                    assert.are.equal(x, widget.focus_x)
                    assert.are.equal(2, widget.display_end)
                end
            end)

            it("quality groups do not advance the global page-flash counter", function()
                local count, rate = UIManager.refresh_count, UIManager.FULL_REFRESH_COUNT
                finally(function()
                    UIManager.refresh_count, UIManager.FULL_REFRESH_COUNT = count, rate
                end)
                UIManager.refresh_count, UIManager.FULL_REFRESH_COUNT = 0, 2
                plugin.refresh_mode = "partial"
                plugin.chunk_size = 2
                start()
                UIManager:forceRePaint()
                local baseline = UIManager.refresh_count
                for _ = 1, 6 do
                    plugin:rsvpTick()
                    assert.are.equal("[partial]", UIManager._refresh_stack[1].mode)
                    UIManager:forceRePaint()
                    assert.are.equal(baseline, UIManager.refresh_count)
                end
            end)

            it("keeps five words and their complete dwell when fitting fonts", function()
                plugin.chunk_size = 5
                plugin.font_size = 60
                plugin.rsvp_speed = 300
                start()
                assert.are.equal(5, plugin.chunk_end)
                assert.are.equal(table.concat(plugin.words, " ", 1, 5),
                    plugin.rsvp_widget.display_text)
                if not plugin.paused then
                    advance(0.99)
                    assert.are.equal(1, plugin.current_word_index)
                    advance(0.01)
                    assert.are.equal(6, plugin.current_word_index)
                else
                    assert.is_true(plugin.rsvp_widget.overflow)
                    assert.is_nil(plugin.rsvp_timer)
                end
            end)

            it("closes the document without a scheduled reading callback", function()
                start()
                local active, timer = plugin, plugin.rsvp_timer
                reader:onClose()
                reader = nil
                assert.is_false(active.rsvp_enabled)
                assert.is_false(has_task(timer))
                assert.is_nil(active.rsvp_widget)
                advance(1)
                assert.is_false(active.rsvp_enabled)
            end)
        end)
    end
end)
