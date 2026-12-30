# Murmurs (working title)

A first-person factory game where the factory makes music. The full design is in
`murmurs-claude-code-prompt.md`.

**Status:** Milestone 1 (metronome and audio test). There's nothing to play yet.

## Running it

You need [Godot 4.8](https://godotengine.org/download) (the standard version, not .NET).

1. In Godot's project list, choose **Import** and pick this folder's `project.godot`.
2. Press **F5**.

For now that runs the audio timing test. It takes about a minute, makes a lot of
beeps and harp notes, and adds a row to a table after each case. The table is also
saved as `timing-results.txt` in this folder. Every `mixer` row should say **ok**. The
`godot` rows are expected to say **OVER 5 ms**: they show why we made our own mixer.

From a terminal, run the import once first:

```bash
godot --headless --path . --import
```

```bash
godot --path . -- quit
```

```bash
godot --headless --path . -s res://tests/unit/run_tests.gd
```

## Where things are

| Folder | What's in it |
|---|---|
| `data/` | Numbers to tune, such as the tempo |
| `sim/` | Game rules, with no graphics or sound code |
| `audio/` | Schedules notes and plays them |
| `native/`, `bin/` | The C++ add-on: its source, and the built files for Linux and Windows |
| `assets/sounds/` | The placeholder soundfont and its licence |
| `tests/` | Automated tests and the timing test |
| `docs/audio-timing.md` | How the audio works, and the measurements |

You only need `tools/build_native.sh` if you change something in `native/`.
