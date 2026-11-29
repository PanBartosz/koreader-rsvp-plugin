# Adaptive timing and focused playback

Source review: 29 November 2026. Implemented in `2.0.0-rc.2`.

## What was checked

The [Speeedy engine](https://github.com/sami-29/speeedy/blob/028caa2d41eebb8c54309e4eebfb06f253ccc9f9/src/services/rsvp-engine.ts)
uses simple rules, despite describing the result as word complexity: its `smartWpm`
accelerates common words or words of at most three characters by 30%, slows words of
six/seven characters to 90% of base WPM, and words of eight or more to 75%.
It strips non-letter/non-number characters and has an explicit multilingual common-word list.
Punctuation adds separate weighting; paragraph and aside controls and an optional
30-word speed ramp are also implemented. There is no syllable/frequency inference in
that timing function. We did not benchmark its reading comfort against this plugin.

Its [reader component](https://github.com/sami-29/speeedy/blob/028caa2d41eebb8c54309e4eebfb06f253ccc9f9/src/components/rsvp-reader.ts)
hides the header, progress and bottom controls during focused playback/countdown,
then reveals them when paused. That interaction is the reference for our focused screen.

[SwiftRead's documented controls](https://swiftread.helpscoutdocs.com/article/108-syncing-importing-your-legacy-extension-settings)
separate long-word, number, punctuation, sentence and paragraph delays.
[Spreeder](https://helpdesk.ereflect.com/portal/en/kb/articles/advanced-settings)
documents variable timing for chunk length, and punctuation pauses in single-word mode.
Those docs establish available controls, not exact proprietary algorithms or proof of
comprehension improvement. Speeedy and Spreeder are different products.

## Our implementation

Independent Lua implementation; no Speeedy code or UI assets are bundled.
For base duration `b = 60 / WPM` seconds, with adaptive timing on:

1. For short/common non-numeric words, the word factor is `1 / (1 + boost / 100)`.
   Otherwise add `min(1, max(0, length - 5) * 0.1) * long_word_weight * overall_strength`.
2. For a token containing digits, also add
   `(0.15 + min(0.75, (digit_count - 1) * 0.1)) * number_weight * overall_strength`.
3. Each word receives at least the configured minimum exposure. Groups sum these times.
4. Add the strongest trailing boundary pause, in base-word durations, multiplied by
   overall strength: paragraph, otherwise sentence, otherwise clause, otherwise closing
   parenthesis/bracket. Defaults are respectively 2, 1, 0.4 and 0.15.
5. Apply the optional warm-up factor, tapering from 1.5 to 1 over the selected number
   of consumed words. Resume restarts this warm-up. Initial dwell applies at session start.

Every timing component can be changed independently; 0 disables an individual weight.
The older `pause_strength` setting remains an overall multiplier for added time, while
the short-word boost and exposure floor are separate. Turning adaptive timing off gives
exact base word durations (plus any separately enabled warm-up/start dwell).

Base-character counting excludes ASCII punctuation, common European/CJK punctuation
and U+0300–U+036F combining accents. The word list and abbreviation rules focus on PL/EN.
This is not full Unicode linguistic segmentation. No syllable model, word-frequency corpus,
individual learning model, physiological measurement or e-ink waveform calibration is included.
The 120 ms floor is a configurable starting point, not a measured limit of the display.

## Screen and fixation

Focused playback paints only the word and marker inside the refreshed band. Pause reveals
context and controls without moving the word; transitions redraw the entire player so
old controls are cleared. Hidden controls cannot trigger actions. The existing hardware
buttons, keyboard shortcuts and swipes remain available.

Recognition-point alignment is for single words. Selecting groups disables alignment;
enabling alignment selects a one-word group. The marker is never drawn for multiword groups.
Recognition positions use the 1st character for a one-character word, 2nd for 2–5,
3rd for 6–9, and 4th for longer words, excluding leading/trailing punctuation. Extremely
wide tokens can still be clamped, shrunk or wrapped to fit; overflow pauses for inspection.

Native tests cover timing, touch dispatch, a blank canvas outside the active word band,
portrait/landscape rendering and package installation. They cannot establish physical
ghosting, subjective comfort or reading comprehension; the RC needs a device trial.
