-- Pure text/pacing policy. Durations are dwell times, never catch-up deadlines.
local Pacing = {}
local Speeedy = require("fastreader/speeedy")
local nonword = {}
for char in ("„“”‘’‚«»‹›…–—‑−·•。！？、，；：（）［］"):gmatch("[%z\1-\127\194-\244][\128-\191]*") do
    nonword[char] = true
end
local lowercase = { ["Ą"] = "ą", ["Ć"] = "ć", ["Ę"] = "ę", ["Ł"] = "ł",
    ["Ń"] = "ń", ["Ó"] = "ó", ["Ś"] = "ś", ["Ź"] = "ź", ["Ż"] = "ż" }

-- Return base-character indices for timing and fixation. Preserve the original token
-- for display. Combining diacritics do not count twice; punctuation is not a letter.
function Pacing.coreChars(text)
    local chars, indices, clean = {}, {}, {}
    for char in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        chars[#chars + 1] = char
        local byte = char:byte()
        local combining = (byte == 204 or byte == 205) -- U+0300..U+036F
            and (byte == 204 or (char:byte(2) or 0) <= 175)
        if not combining and not nonword[char]
            and not (byte < 128 and not char:match("%w")) then
            indices[#indices + 1] = #chars
            clean[#clean + 1] = lowercase[char] or char:lower()
        end
    end
    return chars, indices, table.concat(clean)
end
local abbreviations = {}
for word in ("dr prof mgr inż hab np tj tzn itd itp m.in r nr str godz ul im św " ..
    "mr mrs ms drs st sr jr vs etc e.g i.e fig vol pp no"):gmatch("%S+") do
    abbreviations[word] = true
end

function Pacing.length(text)
    local _, count = text:gsub("[^\128-\191]", "")
    return count
end

local function trim_quotes(text)
    -- Lua patterns are byte-based: do not put UTF-8 punctuation in character classes.
    local previous
    repeat
        previous = text
        text = text:gsub('["%)%]%}]+$', ''):gsub("”$", ""):gsub("’$", "")
            :gsub("»$", ""):gsub("“$", "")
    until text == previous
    return text
end

function Pacing.tokenize(text, paragraph_newline)
    text = text:gsub("\194\160", " "):gsub("\226\128\175", " ")
        :gsub("\194\173", "")
    local words, tokens = {}, {}
    for start, word, finish in text:gmatch("()(%S+)()") do
        local previous = tokens[#tokens]
        local paragraph_start = false
        if previous and text:sub(previous.finish, start - 1):match(paragraph_newline and "\n" or "\n%s*\n") then
            paragraph_start = true
            previous.paragraph_end = true
            previous.sentence_end = true
        end
        local tail = trim_quotes(word)
        local stem = tail:gsub("%.$", ""):lower()
        local sentence = tail:find("[!?]$") ~= nil or tail:find("…$", 1) ~= nil
        if tail:find("%.$") and not abbreviations[stem]
            and not tail:match("^%a%.$") then sentence = true end
        local length, common = Speeedy.wordInfo(word)
        local _, digits = word:gsub("%d", "")
        words[#words + 1] = word
        tokens[#tokens + 1] = {
            text = word, finish = finish, length = length, common = common,
            paragraph_start = paragraph_start, speeedy_aside = Speeedy.closesAside(word),
            sentence_end = sentence, paragraph_end = false,
            clause_end = tail:find("[,;:]$") ~= nil,
            number = digits > 0, digits = digits,
            aside_end = word:find("[%)%]][,;:.!?]*$") ~= nil,
        }
    end
    return words, tokens
end

function Pacing.chunkEnd(tokens, start, size)
    return math.min(#tokens, start + size - 1)
end

function Pacing.duration(tokens, first, last, options, elapsed_words)
    if options.adaptive_pacing == false then
        return (last - first + 1) * 60 / options.rsvp_speed
    end
    return Speeedy.duration(tokens, first, last, options, elapsed_words)
end

function Pacing.sentenceStart(tokens, index, previous)
    local start = math.min(index, #tokens)
    while start > 1 and not tokens[start - 1].sentence_end do start = start - 1 end
    if previous and start == index and start > 1 then
        return Pacing.sentenceStart(tokens, start - 1, false)
    end
    return math.max(1, start)
end

function Pacing.fingerprint(words)
    -- Adler-32 plus byte length and token count: a layout/content guard, not a security hash.
    local text = table.concat(words, " ")
    local a, b = 1, 0
    for i = 1, #text do
        a = (a + text:byte(i)) % 65521
        b = (b + a) % 65521
    end
    return #text .. ":" .. #words .. ":" .. (b * 65536 + a)
end

return Pacing
