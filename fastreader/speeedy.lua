-- Timing port of sami-29/speeedy at 028caa2d41eebb8c54309e4eebfb06f253ccc9f9.
-- Copyright (c) 2026 Speeedy. MIT; see docs/licenses/Speeedy-MIT.txt.
local Unicode = require("fastreader/speeedy_unicode")
local Speeedy = {}
local common = {}
for word in ("the a an is it in on at to of and or but for nor so yet as if be do go by up my we he she they i w z na jest się nie że od o dla co jak ale za ze tego tej ten ta v je se že s ve pro k sa čo ako pre tá u kao što ali iz pa čak te će ovo он она оно и у се на је ki toda kaj kot kako tega в е да с за не от като а о това тази този което който която"):gmatch("%S+") do
    common[word] = true
end

function Speeedy.wordInfo(text)
    local clean, length = Unicode.clean(text)
    return length, common[clean] == true
end

-- Speeedy computes one ORP for the entire joined group, not one per word.
function Speeedy.computeOrp(text, position)
    local chars, indices, length = {}, {}, 0
    for char in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        chars[#chars + 1] = char
        local cp = Unicode.codepoint(char)
        if Unicode.isWord(cp) then
            indices[#indices + 1] = #chars
            length = length + (cp > 65535 and 2 or 1)
        end
    end
    if #indices == 0 then return {before = "", pivot = text, after = ""} end
    local pivot = length <= 1 and 0 or (length <= 5 and 1 or (length <= 9 and 2 or 3))
    if position == "early" and pivot > 0 then pivot = pivot - 1
    elseif position == "late" and pivot < math.min(length - 1, 4) then pivot = pivot + 1 end
    -- Upstream falls back to the first character if UTF-16 length selected an
    -- index beyond the code-point list (possible for very short astral strings).
    local first = indices[pivot + 1] or indices[1]
    local last = first
    -- Only combining marks inside the original core belong to the pivot;
    -- trailing marks remain in 'after', matching upstream's punctuation trim.
    while last < indices[#indices] and Unicode.isMark(Unicode.codepoint(chars[last + 1])) do
        last = last + 1
    end
    return {before = table.concat(chars, "", 1, first - 1),
        pivot = table.concat(chars, "", first, last),
        after = table.concat(chars, "", last + 1)}
end

function Speeedy.pauseMultiplier(word, comma_as_pause)
    local last
    for char in word:gmatch("[%z\1-\127\194-\244][\128-\191]*") do last = char end
    if last == "." or last == "!" or last == "?" or last == "„" or last == "”"
        or last == "»" or last == "›" or last == "。" or last == "！"
        or last == "？" or last == "؟" then return 2 end
    if last == "," or last == ";" or last == "，" or last == "；" then
        return comma_as_pause and 2 or 1.4
    end
    if last == ":" or last == "：" then return 1.4 end
    return 1
end

function Speeedy.closesAside(text)
    local chars = {}
    for char in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        chars[#chars + 1] = char
    end
    local i = #chars
    if chars[i] and chars[i]:match("^[,.;!?]$") then i = i - 1 end
    local last = chars[i]
    if last == ")" or last == '"' or last == "'" or last == "]" then return true end
    -- Preserve upstream's literal closing-bracket requirement in the two
    -- Slavic-quote regexes, rather than silently 'fix' its timing behavior.
    local closer = last == "”" or last == "„" or last == "»" or last == "«"
        or last == "›" or last == "‹"
    local before = chars[i - 2]
    return closer and chars[i - 1] == "]"
        and (before == ")" or before == '"' or before == "'") or false
end

function Speeedy.duration(tokens, first, last, options, index)
    local wpm = options.rsvp_speed
    if options.speed_ramp_enabled then
        local progress = math.min(1, (index or 0) / 30)
        wpm = wpm + ((options.speed_ramp_target or 500) - wpm) * progress
    end
    local head, tail = tokens[first], tokens[last]
    if options.smart_speed then
        if head.common or head.length <= 3 then wpm = math.min(wpm * 1.3, 1600)
        elseif head.length >= 8 then wpm = math.max(wpm * 0.75, 50)
        elseif head.length >= 6 then wpm = math.max(wpm * 0.9, 50) end
    end
    local duration = (last - first + 1) * 60 / wpm
    duration = duration * (1 + (Speeedy.pauseMultiplier(tail.text,
        options.comma_as_pause) - 1) * (options.sentence_pause_multiplier or 2))
    local paragraph = options.paragraph_pause_multiplier or 1.8
    if paragraph > 1 and head.paragraph_start then duration = duration * paragraph end
    if options.context_pause_on_close ~= false and tail.speeedy_aside then
        duration = duration * 1.15
    end
    return duration
end

return Speeedy
