# Murmurs (working title)

A first-person factory game where the factory makes music. The full design is in
`murmurs-claude-code-prompt.md`.

**Status:** Milestone 3 (the vat). Co-op and saving come next.

## Running it

You need [Godot 4.8](https://godotengine.org/download) (the standard version, not .NET).

1. In Godot's project list, choose **Import** and pick this folder's `project.godot`.
2. Press **F5**.

To get a newer version later, close Godot, run `git pull` in this folder, and open it again.

### Things to try

Press **2** for the build tool, and use the **mouse wheel** to choose what to build.

1. Place a **vacuum** beside the nest. It turns to face the nest by itself.
2. Hold **Ctrl** and place some **alto strings** and **bass strings** side by side.
   Touching machines link into a row and share one supply line and one exit line.
3. Place the **vat** a little way off. It only lets colorful ones in.
4. Choose **pipe** and connect the vacuum to a green ring at the end of the row, and a
   pink ring to the vat. Then fill the vat!
5. Press **1** for the scanner and look at a machine to read it. Hold **Q** to edit:
   click its note, then click or drag on the steps. Let go of Q when you're done.

The **A** button flips between the machine's two patterns, and "Change in 4 Bars" says
how long the one on screen plays. **C** and **V** copy one machine's settings to another.

Hold **Tab** for the inventory, and drag items to move them. An empty hotbar slot means
bare hands. Icons are in `assets/icons/`, and you can replace them.

Hold **Ctrl** to snap to the grid, press **R** to turn, and **X** to remove. All the
keys are listed on screen (**F1** hides them).

### Changing the sounds

Put a `.sf2` or `.wav` file in `assets/sounds/`, edit one line of
`assets/sounds/sound_map.cfg`, and press **P** in the game. The file explains itself.

To give any sound some variety, add numbered files next to it, such as `vat_squish1.wav`
and `vat_squish2.wav`. The game picks one at random each time.

### Audio timing test

Open `tests/timing/timing_test.tscn` and press **F6**. It takes about a minute, makes a
lot of beeps and harp notes, and adds a row to a table after each case. The table is also
saved as `timing-results.txt` in this folder. Every `mixer` row should say **ok**. The
`godot` rows are expected to say **OVER 5 ms**: they show why we made our own mixer.

### Automated tests

From a terminal, run the import once first:

```bash
godot --headless --path . --import
```

```bash
godot --headless --path . -s res://tests/unit/run_tests.gd
```

This one opens a window and plays the game by itself:

```bash
godot --path . res://tests/play/play_test.tscn
```

In the same folder, `music_test.tscn` builds a small factory and plays a tune, and
`vat_test.tscn` fills the vat.

## Changing the sky

Put any of these in `assets/sky/`. Each one is optional, and the templates show what goes where.

| File | Shape | What it is |
|---|---|---|
| `sky.png` | Twice as wide as tall | Everything around you, with the left and right edges meeting |
| `sky_top.png` | Square | The sky straight overhead, which is hard to paint in `sky.png` |
| `sun.png` | Square, see-through background | The sun |
| `clouds.png` | Twice as wide as tall, see-through background | Clouds that drift |

The sun's place, colours, brightness and cloud speed are in `data/sky.cfg`. Press **P** in
the game to see changes.

## Where things are

| Folder | What's in it |
|---|---|
| `data/` | Numbers to tune, such as the tempo |
| `sim/` | Game rules, with no graphics or sound code |
| `game/` | What you see and control: player, building, drawing, screen |
| `net/` | Sends players' actions to the host |
| `audio/` | Schedules notes and plays them |
| `native/`, `bin/` | The C++ add-on: its source, and the built files for Linux and Windows |
| `assets/textures/` | One `albedo.png` per model. Replace it to change the look |
| `assets/sky/` | Your sky, sun and clouds, with templates to paint on |
| `tools/models/` | Makes the placeholder models with Blender |
| `assets/sounds/` | The placeholder soundfont and its licence |
| `tests/` | Automated tests and the timing test |
| `docs/audio-timing.md` | How the audio works, and the measurements |

You only need `tools/build_native.sh` if you change something in `native/`.
