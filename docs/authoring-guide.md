# Authoring guide: three games with the designer

This is the step-by-step route from an empty designer to a playable tape for
each of the three game types. Everything happens on the Oric; the only PC step
is building the designer itself (`bash tools/build-designer.sh`).

## 0. Before you start

Boot the designer:

```sh
/Applications/Oricutron/oricutron -m atmos -t build/designer/designer.tap
```

or, from disk, `-m atmos -k microdisc -d build/designer/designer.dsk`.

The menu shows `G GAME TYPE: <name>`. `G` cycles the type, `T` loads the sample
design for the type currently shown. Loading a sample replaces the tiles, the
map, the two play sprites and the sound, so start from `T` and then edit.

The three types are:

| Type | Engine | Default view |
| --- | --- | --- |
| `MAZE` | top-down, one screen | 24x11 cells of the 32x15 map |
| `RUN AND JUMP` | side view, gravity, scrolling | 16x11 cells, two screens wide |
| `INVADE` | fixed arena, formation | full 40x28 text screen |

The view sizes are defaults: the script's `RES` and `SCROLL` statements resize
and move them (section 6).

## 1. Sprites (`1`)

The sprite editor edits one 3x3-cell sprite at a time (24x24 pixels). The
play-test installs **sprite 0 as the player** and **sprite 1 as the enemy**, so
those two are the ones that matter for a game.

| Key | Action |
| --- | --- |
| arrows | move the pixel cursor |
| `SPACE` | paint the pixel |
| `C` | clear the sprite |
| `N` | next sprite (0-7) |
| `ESC` | back to the menu |

The sample designs draw a round player and a ghost for the maze, a runner for
the platform game, and a ship plus an invader for the invade game. A sprite is
drawn as a 3x3 block of characters, so keep the important detail inside the
middle cell: the outer cells are what makes it look round.

## 2. Tiles (`2`)

Same pixel editor, but for the 14 tiles the map is built from. A tile is 8x8
pixels and is shown on screen as one character cell.

| Key | Action |
| --- | --- |
| arrows | move the pixel cursor |
| `SPACE` | paint the pixel |
| `C` | clear the tile |
| `ESC` | back to the menu |

Which tile number means what depends on the game type (see the table in
[README.md](README.md)). The samples use:

- **Maze**: `0` empty floor, `1` a small dot pickup, `2` a framed exit, `3` a
  solid wall block.
- **Run and jump**: `0` air, `2` the goal, `3` solid ground, `4` a platform top
  (solid), `5` a brick pattern (solid).
- **Invade**: only `0` is used; the arena is empty and the invaders are sprites.

## 3. Map (`3`)

The map is 32 cells wide and 15 high. The cursor starts at the top left.

| Key | Action |
| --- | --- |
| arrows | move the cursor |
| `SPACE` | paint the selected tile into the cell |
| `P` | select the next tile |
| `L` | switch between the three maps of this game type |
| `ESC` | back to the menu |

A game type has three maps, drawn one at a time: the `L` key cycles map 1, 2 and
3, and the header shows which one you are painting. Each engine plays them in
order — finish a level and the next map loads with a `LEVEL n` card between — and
loops back to map 1 after the third.

### Maze

Draw a wall border all the way round, then carve corridors. Put `1` pickups in
the corridors and one `2` exit somewhere far from the start. The player always
starts at cell (3,3), so keep that cell free. The sample is a perfect maze with
the exit at (29,13) and four ghosts at (10,3), (20,6), (6,10) and (26,12).

The ghosts walk on floor, pickups and the exit, and bounce off walls, so a
corridor one cell wide is enough for them to chase you. Reaching the exit ends
the level; pickups only add to the score.

### Run and jump

Build the level as a side view: leave rows 0-12 as air (`0`), make rows 13-14
solid (`3`) as the ground, and cut pits by painting `0` over the ground. Add
platforms with `3` or `4` a few rows above the ground.

The player starts at (1,12), standing on row 13. The sample has ground on rows
13-14 with pits at columns 16-17 and 25, platforms at rows 8, 10 and 11, and the
goal (`2`) at (31,12). Because the view is 16 cells wide by default, the level is two screens wide and
the camera scrolls as you run right — `RES` and `SCROLL` in the script change
both.

Falling off the bottom of the map costs a life; three lives unless the script
says otherwise, then game over.

### Invade

The map is not used by the invade engine beyond its size, so the sample is a
flat arena. The formation is 5 columns by 3 rows of sprite 1, starting at cell
(0,2), and the player (sprite 0) starts at (13,13). The formation steps sideways
every eight frames and drops a row each time it touches an edge; if it reaches
the player's row the game is over.

## 4. Sound (`4`)

Three channels of sixteen steps. Each step has a pitch, a volume and a noise
flag, which is enough for a title jingle, a pickup blip and an explosion.

| Key | Action |
| --- | --- |
| left / right | move along the 16 steps |
| up / down | raise or lower the pitch of the step |
| `SPACE` | switch the step on or off |
| `1` / `2` | volume down / up |
| `3` | toggle noise |
| `N` | next channel |
| `P` | play the channel |
| `ESC` | back to the menu |

The sample designs ship with a short three-channel jingle you can audition with
`P`. The game engines do not play the pattern: they have their own four short
effects on channel A (pickup, jump, fire, boom) that play over the game without
stopping it. Editing the pattern still matters for the design, and `P` in the
editor plays what is stored.

## 5. Play-test (`5`)

`5` starts the engine for the current game type with the current design. This is
the same code the exported tape runs, so what you see is what you get.

| Game | Keys |
| --- | --- |
| Maze | arrows move one cell at a time, pickups score, the exit ends the level |
| Run and jump | left/right run, `UP` or `SPACE` jump, the goal ends the level |
| Invade | left/right move, `SPACE` fires, clear the formation for the next wave |

`ESC` returns to the menu. Losing all your lives (as many as `LIVES` says) shows
`GAME OVER` and waits for a key.

Finish a level and the next of the three maps loads: `LEVEL 2`, then `LEVEL 3`,
then back to `LEVEL 1`. The score and lives carry over, so a run through all
three maps is one game.

## 6. Rules: the script (`S`)

Everything so far decides what the game *looks* like. The script decides how it
*behaves*, and it is edited on the Oric keyboard like the map: `S` on the menu
opens the editor, arrows move the cursor, `RETURN` starts a new line, `DEL`
erases, and `ESC` compiles.

| Key | Action |
| --- | --- |
| arrows | move the cursor |
| letters / digits / `-` | type at the cursor |
| `RETURN` | next line (20 lines of 32 characters) |
| `DEL` | erase the character to the left |
| `ESC` | compile; on an error the status line names the bad line, a second `ESC` leaves |

The editor starts with a complete, working program:

```
LIVES 3
LEVELS 3
SPEED 4
DIRS 0
JUMP 3
WALL 3
PICK 1
GOAL 2
COLLIDE 0
SCROLL 3 8
RES 0 0
PARALLAX 1 0 1
ON PICK SCORE 1
ON KILL SCORE 10
ON HIT LIVES -1
LEVEL 2 SPEED 2
LEVEL 3 DIRS 2
REPEAT 2
ON HIT SCORE 5
END
```

| Statement | Range | What it does |
| --- | --- | --- |
| `LIVES n` | 1-9 | lives per game, shown as `LIVES` in the play-test |
| `LEVELS n` | 1-3 | how many of the three maps a game plays before looping |
| `SPEED n` | 1-8 | how often enemies step (and how fast the invade waves fall) |
| `DIRS n` | 0-2 | 0: enemies walk across; 1: across, and down/up on alternate steps; 2: each enemy steps towards the player |
| `JUMP n` | 1-4 | the runner's hop height in cells |
| `WALL n` | 0-13 | the first tile number that blocks movement |
| `PICK n` | tile | the tile that scores and is erased (maze) |
| `GOAL n` | tile | the tile that finishes the level |
| `RES w h` | 0 or 8..32 x 0 or 5..15 | play area size in cells; `0 0` keeps the engine's own view |
| `COLLIDE n` | 0-4 | extra hit radius in cells around the player (maze) |
| `SCROLL axes speed` | axes 0-3, speed 1-8 | which axes the camera follows (1 = x, 2 = y, 3 = both) and the most cells it may pan in one frame |
| `PARALLAX layer dir speed` | layer 1-3, dir 0-2, speed 1-8 | a backdrop band on screen row layer+2, taken from map row layer-1, moved by dir (1 right, 2 left) |
| `ON <event> <LIVES\|SCORE> <±n>` | up to 10 rules | `HIT`, `PICK`, `KILL` or `CLEAR` change lives or score by a signed amount; the amount may also be the name of a `COUNTER` |
| `ON <event> ADD <name> <±n>` | up to 10 rules | add a signed amount to a run-time counter |
| `VAR name n` | name of 1-4 letters, up to 6 names | a name that stands in for the number `n` (may be negative) wherever a number goes |
| `REPEAT n` … `END` | n 1-10, no nesting | the lines between them are compiled `n` times, which is how a short program gets more than ten `ON` rules |
| `LEVEL n <statement>` | n 0-3 | `LIVES`, `SPEED`, `DIRS`, `JUMP`, `WALL`, `PICK`, `GOAL`, `COLLIDE`, `RES`, `SCROLL` or `SPAWN` for level `n` only; `LEVEL 0` puts the scope back on the base rules, and a level that names `LIVES` starts with that many |
| `START x y` | x 0-31, y 0-14 | the map cell the player begins each level on, and returns to after a hit |
| `SPAWN x y` | up to 3 per level | an extra enemy on that map cell; all three games draw it, it costs a life like any other, and in the invade game it holds its cell until you fire, then steps with the formation. A plain `SPAWN` appears on every level; `LEVEL n SPAWN x y` gives that level alone an extra enemy |
| `COUNTER name n` | name of 1-4 letters, up to 3 | a number the game changes while it runs; start it at `n` (may be negative), and its current value is drawn on the playfield as `NAME:nnn` while you play |
| `ORDER a b c` | each 1-3 | which of the three maps levels 1, 2 and 3 play; `ORDER 3 1 2` runs the maps backwards first |
| `AT <counter> n` | n -99..255 | when that counter is at or past `n` every time it changes, the game flashes `NAME:nnn` across row 21 for about a second; a flash still on screen is never restarted, so a busy counter flashes about once a second |

Anywhere a number goes you may also write a sum: `JUMP HOP+1`,
`ON CLEAR SCORE 10+5`, `LEVEL 3 RES 10+2 6`. The compiler works it out while it
reads the line and rejects a sign with nothing after it.

A `LEVEL n` line also scopes the lines after it, so the `SPAWN` that follows
`LEVEL 3` belongs to level 3 alone: write the plain `SPAWN` lines before any
`LEVEL` statement if every map should get them. The invade sample's program uses
this on purpose: `COUNTER HITS 0`, `ON KILL ADD HITS 1` and `AT HITS 1` make it
flash its own score line, and its tape fires by itself so you can watch.

Some recipes:

- **A hard game**: `LIVES 1`, `SPEED 8`, `DIRS 2`, `ON HIT LIVES -1`. The ghosts
  chase, so the maze becomes a chase game.
- **A long game**: `LEVELS 3` with `ON CLEAR SCORE 100`, and `LIVES 5`.
- **A small window**: `RES 12 9` with `SCROLL 1 1` gives a tight view that
  follows the player one cell at a time.
- **No scrolling**: `SCROLL 0 0` fixes the camera at the top left, which is what
  the maze used to do; with `RES 0 0` you get the classic 24x11 screen.
- **Depth**: `PARALLAX 1 2 1`, `PARALLAX 2 1 1`, `PARALLAX 3 2 2` in the run game
  puts three bands over the course moving in alternating directions; paint the
  top three map rows with your skyline tiles and leave the level's air as `0` so
  they show through.
- **Difficulty that climbs**: `DIRS 0` as the base, then `LEVEL 2 DIRS 1` and
  `LEVEL 3 DIRS 2`, plus `LEVEL 3 SPEED 2`; the ghosts walk on map 1, patrol on
  map 2 and chase on map 3, and the rest of the program still applies to all of
  them.
- **Named numbers**: `VAR FAST 2` then `LEVEL 3 SPEED FAST`, or `VAR BONUS 10`
  and `ON CLEAR SCORE BONUS`; a name can be reused and redefined anywhere in the
  program, and it works in every number position, including `ON` amounts.
- **A crowded maze**: `SPAWN 20 5` and `SPAWN 26 9` put two more patrollers on
  every map; `START 1 1` begins at the top-left corner instead of the middle.
- **Extra enemies that arrive late**: `SPAWN 20 5` on every map, then
  `LEVEL 3 SPAWN 26 9` so only the third map gets the second one — each level
  may carry three of its own, over and above the plain `SPAWN` lines.
- **A goal that announces itself**: `COUNTER GEMS 0`, `ON PICK ADD GEMS 1` and
  `AT GEMS 10`, so the tenth pickup flashes `GEMS:010` across the screen before
  the level ends.
- **A different map shape per level**: `WALL 3` as the base, `LEVEL 2 WALL 5`
  and `LEVEL 3 PICK 4` change what is solid and what scores on the later maps,
  and `LEVEL 2 RES 20 12` gives map 2 a wider view than map 1.
- **A score streak**: `COUNTER MULT 1`, `ON PICK ADD MULT 1` and
  `ON KILL SCORE MULT`; every pickup raises the multiplier and every kill pays
  it, so clearing a room in one go is worth more than picking it off.
- **Lives back on the easy map**: `LIVES 3`, `LEVEL 1 LIVES 5` and
  `ORDER 1 2 3`, so the first map always starts with five.
- **A harder second map**: `ORDER 1 3 2` plays map 3 second; add
  `LEVEL 2 SPEED 2` and the third map's speed applies to it.
- **Repeated rules**: `REPEAT 3` / `ON HIT SCORE -5` / `END` compiles the same
  rule three times, which is 15 points lost per hit; the block is expanded by the
  compiler, so those three rules each count against the ten `ON` slots.

`ESC` on a script that still has an error keeps you in the editor and reports the
line, so a typo cannot silently change the game. The values at the bottom of the
editor always show what the text currently compiles to.

## 7. Export

| Key | Action |
| --- | --- |
| `6` | save the design to tape (`CSAVE`) |
| `7` | save a **game tape**: the same image with the boot flag set, so loading it starts the game immediately |
| `8` | load a design from tape (`CLOAD`) |
| `9` | save the design to the disk image |
| `0` | load the design from the disk image |

`7` is the one to use for a finished game: record it to cassette (or keep the
`.tap`), and `CLOAD""` on a real Oric, or `-t game.tap` in Oricutron, boots
straight into the game with the design you just made.

### Disk save and load

`9` and `0` drive the disk controller (start Oricutron with `-k microdisc`). A
design lives in one of two slots, tracks 18 and 26, and each save writes the one
that is not in use, then a header on track 4 sector 1 saying which copy is live.
So a save that goes wrong (power, a full disk, a finger on the drive) leaves the
previous design exactly where it was: press `0` and carry on. The load reads the
image back over the program, which is safe because the bytes that go out and the
bytes that come back are the same ones.

Both screens print `SUM:nnn`, the XOR of everything written or read, and the
save keeps that number in the header sector, with a checksum for every 256-byte
sector alongside it. `DISK LOAD` checks each sector before it uses it, so a bad
sector never becomes a quietly wrong design. If the copy it is reading turns out
to be damaged it goes back to the copy the last save replaced, and the screen
says which one you got:

```
DONE - PRESS A KEY
SUM: 029
SLOT A  -  PREVIOUS COPY
```

Only when both copies are bad does it give up:

![a load that refuses the media](images/load-failed.png)

`ESC` gives up and returns to the menu; any other key tries the disk again, which
is usually all a dusty disk needs. `S` is the way out of a disk whose header
sector is gone: it reads the slots with no header at all, after checking that the
copy begins with this very program, and shows what it found.

![a design salvaged from a headerless disk](images/salvaged.png)

`UNVERIFIED` is the honest part: without a header there is no table to check the
rest of the copy against, so a save that died half way could bring back a design
mixed with the one before it. If the header was merely damaged — the usual case,
since a save writes it last — the copy is exactly right. Look at the script and
the graphics before saving over anything, and save once to give the disk a fresh
header.

Saving never touches track 4, where the boot sector reads the designer from, so
a disk-booted designer can keep saving to the same disk it booted from. The two
slots mean the copy you saved before last is still there until the next save.

One thing no salvage can do: if the *machine* has been switched off, the design
that was in RAM is gone, so recover from the disk (`0`, then `S`) rather than
retyping anything.

The three tapes in `build/designer/` (`maze.tap`, `run.tap`, `invade.tap`) are
exactly this: the designer binary built with the sample design baked in and the
boot flag set, so they are also a reference for what a finished export looks
like.

## 8. Checklist for a new game

1. `G` to the type, `T` for the sample.
2. Sprites: player in sprite 0, enemy in sprite 1.
3. Tiles: floor/air `0`, pickup or goal `2`, solid `3` and up.
4. Map: border, start cell free, exit or goal reachable — for each of the three
   maps, `L` cycles them.
5. Sound: at least one channel with a few steps on.
6. `S`: lives, levels, speed and the `ON` rules, plus a `LEVEL n` line if a map
   should play differently, `ORDER` if the maps should run out of sequence,
   `START`/`SPAWN` to place the player and any extra enemies, and `COUNTER`
   lines for anything the game should track as it runs; `ESC` to compile.
7. `5` to play-test until it is fun.
8. `7` to write the game tape, then boot it in Oricutron to confirm.
