# Audio timing

## How it works

- `NoteMixer` (C++) counts every audio frame it makes. That count is the game's
  only musical time. `WorldClock` turns it into steps, beats and bars.
- `NoteScheduler` hands over each note about half a second early, with the exact
  frame it should start on. Slow game frames don't matter unless the game freezes
  for longer than that. Then the missed notes are skipped, not played late.
- `SoundFont` turns soundfont notes into plain samples before they're needed, with
  sustain loops and release included. Nothing is synthesised during play.
- For visuals, use `AudioEngine.heard_frame()`. It allows for the sound card's delay.

## Results

Target: within 5 ms. 120 BPM 16th notes, with 4 notes at once every half bar.
Measured on Linux through PulseAudio with a virtual sound card, 44 notes per case.
"Worst" is the furthest any note was from its place in the beat, after removing the
fixed sound card delay.

| Case | Godot's players, worst | Our mixer, worst |
|---|---|---|
| Beep, 60 FPS | 13.6 ms | 0.000 ms |
| Harp (soundfont), 60 FPS | 12.8 ms | 0.000 ms |
| Beep, 10 FPS | about 100 ms or more | 0.000 ms |
| Harp (soundfont), 10 FPS | about 100 ms or more | 0.000 ms |
| Beep, random 50-400 ms freezes | not tested | 0.000 ms |
| Harp, random 50-400 ms freezes | not tested | 0.000 ms |

- The mixer gave the same result at 44.1 and 48 kHz.
- As a separate check, the sound server's output was recorded outside the game and
  compared with a perfect performance. Every frame matched, apart from 16-bit rounding.
- At 10 FPS, Godot's players are so late that neighbouring notes overlap, so those
  numbers are rough.
- The test also checks itself first, by finding faked errors of known size.

## Remember for Milestone 2

- **Leave headroom.** Four full-volume harp notes at once peak at 2.4 times the
  maximum and distort. The sound map's loudness step must turn sounds down, and the
  output needs a limiter for big rows.
- **Sample rate changes.** Notes are made for the current sound card rate. If it
  changes while playing (for example, new headphones), they need making again.
