# FastReader — adaptive RSVP for KOReader

An MIT-licensed fork of [Ivan Karpushchenko's FastReader](https://github.com/karpushchenko/koreader-rsvp-plugin),
focused on comfortable e-ink reading and integration with the book already open in KOReader.
It uses KOReader's document providers, page navigation and per-book sidecars. There is no
second library, cloud service, account or separate ebook parser.

**2.0.0-rc.2 is a release candidate.** Native rendering and integration are tested on
KOReader 2026.07.1. Physical refresh quality, ghosting and button ergonomics need a device
trial; a desktop framebuffer cannot establish those results.

## Current interface

<p>
  <img src="docs/images/player.png" width="280" alt="FastReader focused playback with one word and recognition-point guides">
  <img src="docs/images/context.png" width="280" alt="Paused FastReader showing selectable sentence context">
  <img src="docs/images/settings.png" width="280" alt="FastReader profiles, pacing, typography and e-ink settings">
</p>

Actual KOReader 2026.07.1 captures of this release candidate, generated from the native
integration tests. The sample is Shakespeare's public-domain *Romeo and Juliet*.
The screen captures show layout; they do not simulate physical e-ink response or ghosting.

## What changed

- Focused playback shows only the word and fixation marker. Tap anywhere to pause and
  reveal context, a compact toolbar, speed controls and settings. Hidden buttons have no
  active touch targets. The word stays in the same place when controls appear.
- Natural timing gradually lengthens words above five base characters. Short words and a
  small explicit list of common Polish/English words can pass faster. Numbers receive an
  additional delay that grows with digit count. Quotes, punctuation and combining accents
  do not inflate word length. This is a heuristic, not a linguistic difficulty model.
- **Adaptive timing** provides independent long-word, short/common-word, number, comma,
  sentence, paragraph and closing-parenthesis controls. A configurable minimum exposure
  defaults to 120 ms. This is a conservative default to try on e-ink, not hardware calibration.
- Single-word recognition-point alignment and multiword groups are mutually exclusive.
  Enabling alignment selects one word; choosing groups disables alignment and its marker.
  Existing grouped preferences are migrated to centered groups.
- Actual groups of 1–3 words advance together. Groups end at punctuation and shrink to
  fit the available width. WPM describes the **base word rate**, not the final average
  including pauses. Two words at 300 WPM take 400 ms with adaptive timing disabled.
- Optional warm-up starts at two-thirds of the chosen rate and reaches it over the
  configured number of words. Initial dwell gives you time to find the text.
- Tap to pause, see nearby text and select an exact word. Rewind and Next navigate
  sentence boundaries **within the current page**. Book returns to ordinary reading.
- Page-forward buttons pause/play; page-back buttons rewind. Both left/right key groups
  work. Swipe up/down adjusts WPM by 10; left/right navigates sentences.
- Settings are available in the player. Sans, serif and monospace are built in;
  Atkinson Hyperlegible Next, Literata and Bookerly appear if already installed.
  No proprietary fonts are redistributed. Font size and fixation markers are adjustable.
- Pause and restart persist a cursor in the book's `.sdr` metadata. Page identity and a
  content fingerprint prevent reuse against a replaced or differently laid-out page.
  Normal KOReader progress, highlights and library integrations remain in their usual places.
- Rotation pauses playback and tries to match a short phrase after reflow. An ambiguous
  match stays paused and asks you to check the context. Wake-up never starts playback.
- The player updates only its focus band while playing. DU/fast is the default;
  A2 is experimental, and a slower quality mode plus optional periodic cleanup are available.
  These settings do not change KOReader's global refresh policy.
- Timers are cancelled on exit; stale callbacks cannot advance another session. Extraction
  exceptions stop reading instead of silently skipping a page. Scroll overlap is detected
  using native text positions. The old one-character XPointer fallback is removed.
- Polish player labels and settings are included; other languages use KOReader translations
  where available, with English fallback.

## Install and start

1. Download `fastreader.koplugin.zip` from this fork's
   [Releases](https://github.com/PanBartosz/koreader-rsvp-plugin/releases).
2. Exit KOReader and back up the existing `plugins/fastreader.koplugin` directory and
   `settings/fastreader.lua`. Replace the plugin directory with the ZIP's single
   `fastreader.koplugin/` directory. Existing preference keys are retained.
3. Restart KOReader. Open a book, then **Tools → More tools → FastReader → Start/Stop RSVP**,
   or use the existing **RSVP Reading** dispatcher action/assigned gesture.
4. Tap anywhere to pause, then **Settings → Reading profiles → Focus** for single-word,
   focused playback with adaptive timing. **E-ink comfort** selects centered two-word groups.
   Profiles preserve your WPM; Focus also preserves your chosen typeface.
5. Adjust **Settings → Adaptive timing** to tune each timing rule independently. Turn off
   **Hide controls while reading** if you prefer persistent controls. The first tap in
   focused playback always pauses; a second tap can activate a revealed control.

This is a replacement for FastReader, not an additional plugin: keep one installation with
that folder name. Existing Bookshelf shortcuts and dispatcher bindings still work. This
fork is not the upstream entry in ZenPM's catalog; use releases from **PanBartosz** for updates.

## Controls

| Input | Action |
| --- | --- |
| Tap the focus area | Pause / play |
| Tap a word in paused context | Move to that word, remain paused |
| Rewind / page-back / swipe left | Start of this sentence; again for the previous sentence |
| Next / swipe right | Start of next sentence on this page |
| Play / page-forward / Enter | Pause / play |
| −10 / +10 / swipe down or up | Change base speed |
| Settings (visible while paused) | Open settings, remain paused on return |
| Top-left Book / Back / Menu | Close RSVP and return to normal reading |
| Rotate / suspend | Pause; never resume silently |

An unusually long token wraps. If it still does not fit, playback pauses and tapping the
focus band opens the full text in KOReader's scrollable viewer. It is not silently skipped.
The optional preview is available with persistent controls; focused playback hides it.
Only the focus word/group advances the cursor.

## Reading profiles and limits

**Comfort** uses two-word groups, adaptive pauses, eight warm-up words and a 0.6-second
initial dwell. **Focus** uses one word, recognition-point guides, eight warm-up words,
0.6-second initial dwell and the default adaptive weights. **Constant timing** disables
adaptive timing (including the exposure floor) and warm-up for comparison. Existing speed,
font and group size are retained on upgrade; focused playback is enabled by default.
Select Focus to replace an existing grouped setup with the single-word experience.

At 300 base WPM, after warm-up and without punctuation, the default settings give:

| Example | Exposure |
| --- | --- |
| `i`, `jest` (short/common) | 154 ms |
| `czyta` (5 characters) | 200 ms |
| `księga` (6 characters) | 220 ms |
| `przeciwieństwo` (14 characters) | 380 ms |
| `123` (three digits) | 270 ms |
| `czyta.` (sentence boundary) | 400 ms |

The period adds one base-word duration (200 ms here). Paragraph pauses replace sentence
pauses rather than adding both; closing-parenthesis pauses apply only when no stronger
boundary is present. Groups sum the dwell of every displayed word and add their boundary
pause once. No adaptive reading-speed or comprehension measurement is performed.
See [timing research and decisions](docs/adaptive-timing.md) for exact rules and sources.

Pacing is heuristic, including a small Polish/English abbreviation list. It does not perform
linguistic parsing, OCR or comprehension analysis. Continuous unspaced CJK and complex mixed
right-to-left text are not segmented into linguistic words. Text PDFs follow the provider's
reading order; scanned PDFs require OCR elsewhere. Empty/image pages can be traversed;
provider exceptions stop the session. Sentence controls and paused context cover the
current extracted page; use ordinary reading to move farther back.

The cursor is saved on pause, stop and page transitions, not every displayed word. A forced
crash or power loss can lose the last unsaved portion. Layout/content changes that cannot
be matched safely start at the current page, with review requested for rotation. Settings
are global, cursors are per book. No synchronization service is added by this plugin.

## Why these features

The current focused screen and short/common-word acceleration are informed by source
inspection of [Speeedy](https://github.com/sami-29/speeedy). The Lua implementation is
independent, with a gradual length curve, digit-sensitive delays and an exposure floor.
The earlier research covered adjustable pauses and chunking from
[SwiftRead](https://swiftread.helpscoutdocs.com/article/108-syncing-importing-your-legacy-extension-settings)
and [Spreeder](https://helpdesk.ereflect.com/portal/en/kb/articles/advanced-settings),
context and rewind from [FlowRead](https://github.com/ankitchouhan1020/flowread), and the
page/context controls of [RSVPNano](https://github.com/ionutdecebal/rsvpnano).
Their device/display assumptions differ. This fork keeps the original KOReader integration
and implements its own pacing and player; it does not promise higher comprehension at a
particular WPM. On Libra Colour, KOReader already maps fast refresh to DU: A2 is an option
to compare on hardware, not a universal fix.

## Development and validation

Lua 5.1 and LuaJIT are supported. Runtime modules are loaded eagerly before KOReader's
PluginLoader restores its search path. There are no added runtime dependencies.

```sh
make check-all KOREADER_DIR=/path/to/koreader
make test LUA=lua5.1
make integration KOREADER_DIR=/path/to/koreader \
  INTEGRATION_ARGS='--busted -- --busted=--shuffle --busted=--repeat=3'
make integration-coverage KOREADER_DIR=/path/to/koreader
make package-check KOREADER_DIR=/path/to/koreader
```

Tests use Busted, LuaCov and real KOReader providers/widgets in an isolated native runtime,
including the extracted release ZIP. See [testing.md](docs/testing.md) and [AGENTS.md](AGENTS.md).
Run native checks with `SDL_VIDEO_DRIVER=dummy SDL_AUDIODRIVER=dummy` so they never open a window.
Set `FASTREADER_QA_DIR` to an existing directory to export native player images during tests.

The original MIT copyright is retained in [LICENSE](LICENSE). Changes in this fork are
also available under the MIT license.
