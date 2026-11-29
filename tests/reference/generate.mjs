// Run the pinned, unmodified Speeedy engine; never duplicate its timing formula here.
import { writeFileSync, readFileSync } from 'node:fs';
import { createHash } from 'node:crypto';
import { RSVPEngine } from './speeedy/rsvp-engine.ts';
import { DEFAULT_SETTINGS } from './speeedy/defaults.ts';

const source = JSON.parse(readFileSync(new URL('./speeedy/SOURCE.json', import.meta.url)));
for (const [name, hashes] of Object.entries(source.files)) {
    const bytes = readFileSync(new URL('./speeedy/' + name, import.meta.url));
    if (createHash('sha256').update(bytes).digest('hex') !== hashes.sha256) {
        throw new Error('Modified upstream reference: ' + name);
    }
}

const originalTimer = globalThis.setTimeout;
const originalClear = globalThis.clearTimeout;
const originalSegmenter = Intl.Segmenter;
let dwell;
globalThis.setTimeout = (_callback, ms) => { dwell = ms; return 1; };
globalThis.clearTimeout = () => {};
// KOReader provides words. Use Speeedy's own whitespace fallback to feed identical
// tokens including quotes, rather than compare two different document parsers.
delete Intl.Segmenter;
const cases = [];
function capture(name, text, settings = {}, index = 0) {
    const options = { ...DEFAULT_SETTINGS, ...settings };
    const engine = new RSVPEngine();
    engine.load(text, options);
    engine.seekToWord(index);
    dwell = undefined;
    engine.play(options);
    if (!Number.isFinite(dwell)) throw new Error(`No dwell: ${name}`);
    const state = engine.getState();
    cases.push({ name, words: state.currentTokens.map(t => t.text),
        paragraph_start: state.currentTokens[0].context?.paragraphStart ?? false,
        expected_aside: state.currentTokens.at(-1).context?.closesAside ?? false,
        index: state.displayWordIndex, expected_ms: dwell,
        options: { rsvp_speed: options.wpm, adaptive_pacing: true,
            smart_speed: options.smartSpeed,
            sentence_pause_multiplier: options.sentencePauseMultiplier,
            paragraph_pause_multiplier: options.paragraphPauseMultiplier,
            context_pause_on_close: options.contextPauseOnClose,
            comma_as_pause: options.commaAsPause,
            speed_ramp_enabled: options.speedRampEnabled,
            speed_ramp_target: options.speedRampTarget } });
}
try {
    const words = ['i', 'jest', 'ŻE', 'SIĘ', 'the', 'that', 'from', 'czyta', 'księga',
        'przeciwieństwo', 'supercalifragilisticexpialidocious', 'КОЙТО', 'ŠTO', 'TÁ',
        '123', '123456789', '12.50', '$999', '„czyta”', 'czyta.', 'czyta,', 'czyta;',
        'czyta:', 'czyta!', 'czyta?', 'czyta…', 'dr.', 'word."', 'word.”', '(word)',
        'word)]', 'word)]”', 'word)]”,', 'word]', "word'", "word',", 'word).',
        'word。', 'word，', 'word؟', 'word！', 'cafe\u0301', '日本語', '𐐀𐐀𐐀𐐀',
        '𝟙𝟚𝟛𝟜', '😀', 'a-b', '„”', ...Array.from({ length: 24 }, (_, i) => 'x'.repeat(i + 1))];
    for (const smartSpeed of [false, true]) {
        for (const word of words) capture(`${smartSpeed ? 'smart' : 'default'}: ${word}`, word, { smartSpeed });
    }
    for (const wpm of [50, 300, 1000, 1600]) {
        for (const word of ['i', 'księga', 'przeciwieństwo', 'word.', 'word,', '(word)']) {
            capture(`rate ${wpm}: ${word}`, word, { wpm, smartSpeed: true });
        }
    }
    for (const sentencePauseMultiplier of [0, 0.5, 2, 4]) {
        for (const commaAsPause of [false, true]) {
            for (const word of ['word,', 'word.', 'word;', 'word:']) {
                capture(`punctuation ${sentencePauseMultiplier}/${commaAsPause}: ${word}`,
                    word, { sentencePauseMultiplier, commaAsPause, smartSpeed: true });
            }
        }
    }
    for (const paragraphPauseMultiplier of [1, 1.8, 3]) {
        for (const contextPauseOnClose of [false, true]) {
            for (const word of ['word', 'word.', '(word)', 'word).']) {
                capture(`paragraph ${paragraphPauseMultiplier}/${contextPauseOnClose}: ${word}`,
                    `previous.\n\n${word}`, { paragraphPauseMultiplier, contextPauseOnClose,
                        smartSpeed: true }, 1);
            }
        }
    }
    for (const index of [0, 1, 15, 29, 30, 50]) {
        for (const smartSpeed of [false, true]) {
            capture(`ramp ${index}/${smartSpeed}`, Array(60).fill('przeciwieństwo').join(' '),
                { speedRampEnabled: true, speedRampTarget: 500, smartSpeed }, index);
        }
    }
    for (const chunkSize of [2, 3, 4, 5]) {
        for (const text of ['i przeciwieństwo.', 'przeciwieństwo i word.', 'word. next paragraph',
            'word word). third', 'previous.\n\ni longword word.']) {
            capture(`group ${chunkSize}: ${text}`, text,
                { chunkSize, smartSpeed: true }, text.includes('\n') ? 1 : 0);
        }
    }
} finally {
    globalThis.setTimeout = originalTimer;
    globalThis.clearTimeout = originalClear;
    Intl.Segmenter = originalSegmenter;
}
function lua(value) {
    if (typeof value === 'string') return JSON.stringify(value);
    if (typeof value === 'number' || typeof value === 'boolean') return String(value);
    if (Array.isArray(value)) return '{' + value.map(lua).join(', ') + '}';
    return '{' + Object.entries(value).map(([k,v]) => `[${lua(k)}] = ${lua(v)}`).join(', ') + '}';
}
const result = '-- Generated by tests/reference/generate.mjs from the original engine.\nreturn {\n'
    + cases.map(c => '    ' + lua(c) + ',').join('\n') + '\n}\n';
const file = new URL('./speeedy-cases.lua', import.meta.url);
if (process.argv.includes('--check')) {
    if (readFileSync(file, 'utf8') !== result) throw new Error('Reference fixtures changed');
} else writeFileSync(file, result);
console.log(`${cases.length} original Speeedy cases; fixture SHA256 ${createHash('sha256').update(result).digest('hex')}`);
