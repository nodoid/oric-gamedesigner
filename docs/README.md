# Three games made with the Oric Game Designer

This folder documents how to build three complete games with the designer that
runs on the Oric itself, and how to get them onto tape, disk and Oricutron.

| Game | Type | What it is | Screenshot |
| --- | --- | --- | --- |
| **Maze** | `MAZE` | Top-down maze, pickups, four ghosts, exit | ![maze](images/game-maze.png) |
| **Run and jump** | `RUN AND JUMP` | Side-view platformer, two screens wide, scrolling | ![run](images/game-run.png) |
| **Invade** | `INVADE` | 5x3 invader formation, bullets, waves | ![invaders](images/game-invaders.png) |

All three are built from the designer's own data: the tiles, the 32x15 map, the
3x3 sprites and the three-channel sound are the same structures the editors
write, and the game engines are part of the same 6502 program. Nothing is
generated on a PC.

## Build and run

```sh
bash tools/build-designer.sh
```

The build writes, in `build/designer/`:

| File | Contents |
| --- | --- |
| `designer.tap` | the designer, boots to the menu |
| `designer.dsk` | auto-booting Microdisc disk with the designer |
| `script.tap` | boots straight into the script editor (for documentation) |
| `script-inv.tap` | the same editor, with the invade sample's program loaded |
| `maze.tap` | boots straight into the maze game |
| `run.tap` | boots straight into the run and jump game |
| `invade.tap` | boots straight into the invade game |
| `autotest.tap` | boots into the scripted self test and shows `PASS` or `FAIL` |
| `disktest.dsk` | the self test plus a `DISK SAVE` → `DISK LOAD` round trip; run it with `-k microdisc` |
| `savedisk.dsk` | boots straight to the `DISK SAVE` screen (demo 6); `-k microdisc` |
| `loaddisk.dsk` | saves and then boots to the `DISK LOAD` screen (demo 7); `-k microdisc` |

Run a game in Oricutron:

```sh
/Applications/Oricutron/oricutron -m atmos -t build/designer/maze.tap
/Applications/Oricutron/oricutron -m atmos -t build/designer/run.tap
/Applications/Oricutron/oricutron -m atmos -t build/designer/invade.tap
```

Tape images load at real tape speed, so give Oricutron about a minute before the
game appears. The disk version boots in a couple of seconds:

```sh
/Applications/Oricutron/oricutron -m atmos -k microdisc -d build/designer/designer.dsk
```

On real hardware, play the `.tap` into the cassette input and `CLOAD""`, or
write the `.dsk` to a 3" disk.

## The designer menu

![menu](images/designer-menu.png)

| Key | Action |
| --- | --- |
| `1` | sprite editor (3x3 cells, 8 sprites) |
| `2` | tile editor (8x8 pixels, 14 tiles) |
| `3` | map editor (32x15 cells) |
| `4` | sound editor (3 channels x 16 steps) |
| `5` | play-test the current game type |
| `6` | save the design to tape |
| `7` | save a self-starting game tape |
| `8` | load a design from tape |
| `9` | save the design to disk |
| `0` | load the design from disk |
| `G` | cycle the game type (MAZE / RUN AND JUMP / INVADE) |
| `T` | load the built-in sample design for the current type |
| `S` | script editor: the rules, in pseudocode |

`G` and `T` are the two keys that turn the designer into a game maker: `G`
chooses which engine the play-test and the exported tape use, `T` fills the
tiles, map, sprites and sound with a ready-made design you can edit.

## The rules are a script

![script editor](images/script-editor.png)

`S` opens the script editor. The text on screen is the whole ruleset of the
game: one statement per line, up to 20 lines of 32 characters, typed on the Oric
keyboard. `ESC` compiles it — the values at the bottom of the screen change as
the text compiles — and a second `ESC` goes back to the menu. The editor starts
with a working 20-line program (the last five demonstrate `LEVEL`, `REPEAT` and
`END`), so a design already has rules before you touch them. The menu is the
tape's title card, and it prints the rules the text currently compiles to, or
`SCRIPT BAD LINE n` underneath when it does not compile.

The invade sample replaces those last five lines with the newer statements, which
is what `script-inv.tap` boots:

![the invade sample's program](images/script-inv.png)

| Statement | What it controls | Default |
| --- | --- | --- |
| `LIVES 3` | lives per game | 3 |
| `LEVELS 3` | maps the game chains through before looping (1-3) | 3 |
| `SPEED 4` | enemy speed, 1 (slow) to 8 (fast) | 4 |
| `DIRS 0` | enemies: 0 walk across, 1 across and down, 2 chase the player | 0 |
| `JUMP 3` | jump height in cells | 3 |
| `WALL 3` | first tile number that is solid | 3 |
| `PICK 1` | tile number that scores and disappears | 1 |
| `GOAL 2` | tile number that finishes the level | 2 |
| `RES 0 0` | play area in cells (`0 0` = the engine's own view) | 0 0 |
| `COLLIDE 0` | extra hit radius in cells, 0 = the exact cell | 0 |
| `SCROLL 3 8` | axes the camera follows (1 x, 2 y, 3 both) and cells per frame | 3 8 |
| `PARALLAX 1 0 1` | backdrop layer 1-3, direction (0 still, 1 right, 2 left) and speed | 1 0 1 |
| `ON PICK SCORE 1` | what an event pays or costs (an amount may be a counter's value) | see below |
| `ON PICK ADD RAGE 1` | change a run-time counter | - |
| `VAR HOP 2` | a name that stands for a number | - |
| `REPEAT 3` … `END` | compile the block 1-10 times | - |
| `LEVEL 3 SPEED 2` | `LIVES`, `SPEED`, `DIRS`, `JUMP`, `WALL`, `PICK`, `GOAL`, `COLLIDE`, `RES`, `SCROLL` or `SPAWN` for one level only | - |
| `START 3 3` | the cell the player begins each level on | engine's own |
| `SPAWN 20 5` | an extra enemy at that map cell, up to three per level (plain = every level) | - |
| `COUNTER RAGE 0` | a number the game changes while it runs, up to three | - |
| `AT RAGE 5` | flash `RAGE:nnn` across row 21 whenever the counter changes once it is at 5 | - |
| `ORDER 1 2 3` | which of the three maps each level plays | 1 2 3 |

The events are `HIT` (touched an enemy), `PICK` (took the pickup tile), `KILL`
(shot an invader) and `CLEAR` (finished a wave or level). Each rule names a
number to change, `LIVES` or `SCORE`, and a signed amount: `ON HIT LIVES -1` is
the default, together with `ON PICK SCORE 1` and `ON KILL SCORE 10`. Up to ten
rules are kept.

A number may also be a sum, written as `JUMP HOP+1` or `ON CLEAR SCORE 10+5`:
the compiler adds the terms while it reads the line, and a `+` or `-` with
nothing after it is a syntax error. `START x y` places the player and up to
three `SPAWN x y` lines per level add enemies on the map (a `LEVEL n SPAWN` one
belongs to that level alone); the maze moves them like its own
ghosts, the run game draws them patrolling the row they were given, and the
invade game draws them as extra targets that hold their cell until you fire and
then step with the formation, so a wave lasts until they are gone too.

`COUNTER name n` defines a number the game itself changes: `ON PICK ADD RAGE 1`
raises it and `ON KILL SCORE RAGE` pays whatever it holds, which turns a pickup
streak into a score multiplier. Each counter is drawn on the playfield as
`NAME:nnn` while you play, two rows apart, so the effect of a rule is visible:

![counters on the playfield](images/counters-hud.png)

That is the shipped invade sample: its program ends with `COUNTER HITS 0`,
`ON KILL ADD HITS 1`, `AT HITS 1` and `SPAWN 27 8`, and that tape fires a shot
every half second on its own, so the sample plays itself once loaded. The counter
stands at 3 after three kills, and the lone invader on the right is the `SPAWN`
target, which joined the formation's march when the first shot went off.

`AT <counter> <n>` is the threshold: from the moment that counter reaches `n`,
every change to it flashes `NAME:nnn` across row 21 for about a second. A flash
that is still on screen is never restarted, so a counter that moves quickly
flashes at most about once a second, and the sample above re-flashes on every
kill until the game ends.

![the threshold message](images/at-flash.png)

The same run a moment earlier: `HITS` has just reached 1, so the flash sits under
the playfield while the HUD above keeps showing the live value. `ORDER a b c`
chooses which of the three maps levels 1, 2 and 3 play, and a level that names
`LIVES` (`LEVEL 2 LIVES 5`) starts with that many lives, so a later map can hand
lives back.

What `RES`, `COLLIDE`, `SCROLL` and `PARALLAX` do on screen:

- **`RES w h`** sets how much of the map the play area shows. The maze's view is
  24×11 and the run's 16×11; `RES 16 9` gives a small window, `RES 30 14` a big
  one (widths above 32 for the maze or 18 for the run are clamped, as are
  heights above 15 and anything under 8×5).
- **`COLLIDE n`** widens the maze ghosts' hit test by `n` cells in each
  direction, so `COLLIDE 1` is a forgiving hit box and `COLLIDE 0` the exact
  cell.
- **`SCROLL axes speed`** chooses which axes the camera follows and how far it
  may jump per frame. `SCROLL 0 0` freezes the camera, `SCROLL 1 8` scrolls
  sideways only and tracks the player immediately, `SCROLL 3 1` follows both
  axes one cell at a time.
- **`PARALLAX layer dir speed`** fills screen rows 3-5 from map rows 1-3, as
  three independent bands moving by `speed` cells per frame in `dir`. The run
  engine draws them under the level and skips air tiles, so you see the bands
  through the gaps in a platform course and behind the player; each layer can
  move the other way for depth (`PARALLAX 1 2 1` / `PARALLAX 3 1 3`).

## How each game is put together

The full walk-through is in [authoring-guide.md](authoring-guide.md). In short:

1. Boot the designer, press `G` until the type you want is shown.
2. Press `T` to load the sample design for that type.
3. Edit the sprites (`1`), tiles (`2`), map (`3`) and sound (`4`).
4. Press `5` to play-test, `ESC` to come back.
5. Press `7` to write a game tape, or `9` to save to disk.

Each game type carries **three maps**, and each engine plays them in turn: finish
the level and the next map loads, with a short `LEVEL n` card in between. After
the third the games loop back to the first. The map editor's `L` key picks which
of the three you are drawing. `S` edits the rules that turn those maps into a
game — the statements above, from the number of lives to the camera.

The tile numbers mean different things in each engine, and that is what decides
how a map plays:

| Tile | Maze | Run and jump | Invade |
| --- | --- | --- | --- |
| `0` | floor | air | air |
| `1` | pickup (+1 point, removed) | air | air |
| `2` | exit (finishes the level) | goal (finishes the level) | air |
| `3` and up | wall | solid ground/platform | solid |

## Controls in the games

| Game | Keys |
| --- | --- |
| Maze | arrows move one cell, `ESC` back to the designer |
| Run and jump | left/right run, `UP` or `SPACE` jump, `ESC` back |
| Invade | left/right move, `SPACE` fire, `ESC` back |

## What the engines do and do not do

The design data is yours (tiles, map, sprites, sound) and now the main rules are
too: lives, levels, enemy speed and direction, jump height, which tiles are
solid, pickups and goals, the size and scrolling of the view, the hit radius,
parallax bands and what each event scores or costs — all of them come from the
script. What is still fixed is the shape of each engine: the maze has four
ghosts, the invade game a 5×3 formation, and the run game one runner.

## Sound

The engines have four short AY sound effects on channel A, played without
stopping the game (`sfx_play` starts one, `sfx_tick` silences it when its frame
count runs out):

| Effect | Where | Length |
| --- | --- | --- |
| pickup | maze, collecting a `1` tile | 5 frames |
| jump | run and jump, take-off | 7 frames |
| fire | invade, `SPACE` | 4 frames |
| boom | life lost, ghost hit, wave cleared | 12 frames, noise |

The three-channel pattern from the sound editor is still auditionable with `P`
in the editor; the games use the effects above rather than the pattern.

## Verifying gameplay without a keyboard

Oricutron cannot be driven by synthetic keystrokes, so the repository carries a
self-test build instead: `autotest.tap` (`-D AUTOTEST=1`) replaces the keyboard
scan with a scripted byte stream and the 50 Hz frame wait with a counter, plays
fixed sequences through the real engines, and compares the results. It prints
`SELF TEST` / `PASS`, or `FAIL n` with the state that failed.

![self test](images/autotest.png)

`disktest.dsk` runs the same checks and then the disk round trip, so a pass looks
the same on screen:

![the disk test](images/disktest.png)

| # | What it checks |
| --- | --- |
| 1 | maze: moving right, two pickups scored, the exit advances the level |
| 2 | level progression: level 2's map is loaded and the player is back at the start |
| 3 | run and jump: jumping and landing back on the ground |
| 4 | run and jump: the goal tile advances the level |
| 5 | invade: firing creates a live bullet |
| 6 | invade: a bullet hits an invader and scores |
| 7 | the parser reads every keyword, including `RES`, `COLLIDE`, `SCROLL`, `PARALLAX` |
| 8 | `ON HIT LIVES -2` actually takes two lives |
| 9 | `LEVELS 2` wraps the level progression after two maps |
| 10 | `COLLIDE 1` makes a ghost one cell away count as a hit |
| 11-12 | `RES` sets the view: 16×11 by default, and the values you ask for |
| 13-14 | `SCROLL` moves the camera towards the player |
| 15-17 | the run view draws the course's ground row and its tiles |
| 18-20 | the sample designs' tiles land in the character set (tile 3 solid) |
| 21-25 | `LEVEL n` rules apply from that level on, and other levels keep the base rules |
| 26-29 | `VAR` names stand in for numbers, including inside an `ON` rule |
| 30-32 | `REPEAT 3` … `END` compiles three rules that pay 12 instead of 4 |
| 33-34 | `REPEAT` without `END`, and `LEVEL n PARALLAX`, are reported as errors |
| 35-36 | the title card prints the compiled `SPEED` |
| 37-38 | a number written as a sum reaches both a rule and an `ON` amount (`HOP+1` is 4, `2+3` is 5) |
| 39 | a sign with nothing after it is reported as an error |
| 40-42 | `LEVEL n` sets the solid tile, the view size and the scroll for that level, and the other levels keep the base rules |
| 43 | a fourth `SPAWN` is refused |
| 44-45 | `START 7 9` puts the player there, and two `SPAWN` lines add two enemies to the four built-in ones |
| 46 | a spawned enemy hits the player, who returns to the `START` cell |
| 47 | the title card counts the spawns |
| 48 | `COUNTER RAGE 2`, `ON PICK ADD RAGE 1` and `ON KILL SCORE RAGE` pay 3, not 2 |
| 49 | `ADD` naming a counter that does not exist is an error |
| 50 | `ORDER 3 1 2` makes level 1 load map 3 and level 2 load map 1 |
| 51 | `ORDER 0 1 2` is rejected |
| 52 | `LEVEL 2 LIVES 5` resets the count only when level 2 starts |
| 53 | a `SPAWN` invader is alive and counted in the invade wave |
| 54 | a bullet shoots that invader and scores |
| 55 | a `COUNTER` is drawn on the playfield as `NAME:nnn` |
| 56 | with no `COUNTER` line, nothing is drawn in that space |
| 57 | a `SPAWN` target holds its cell until the player fires |
| 58 | after a shot it steps with the formation |
| 59 | `AT` flashes at its threshold, nothing below it, stays armed and flashes again on a later crossing without restarting the one on screen |
| 60 | `AT` naming a counter that was never declared is an error |
| 61 | `LEVEL 2 SPAWN` gives one level an extra enemy the others do not get |
| 62 | a plain `SPAWN` reaches all three levels' lists |
| 63 | the script text and the newer tables sit inside the bytes a save copies |
| 64 | the length and signature a save writes into a header are the ones this build actually needs, so a hand-typed number cannot drift |
| 65 | `disktest.dsk` only, with a controller: `DISK SAVE` then `DISK LOAD` returns the text, the `AT` threshold, both level 3 spawn cells, the stamped sprite, tile and map bytes and the image checksum, and a second save takes the other slot and loads back the same |
| 66 | `disktest.dsk` only: a whole sector of junk over the live copy makes the load fall back to the copy the save replaced (and say so), and with the older copy damaged too it is refused — each sector's checksum is compared before its bytes are used |
| 67 | `disktest.dsk` only: with junk over both header sectors the design is still recovered from its slot, and a slot that does not begin with this program is refused |

## Files

- [authoring-guide.md](authoring-guide.md) - step by step: designing, testing
  and exporting each of the three games.
- [technical-notes.md](technical-notes.md) - memory map, character set layout,
  tape and disk formats, how the demo tapes and the self test are built.
