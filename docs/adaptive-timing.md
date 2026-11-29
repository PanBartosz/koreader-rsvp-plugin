# Speeedy timing and ORP port (RC4)

The reference is [sami-29/speeedy at 028caa2d41eebb8c54309e4eebfb06f253ccc9f9](https://github.com/sami-29/speeedy/tree/028caa2d41eebb8c54309e4eebfb06f253ccc9f9),
reviewed 29 November 2026. RC3 replaces the independent RC2 heuristics with a Lua port.

## Preserved behavior

`fastreader/speeedy.lua` ports `smartWpm`, `getPauseMultiplier`, `closesAsideFromToken`,
`rampWpm`, and the duration calculation in `RSVPEngine.scheduleNext`.
The original multilingual common-word list is included. Defaults match
[`defaults.ts`](https://github.com/sami-29/speeedy/blob/028caa2d41eebb8c54309e4eebfb06f253ccc9f9/src/services/defaults.ts):
300 base WPM, Smart Speed off, sentence/punctuation coefficient 2, paragraph multiplier 1.8,
closing-aside multiplier enabled, comma-as-sentence off, ramp off (target 500).
The explicit **Speeedy + Smart Speed** profile turns Smart Speed on and preserves user WPM.

For a group of N tokens at zero-based stream position I:

1. Optional ramp changes base WPM linearly toward the target over I = 0…30; later
   positions use the target. Pause/resume does not reset I.
2. Smart Speed examines the **first token**. Common words or cleaned UTF-16 length ≤3
   use `min(WPM * 1.3, 1600)`. Length ≥8 uses `max(WPM * 0.75, 50)`; length ≥6 uses
   `max(WPM * 0.9, 50)`. Other tokens keep base WPM. Numbers have no special bonus.
3. Base group duration is `N * 60 / resulting_WPM` seconds.
4. Multiply by `1 + (last_token_pause_multiplier - 1) * sentence_coefficient`.
   Period/exclamation/question mark and the original supported closing quotes yield
   token multiplier 2; comma/semicolon normally 1.4 (2 with comma-as-sentence on),
   colon 1.4. The original CJK/Arabic punctuation cases are preserved.
5. If the first token starts a new paragraph and paragraph multiplier >1, multiply by it.
6. If the last token closes an aside and the option is on, multiply by 1.15.

This preserves source quirks, including abbreviation punctuation and the extra literal
closing bracket in two upstream Slavic-quote regexes. We do not silently correct them
while claiming parity. Those cases are covered by comparison fixtures.
There is no RC2 exposure floor, independent numeric delay, gradually growing per-letter
penalty, added initial dwell or eight-word warm-up. Old keys are retained but set to zero.

`fastreader/speeedy_unicode.lua` supplies JavaScript-compatible Letter/Number classification,
lowercasing and UTF-16 length for timing. It is generated using Unicode 17.0 properties
with Node 26.13.1. Combining marks are removed by the Letter/Number filter, while astral
letters/numbers count as two UTF-16 units, as in JS. The helper is pure Lua at runtime.

## What parity means

The checked reference TypeScript files are unmodified upstream files. `SOURCE.json`
records their source commit, Git blob hashes and SHA-256. `tests/reference/generate.mjs`
loads the actual `RSVPEngine`, intercepts its scheduled timeout and saves 256 expected
cases. It does not reimplement the duration formula. LuaJIT and Lua 5.1 execute the port
against these fixtures; tolerance is one millionth of a millisecond.

Inputs include default/Smart Speed modes, length boundaries, multilingual common words,
Unicode/astral/combining characters, numbers, punctuation, quotes, paragraph/aside stacking,
WPM clamps, groups and ramp positions. The generator uses Speeedy’s own whitespace fallback
so both systems receive identical tokens, rather than comparing unrelated importers.

KOReader’s native providers remain responsible for extraction, word boundaries and paragraph
metadata. crengine newlines indicate paragraph boundaries; PDF geometry may not expose
paragraphs. Soft hyphens and nonbreaking spaces retain the existing native normalization.
Speeedy’s browser importer/Intl.Segmenter is not ported. Consequently the parity claim is
about calculated duration for identical words and context, not identical whole-book parsing.
The optional ramp position is local to the native reading stream, saved with its cursor;
we do not invent a full-book word offset. E-ink rendering latency is outside the formula.

## Group recognition point

RC4 also ports `computeOrp` and `findPivotInOriginal`. Groups contain 1–5 consecutive
available tokens, joined with spaces. The combined Letter/Number UTF-16 length selects
zero-based pivot 0 for length ≤1, 1 for ≤5, 2 for ≤9, otherwise 3. Early/Late shifts it
using the upstream bounds. The source algorithm maps back to the original text and retains
combining marks inside the core. Its short-astral fallback is preserved too.

`generate-orp.mjs` calls the unmodified original function for 138 comparison cases;
these cover every boundary, positions, multiword groups, punctuation, Unicode marks
and astral characters. Node is still a development dependency only.

## Native display boundary

A single group pivot is regular-sized, bold, and red `#e63946` on a color-enabled display
in Color / quality mode. DU/A2 use a bold black pivot because their waveforms are
monochrome. Guides and peripheral context are independently configurable. Pivot glyphs
use native TextWidget shaping rendered to a coverage mask and the RGB32 color blitter:
plain TextWidget `fgcolor` reduces color to luminance, so it is not sufficient for red.

The group retains its tokens as fonts shrink or text wraps. Multi-line overflow is a
native safety boundary: no single-line ORP on wrapped text, and an oversized group pauses
for inspection rather than skipping text. Unlike the browser’s pause display, the native
player retains the complete group during pause. Peripheral context starts after the group,
rather than repeating its second word. These display differences do not alter the source
ORP or timing formulas. Native page boundaries may yield a shorter final group.

Focused playback and native controls stay enabled. Browser Bionic Reading, dialogue/aside
colors, audio, importer and CSS font sizes are not ported. The separate Constant timing
mode bypasses timing modifiers. Physical panel latency is not measured by software parity.

The source MIT permission notice is distributed in `docs/licenses/Speeedy-MIT.txt`.
