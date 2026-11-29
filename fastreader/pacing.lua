-- Pure text/pacing policy. Durations are dwell times, never catch-up deadlines.
local Pacing = {}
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
        if previous and text:sub(previous.finish, start - 1):match(paragraph_newline and "\n" or "\n%s*\n") then
            previous.paragraph_end = true
            previous.sentence_end = true
        end
        local tail = trim_quotes(word)
        local stem = tail:gsub("%.$", ""):lower()
        local sentence = tail:find("[!?]$") ~= nil or tail:find("…$", 1) ~= nil
        if tail:find("%.$") and not abbreviations[stem]
            and not tail:match("^%a%.$") then sentence = true end
        words[#words + 1] = word
        tokens[#tokens + 1] = {
            text = word, finish = finish, length = Pacing.length(word),
            sentence_end = sentence, paragraph_end = false,
            clause_end = tail:find("[,;:]$") ~= nil,
            number = tail:find("%d") ~= nil,
        }
    end
    return words, tokens
end

function Pacing.chunkEnd(tokens, start, size)
    local finish = math.min(#tokens, start + size - 1)
    for i = start, finish do
        if tokens[i].sentence_end or tokens[i].clause_end then return i end
    end
    return finish
end

function Pacing.duration(tokens, first, last, options, elapsed_words)
    local beats = last - first + 1
    if options.adaptive_pacing then
        local extra = 0
        for i = first, last do
            local token = tokens[i]
            extra = extra + math.min(1, math.max(0, token.length - 8) * 0.09)
            if token.number then extra = extra + 0.25 end
        end
        local tail = tokens[last]
        if tail.paragraph_end then extra = extra + 2
        elseif tail.sentence_end then extra = extra + 1.25
        elseif tail.clause_end then extra = extra + 0.45 end
        beats = beats + extra * (options.pause_strength or 1)
    end
    local ramp = options.warmup_words or 0
    local factor = ramp > 0 and 1 + 0.5 * math.max(0, 1 - (elapsed_words or 0) / ramp) or 1
    return beats * 60 / options.rsvp_speed * factor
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
