# FastReader — Speeedy timing and group ORP for KOReader

An MIT-licensed fork of [Ivan Karpushchenko’s FastReader](https://github.com/karpushchenko/koreader-rsvp-plugin)
with a focused e-ink player and a faithful port of the timing and group ORP rules from
[Speeedy](https://github.com/sami-29/speeedy). It reads the book already open in KOReader,
using its native document providers and per-book sidecars.

**2.0.0-rc.4 is a release candidate.** RC4 adds Speeedy’s shared group pivot, visual emphasis and peripheral context.
Timing calculations are checked against the pinned original TypeScript engine, not just
against a second implementation of our own formula. Physical e-ink response still needs
a device trial; matching calculated durations does not make LCD and e-ink refresh identical.

## Current interface

<p>
  <img src="docs/images/group-color.png" width="280" alt="Two-word group with a red bold pivot and peripheral context">
  <img src="docs/images/player.png" width="280" alt="Monochrome reading with a bold pivot and recognition-point guides">
  <img src="docs/images/context.png" width="280" alt="Paused reading with selectable context and compact controls">
  <img src="docs/images/settings.png" width="280" alt="Speeedy Smart Speed and timing settings in KOReader">
</p>

Actual KOReader 2026.07.1 captures. The sample is Shakespeare’s public-domain *Romeo and Juliet*.

## Timing

- **Speeedy factory timing:** 300 WPM, Smart Speed off, punctuation multiplier 2,
  paragraph multiplier 1.8, closing-aside pause on, comma-as-sentence off, speed ramp off.
- **Speeedy + Smart Speed:** the same timing controls with Smart Speed on. Short/common
  words run at 130% of base speed; 6–7-character words at 90%; words of 8+ characters
  at 75%. The original multilingual common-word list is retained. Numbers follow the
  same rules as other tokens; there is no additional numeric delay.
- With the default punctuation control, a period makes a token last **3×** as long,
  a comma/semicolon/colon **1.8×**. A paragraph start multiplies its first token by 1.8;
  a closing aside multiplies duration by 1.15. These factors combine, as in Speeedy.
- No 120 ms minimum, per-letter extension curve, numeric bonus, extra initial dwell or
  eight-word warm-up remains active. Old preference keys are retained but neutralized.
- Optional speed ramp uses Speeedy’s 30-word linear change from base WPM to a target
  (500 by default). Pause does not reset the ramp; the local stream index is saved with
  the book cursor. It starts from the locally opened reading stream, not a whole-book
  word index that KOReader’s page extractor does not provide.
- Groups of **1–5 words** use Speeedy’s first-word speed and last-word punctuation.
  They may cross sentence boundaries. Their dwell scales with the number of words.
  A group retains all its available tokens when it needs a smaller font or wrapping.

## Group ORP and visual highlights

ORP works with every group size. Speeedy joins the group with spaces and computes one
pivot from its combined letter/number length. For example, `i nagle` highlights the `a`
in the second word. Only that pivot is bold; the surrounding text uses regular weight.
The Early / Balanced / Late positions port the original index adjustment. The horizontal
pivot offset is independent (default −10% of the player width).

Guides are on by default and can be hidden without removing the pivot. Peripheral context
is also on, one word before and after the active group (configurable 1–3). These context
words do not count toward the current group or its dwell. Context follows the actual end
of the group, avoiding the browser’s duplicate-next-word behavior in multiword mode.
Pause keeps the current group and its anchor in place.

**E-ink has two explicit visual variants:**

- **Fast DU / A2:** regular black text with a bold black pivot and black guides. These
  waveforms are monochrome; changing the pivot color cannot make them display red.
- **Color / quality:** the chosen pivot color (Speeedy red `#e63946` by default) on a
  color-enabled screen, with color refresh hints. This can be slower on a Kaleido panel.
  Monochrome screens keep the bold black pivot. Quality frames use KOReader’s `[partial]`
  refresh so RSVP groups do not consume the reader’s global page-flash counter.

The **E-ink comfort · groups of two** profile selects two words + ORP + Smart Speed, retaining
WPM and font, using Fast DU. Color is available under **E-ink refresh → Refresh mode**.
The player is opaque, and the refresh region includes the group and peripheral context.
Wide groups shrink the font, then wrap if necessary. A wrapped multi-line group omits the
single-line pivot; if all text still cannot fit, playback pauses for the full-text viewer.

Examples at 300 WPM with Smart Speed enabled, ramp off and default pause settings:

| Token/context | Exposure |
| --- | --- |
| `i`, `jest`, `123` | 154 ms |
| `hello` | 200 ms |
| `księga` (6 characters) | 222 ms |
| `przeciwieństwo` (14 characters) | 267 ms |
| `hello,` | 360 ms |
| `hello.` | 600 ms |
| `hello` at a new paragraph | 360 ms |
| `(hello)` | 230 ms |

See [port scope, exact rules and reference tests](docs/adaptive-timing.md). In particular,
KOReader supplies native words and paragraph metadata; this is a timing port, not Speeedy’s
browser document importer or `Intl.Segmenter`. Different source tokenization can yield
other word sequences. Sentence navigation still uses the existing PL/EN abbreviation rules;
those navigation heuristics do not change Speeedy’s punctuation timing.

## Install and start

1. Download `fastreader.koplugin.zip` from [this fork’s releases](https://github.com/PanBartosz/koreader-rsvp-plugin/releases).
2. Exit KOReader and back up `plugins/fastreader.koplugin` and `settings/fastreader.lua`.
   Replace the plugin directory with the ZIP’s single `fastreader.koplugin/` root.
3. Restart KOReader and open a book. Use **Tools → More tools → FastReader → Start/Stop RSVP**,
   or your existing **RSVP Reading** gesture/Bookshelf shortcut.
4. Tap to pause, then **Settings → Reading profiles → E-ink comfort · groups of two**
   for grouped reading, or **Speeedy + Smart Speed** for single words.
   This profile preserves your existing base WPM and typeface. **Speeedy factory timing**
   explicitly resets base WPM to 300 and turns Smart Speed off.
5. **Speeedy timing** contains the original timing controls. **Constant timing** bypasses
   all modifiers for comparison. **Hide controls while reading** restores persistent
   controls if turned off.

This replaces FastReader; do not keep a duplicate plugin installation. Existing speed,
font and group preferences are retained on upgrade. New installations default to 300 WPM
with Smart Speed off, matching Speeedy’s timing defaults. The native interface deliberately
keeps focused playback enabled. Browser audio, Bionic Reading and dialogue/aside colors
are not part of this port; native font sizes and extraction remain KOReader’s.

## Controls and native integration

| Input | Action |
| --- | --- |
| Tap during focused playback | Pause and show controls; hidden buttons cannot activate |
| Tap focus area while paused / Play / page-forward | Resume |
| Tap a paused context word | Select that word, remain paused |
| Rewind / page-back / swipe left | This sentence’s beginning; again for the preceding sentence |
| Next / swipe right | Next sentence on the current native page |
| −10 / +10 / swipe down or up | Change base WPM |
| Settings (visible while paused) | Open settings; closing them leaves playback paused |
| Top-left Book / Back / Menu | Return to normal reading |
| Rotation / suspend | Pause; never resume silently |

The word stays in the same place when controls appear, and remains visible after rotation.
The player refreshes only the focus band during playback. Fast/DU is the default on Libra
Colour; optional A2, quality refresh and periodic cleanup remain available separately.
An exceptionally long token wraps; if still too large, reading pauses for a full-text viewer.

Cursor state is saved on pause, exit and page transitions in the book’s `.sdr` metadata.
Content fingerprints guard replaced/reflowed pages. Unknown extraction errors stop reading;
scroll overlap uses native positions. Resume after ambiguous rotation asks for context review.
Bookshelf, Bookends, normal KOReader progress/highlights and library synchronization stay in
place. There is no extra library or cloud service. Settings remain global, cursors per book.

Sentence controls/context cover the current extracted page. PDFs use provider reading order;
scanned PDFs need OCR elsewhere. Unspaced CJK is not newly segmented into words. Forced
power loss can lose the last unsaved portion of the cursor. No comprehension measurement
or guarantee of comfort at a particular WPM is made.

## Development and validation

Lua 5.1/LuaJIT; KOReader 2026.07.1. No Node runtime is required on the reader.

```sh
node tests/reference/generate.mjs --check   # Node 24+; original TS engine
node tests/reference/generate-orp.mjs --check
make check-all KOREADER_DIR=/path/to/koreader
make test LUA=lua5.1
make integration KOREADER_DIR=/path/to/koreader \
  INTEGRATION_ARGS='--busted -- --busted=--shuffle --busted=--repeat=3'
make integration-coverage KOREADER_DIR=/path/to/koreader
```

Use `SDL_VIDEO_DRIVER=dummy SDL_AUDIODRIVER=dummy` for headless checks. The native suite
loads real providers/widgets and the extracted release ZIP. Reference fixtures cover 256 timing and 138 ORP
original-engine cases; see [testing.md](docs/testing.md) and [AGENTS.md](AGENTS.md).
`FASTREADER_QA_DIR` exports native screenshots; use public-domain fixtures for documentation.

Original FastReader copyright is retained in [LICENSE](LICENSE). The port incorporates
Speeedy’s MIT-licensed timing code and common-word list; its copyright and permission notice
are included in [Speeedy-MIT.txt](docs/licenses/Speeedy-MIT.txt) and the installation ZIP.
