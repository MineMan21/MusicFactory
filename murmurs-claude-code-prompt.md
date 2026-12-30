# Murmurs (working title): Claude Code prompt

You are building a first-person 3D factory game, like Satisfactory, where the factory makes music instead of parts. The machines are giant mechanical instruments in the spirit of Animusic. Design original machines; do not copy specific Animusic ones. The art looks like bright pastel crayon drawings.

It is designed by two siblings, Xander and Zadok. Xander is on Bazzite Linux and Zadok is on Windows, so it must run on both.

**How to use this document**

- Part 1 is the full design. Use it to choose an architecture that won't need rewriting later.
- Part 2 is the first build. **Build only Part 2.**
- Part 3 lists defaults for undecided questions. Keep them easy to change.
- Start by reading everything, then show a short plan and the project structure. Wait for approval before writing code.
- Work one milestone at a time. After each, say how to run it and what to check, then stop for playtesting.

---

# Part 1: Full design

## 1.1 Core loop

1. Find a **Murmur nest** in the world.
2. Put a **vacuum** on it to collect grey Murmurs.
3. Send them through **clear pipes** to **instrument machines**.
4. Set each machine's notes and sequence. It uses Murmurs to play them, on the beat.
5. Used Murmurs turn colorful and happy, and leave through an exit pipe.
6. Collect colorful Murmurs in **the vat** until it reaches its goal.
7. The vat squishes them all into teriyaki sauce and ships it off world.
8. A bigger goal appears.

## 1.2 Murmurs

- Small, round, fuzzy, living creatures. "Murmur" is a temporary name, so keep it in one place in the code.
- They start in different shades of grey. The shade is only for looks.
- They act like **power** in other factory games: machines consume them to run. They do **not** decide which note plays.
- After making a sound they become colorful and lively. A colorful Murmur can never power an instrument again.
- Their own sounds (squeaks, toots, giggles) are quiet and only heard up close.

## 1.3 The surprise

The player must **not** know what the vat does until it happens the first time.

- Colorful Murmurs should look delighted to arrive, and party inside the vat.
- The goal reads only "Fill the vat: 0 / X Murmurs".
- Before the first squish, no player-facing text, icon, tooltip, machine name or menu may mention sauce, squishing or recycling.
- When the goal is reached, the vat squishes them all at once and ships the sauce. The tone is absurd and cartoonish: no blood, gore or suffering.
- Track the reveal as a saved flag, so UI text can change afterward.

## 1.4 World metronome

- One master clock times every machine and sequencer. No machine keeps its own time.
- New or edited sequences take effect at the next bar.
- The clock keeps a running world bar count. Every machine works out its position from that count, never from when it was built.
- Murmur travel **never** affects rhythm. Pipes only provide supply. Each machine has a small hopper, and the sequencer takes Murmurs from it.
- Machines start each animation early enough that the visible hit lands on the beat.
- Murmurs and machines bob to the beat when idle.
- Show rates as **Murmurs per bar** everywhere.

## 1.5 Instrument machines

**One machine plays one note.** Each machine is a single string, bar or horn, and only sounds when its sequence says so, like one person in a handbell choir. For more notes, the player builds more machines side by side and sets each one's note and sequence. Expect large rows of machines.

- Each machine has one **note** and one **single-line sequence**, edited with the scanner (section 1.6).
- A small display on the machine shows how many Murmurs it needs **per bar**. Because bars can differ, show the average over the machine's full cycle and its busiest bar, such as "6 per bar, peak 12".
- If the hopper is empty when a note is due, that note is skipped. The rest of the song continues.
- If the exit pipe is blocked, the machine stops until it clears, and visibly shows why.
- Instruments can be heard from far away.

**Sequences and patterns.**

- A sequence is **4 bars** long: 64 sixteenth-note steps in one line, with clear dividers between bars. Store the length as data, since upgrades are undecided.
- Each machine has two patterns, **A** and **B**. B starts empty.
- Each pattern has **its own** number of bars to play before switching to the other one. The default is 4. With A at 8 and B at 4, the machine plays A for 8 bars, B for 4, then returns to A, and repeats. Whole bars only.
- A pattern set to 8 bars loops its 4-bar sequence twice. One set to 2 bars plays only its first half.
- A pattern always starts from its first step when it's switched to.
- Position comes from the world bar count, so machines with the same settings always switch together, whenever they were built.
- Store patterns as a list, so more than two are possible later.

**Building and snapping.**

- Holding **Ctrl** while placing snaps to a **world grid**, so machines line up directly next to each other.
- Without Ctrl, placement is free. Spaghetti is a valid lifestyle.
- Machines side by side on the grid link up and share one supply line and one exit line. A whole row needs only one pipe in and one pipe out.
- Machines placed freely need their own pipes.
- Model every instrument to fit the grid, with its connection points in the same place on each side.

**Octave variants.** Each pitched instrument comes in 2 to 4 variants. The variant sets the octave, and the player picks one of 12 notes within it. Octaves start on A, and alto C is middle C (C4):

| Variant | Range | Its C |
|---|---|---|
| Soprano | A4 to G#5 | C5 |
| Alto | A3 to G#4 | C4 (middle C) |
| Tenor | A2 to G#3 | C3 |
| Bass | A1 to G#2 | C2 |

Keep the range in data, because the starting note may change.

**Percussion** has no pitch. Each hit (kick, snare, hi-hat and so on) is its own machine, with 2 to 3 sound variations to choose from.

| Machine | How it uses a Murmur |
|---|---|
| Strings | Shoots it from a tube to pluck the string |
| Brass | Squeezes it, and air comes out of its butt |
| Drums | It belly flops onto the drumhead |
| Xylophone | It bonks headfirst off a bar |
| Choir (later) | It gets tickled and sings |

Brass can hold notes, so sequence data must support note **length** as well as on/off. Brass should sound like real brass, plus a quiet toot from the Murmur that is only heard up close.

## 1.6 The scanner

A physical **vibraslap** the player holds, with a rattle when it's used. It sits in the hotbar and only works while in hand. It is the player's main way to read and edit machines, so it must be fast and pleasant.

- **Look:** with the scanner in hand, looking at a machine shows its note, sequence, input and output. No button press is needed.
- **Hold Q:** the view almost locks in place and the mouse cursor appears, so the player can edit the sequence or note directly. Releasing Q returns to normal control at once.
- **Pattern button:** a small square icon beside the sequence shows **A**. Clicking it flips it to **B** and shows B's own sequence, which is empty at first. A is kept, and clicking again flips back.
- **Under the icon:** "Change in __ Bars", starting at 4 and editable. It belongs to the pattern on screen.
- The panel shows a moving playhead, and marks which pattern is *playing* separately from which one is being *viewed*.
- It also reads vacuums, pipes, junctions and the vat (while obeying section 1.3).
- **Later upgrade:** link a whole set of instruments and open them as one multi-track sequence, like a DAW, with one row per machine.

Build the sequencer panel so it can show **one or many** rows from the start, and let machines belong to a named group in the saved data. The DAW view is then an extension, not a rewrite.

**Hotbar and inventory.** The player has a hotbar for held items such as the scanner, and an inventory for everything else, including carried Murmurs and food.

## 1.7 Vacuums and pipes

- Vacuums collect Murmurs from nests. Each displays how many it is **importing** and **exporting** per bar.
- Pipes are clear, so the Murmurs inside are always visible.
- Pipe tiers have different maximum capacities, to be upgraded later.
- Pipes can be split and joined with junctions.
- Full pipes back up. Nothing is silently deleted.

## 1.8 Nests, breeding and farming

- Nests are **finite**.
- **Breeding grounds** store grey Murmurs and breed more. They need food and water.
- The player can set a reserve, so the breeding grounds only export Murmurs above that number.
- Unfed Murmurs get sleepy. They stop breeding and doze off, but never die.
- **Light farming:** plant and harvest natural foods such as alien corn and alien carrots.
- Raw food can be fed to Murmurs directly.
- A **pellet maker** turns raw food into pellets, for automated, large-scale breeding.

**Never stuck.** The tutorial has the player grab a few Murmurs by hand and tells them to keep them safe for later. If they don't, a fallback applies:

- Trigger it only when every known nest is dry **and** there are too few usable grey Murmurs left to start or restart a breeding ground. Count the whole world: carried, in pipes, in hoppers, in breeding grounds and held by any player.
- Then 2 to 4 Murmurs slowly respawn in a nest.
- Vacuums ignore these Murmurs, so a leftover vacuum can't eat them. They must be grabbed by hand.
- It stops as soon as the player has enough again. The host runs this check.

## 1.9 Co-op

- Co-op is planned from day one. The host is in charge of the game state.
- Every player action that changes the world is a request to the host, including in single player. Single player is simply a host with no guests.
- Each player's game plays audio from its own local clock, lined up to the host's bar and beat. Never trigger notes from network messages as they arrive.
- Do not send every Murmur's position over the network. Send machine and pipe state, and let each game draw the Murmurs.
- Support 2 players fully and aim for 4. Never hard-code a player count of 2.
- Players must be able to edit different machines at once. A sequencer open for one player shows as in use to the others.

## 1.10 Crayon art pipeline

Xander will draw the textures in crayon, scan them, and replace the placeholders. This must be easy.

- Every model has a clean UV unwrap with **no overlapping islands**, sensible padding and few seams.
- Each model has its own albedo PNG at a predictable path, such as `assets/textures/<model_id>/albedo.png`. Replacing that file is all it takes to change the look.
- Keep unwraps stable. Once a model is listed in `assets/locked_uvs.txt`, never change its UVs without asking.
- Generate a **printable template** for each model: US Letter, 300 DPI, UV outlines with parts labeled, and corner markers that identify the model.
- Provide a script that takes a scan, finds the markers, straightens and crops it, and saves it to the right path.
- Murmurs use one light grey fuzzy texture that the game tints for grey shades and for colors.
- Use simple, flat lighting that keeps crayon grain visible. Avoid shiny or realistic materials.
- Clear pipes should read as crayon outlines and highlights with see-through middles.

## 1.11 Sounds and soundfonts

Xander and Zadok will supply their own soundfonts and may change them at any time. Swapping sounds must be **plug and play**, with no code changes.

- Support **SF2** soundfonts and plain **WAV** samples, so home recordings work too. Support SF3 if it's cheap to add.
- Everything lives in one folder, such as `assets/sounds/`. A single readable **sound map** file says which soundfont and preset, or which WAV files, each machine uses.
- Entries cover each instrument and octave variant, and each percussion machine with its 2 to 3 variations.
- To change a sound: drop in the file, edit one line of the map, and reload. Provide a debug key that reloads sounds while the game runs.
- Provide a small tool that lists the presets inside a soundfont, so the right one is easy to find.
- If a soundfont lacks a note, use the nearest one, shifted in pitch. If a file is missing or broken, play a placeholder and log a clear message. Never crash.
- Respect sustain loops, so held brass notes work.
- Even out loudness between sounds, with a volume setting for each entry in the map.
- Machines ask for "this instrument, this note, this beat" and never refer to a sound file directly.
- In co-op, compare sound maps when a player joins and warn if they differ. The game must still work.

Godot may not play soundfonts by itself. Check the current options, then recommend either converting soundfonts to samples on import or using a synth library while the game runs. Prefer whichever best protects the timing target in Milestone 1, and make sure it works on Linux and Windows.

## 1.12 Later, not now

An item or building that changes the world tempo. The linked, multi-track scanner upgrade. The tutorial. Also long-term progression, upgrades and unlocks, more instruments, a large world, and sauce as a currency.

---

# Part 2: First build

**Goal:** prove that one small loop is fun to watch and listen to.

> Nest → vacuum → pipe → row of string machines → exit pipe → vat → squish → bigger goal

## Technology

- Latest stable **Godot 4**, using GDScript. Check the current docs instead of relying on memory for audio, multiplayer and MultiMesh.
- Keep the simulation (clock, pipes, machines, counts) separate from visuals, so it can be tested without graphics.
- Draw Murmurs with MultiMesh. Move them along pipe curves with math, **not** physics bodies.
- Put tunable numbers (tempo, capacities, goals, nest sizes) in data files, not in scripts.
- Make placeholder models with scripted Blender, exported as `.glb`. If Blender isn't available, ask before choosing another way.

## Milestone 1: Metronome and audio test

This is the biggest technical risk, so do it first.

- Build the master clock from audio time, not from frame time.
- Play several notes meant to be simultaneous, plus a steady 16th-note pattern at 120 BPM. Record the output and **measure** the timing.
- Target: notes land within 5 ms of where they should, including when the frame rate drops.
- Choose the soundfont approach (section 1.11) now, since it affects how audio is mixed. Run the timing test with a real soundfont note as well as a beep.
- If Godot's normal audio players can't manage that, propose a custom mixer and explain the tradeoffs before building it.
- Report the measured numbers.

## Milestone 2: The playable loop

- First-person movement and interaction on a small, flat test map.
- Build mode with a ghost preview, free placement, Ctrl to snap to the world grid, and removal. Building is free for now.
- One nest with a limited number of Murmurs, plus a debug key to refill it.
- A vacuum with import and export displays.
- Clear pipes with a maximum capacity, and one junction that can split or join.
- A one-note **alto string machine**, with a choice of 12 notes, a 4-bar sequence, and A/B patterns. Add bass as a second variant to prove that variants work.
- The sound map, soundfont and WAV loading, the preset lister, and the reload key. Use a freely licensed placeholder soundfont and record its license.
- The basic **scanner**: look to read, hold Q to edit, one machine at a time, with the pattern button and "Change in __ Bars".
- A simple hotbar with the scanner and a build tool, plus a count of carried Murmurs. The full inventory comes later.
- Side-by-side machines that link up and share supply and exit lines (section 1.5).
- The nest respawn fallback from section 1.8, using a placeholder breeding minimum of 2.
- The Murmurs-per-bar display, a hopper, skipped notes when empty, and stopping when the exit is blocked.
- Murmurs shoot from a tube, pluck the string **on the beat**, and burst into color.

## Milestone 3: The vat

- Murmurs party inside the vat while it fills, with a visible counter.
- On reaching the goal: squish, bottle, launch, then a bigger goal.
- Follow every rule in section 1.3.

## Milestone 4: Co-op and saving

- Two players by direct IP or local network. Provide a one-command way to launch 2 to 4 copies on one computer for testing.
- Use the same saved-state format for save files and for sending the world to a joining player.
- Also run a 4-player check with 4 local copies, some moving and editing automatically, since only two people are available to test.
- Test joining mid-song. The guest should fall in time with the beat.
- Provide Linux and Windows builds.

Host requests and separate simulation state are used from Milestone 2 onward. This milestone connects and tests them; it should not require a rewrite.

## Milestone 5: Prove the art pipeline

- Make templates for the Murmur and the string machine.
- Test the scan script with a simulated scan: rotated, slightly skewed, unevenly lit.
- Write a short guide: print, draw, scan, run the script, see it in game.

## Not in the first build

Brass and other instruments, soprano and tenor variants, the linked scanner view, the full inventory, tempo changes, the tutorial, breeding, food, water, farming, pellets, pipe upgrades, power, enemies, generated terrain, and unlocks. Do not build these early, but don't make choices that block them.

## Done when

- A new player can build the whole loop and hear a tune they wrote on at least 5 one-note machines.
- Machines built at different times, with the same pattern settings, switch from A to B on the same beat.
- Changing a note or step with the scanner takes a couple of seconds, without opening a separate menu.
- Starving a machine makes notes go missing without disturbing the rhythm.
- Two players can build and listen together in time.
- Swapping one PNG changes a model's look with no other steps.
- Dropping in a different soundfont and editing one line changes an instrument's sound, with no code changes.
- 50 machines and 500 visible Murmurs run at 60 FPS or better on an RX 7700S laptop GPU at 1080p.
- Automated tests cover the clock, pattern switching (including A at 8 bars and B at 4), sound map loading with missing files, pipe capacity, Murmur counts (none lost or duplicated), the nest fallback and saving.

---

# Part 3: Defaults for open questions

These are **suggestions, not final decisions**. Mark them clearly in the code or data files.

| Question | Default |
|---|---|
| Copying settings | The scanner can copy one machine's note and sequence to another |
| Empty pattern B | B is off until it has a note, so peeking at it never silences a machine. A small on/off switch lets the player use an empty B as a deliberate rest. |
| Hopper size | 32 Murmurs, enough to ride out busy bars. Tune by playtesting. |
| Note names | Sharps only (A, A#, B, C...), with an optional "friendly scale" helper |
| Cost per note | 1 Murmur per hit. Held notes cost 1 per beat. |
| Tempo | One world tempo, 120 BPM in 4/4, fixed in the first build |
| Moving food | Pellets can use pipes, but not mixed with Murmurs. Water has its own pipe. |
| World | Small handmade alien map |
| Threats | None |
