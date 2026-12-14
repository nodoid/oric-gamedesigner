# Oric Game Designer

A game designer that runs **on the Oric itself** — Oric-1, Atmos and Stratos.
It is a 6502 text-mode application that boots at `$0500` from tape or from an
auto-booting `.dsk`, with its own character set, an editor menu, a sprite/tile
pixel editor, a map editor, a sound editor, a pseudocode **script editor** for
the game rules and a play-test mode. Designs are saved back to tape through the
Oric ROM `CSAVE` vector, or to disk through the Microdisc controller.

There is no PC-side authoring tool and no JavaScript: the only host-side code is
the build script, which uses cc65's assembler and linker plus plain shell and
awk to wrap the binary into tape and disk images.

## Build

Needs `ca65`/`ld65` (cc65) and a POSIX shell with `awk` and `od`. Nothing else,
and no JavaScript anywhere in the tree.

```sh
bash tools/build-designer.sh
```

This writes:

- `build/designer/designer.tap` — autoloading Oric tape image (~24 KB of code,
  loaded and started at `$0500`);
- `build/designer/designer.dsk` — 42-track disk image in the `MFM_DISK`
  container Oricutron/Euphoric require, with a boot sector;
- `build/designer/boot.bin` — the 256-byte boot sector on its own;
- `build/designer/maze.tap`, `run.tap`, `invade.tap` — the same program built
  with one of the three sample designs baked in, booting straight into the game;
- `build/designer/script.tap` — the same program built with `-D DEMO_GAME=4`,
  which boots straight into the script editor (used for the screenshot), and
  `script-inv.tap` (`-D DEMO_GAME=5`), the editor holding the invade sample's
  program;
- `build/designer/autotest.tap` — the scripted self test, which plays fixed key
  sequences through the real engines and reports `PASS`.

## Three games

The designer ships with three game engines and three sample designs, so it can
produce complete, playable games rather than just a test mode:

| Game | Type | What it is |
| --- | --- | --- |
| Maze | `MAZE` | top-down maze, pickups, four ghosts, exit |
| Run and jump | `RUN AND JUMP` | side-view platformer, two screens wide, scrolling |
| Invade | `INVADE` | 5x3 invader formation, bullets, waves |

`G` on the menu cycles the game type, `T` loads the sample design for it, `5`
play-tests it and `7` writes a self-starting game tape. Each type has three maps
(the map editor's `L` key picks one), and the engines chain them: finish a level
and the next map loads, with a `LEVEL n` card in between, looping after the
third. The engines also play short AY sound effects for pickups, jumps, shots
and explosions. The full walk-through,
with screenshots, is in [docs/](docs/README.md):

```sh
/Applications/Oricutron/oricutron -m atmos -t build/designer/maze.tap
/Applications/Oricutron/oricutron -m atmos -t build/designer/run.tap
/Applications/Oricutron/oricutron -m atmos -t build/designer/invade.tap
```

Tape images load at real tape speed, so give Oricutron about a minute
before the game appears (the disk image boots in a couple of seconds).

Tape: `oricutron -t build/designer/designer.tap`, or record it to a real
cassette and `CLOAD""`. Disk: `oricutron -m atmos -k microdisc -d
build/designer/designer.dsk`; the Microdisc EPROM boots it straight into the
designer. Both paths are verified on Oricutron 1.2.0: the menu comes up with its
own character set and all entries.

`9` / `0` inside the designer save and load the design to the disk image (or to
a real 3" disk written with `dsk2dsk`/`writedsk`).

The boot sector on track 0 sector 2 is not a DOS: the EPROM loads that sector and
starts it 23 bytes in, and the code there is position independent (relative
branches only, because the load address differs between machines), streams the
image from track 4 and jumps to `$0500`. The sector count is a build define, so
the boot sector does not need to read the header sector. See Disk for the track 0
layout the EPROM insists on.

## What it contains

| Area | Detail |
| --- | --- |
| Screen | 40×28 text mode, charset copied to `$B400`, solid block in slot 127 |
| Sprites | 8 sprites × 3×3 cells (18×24 px), drawn one character per pixel |
| Tiles | 14 tiles × 6×8 px, installed into charset slots 96–109 so the map shows real tile graphics; the two play sprites use slots 110–127 |
| Map | 32×15 cells, three maps per game type, painted with the selected tile |
| Sound | 3 AY channels × 16 steps, each step a pitch 1–31 (0 = rest), per-step volume 0–15 and tone/noise, played on all three channels |
| Script | 20 lines × 32 characters of pseudocode, compiled to the values the engines read; saved with the design |
| Play-test | real-time map view; player drawn from sprite 0 and enemies from sprite 1 as 3×3 blocks, bullets, lives and score |
| Disk | image written to track 4+; the `.dsk` auto-boots from track 0 sector 2 |
| Save | ROM `CSAVE` (`$E909`) with machine-code flag and autorun |

Keys: numbers select a menu entry; arrows move the cursor; Space paints;
`N` next sprite (or next sound channel); `P` next tile / play the pattern;
`L` picks which of the three maps you are drawing; `S` opens the script editor;
Escape returns to the menu.

## Script: the rules in pseudocode

The design data says what the world looks like; a pseudocode program says how it
behaves. `S` on the menu opens the script editor: one statement per line, up to
20 lines of 32 characters, typed on the Oric keyboard itself. `ESC` compiles the
text and returns to the menu (a second `ESC` leaves a script that still has an
error); the bottom of the screen shows the values the text currently compiles
to, plus the cursor's line and column.

![script editor](docs/images/script-editor.png)

| Statement | Meaning | Default |
| --- | --- | --- |
| `LIVES n` | lives per game | 3 |
| `LEVELS n` | maps a game chains through before looping, 1-3 | 3 |
| `SPEED n` | enemy speed, 1 (slow) to 8 (fast) | 4 |
| `DIRS n` | enemies: 0 walk across, 1 across and down, 2 chase the player | 0 |
| `JUMP n` | jump height in cells | 3 |
| `WALL n` | first tile number that is solid | 3 |
| `PICK n` | tile that scores and disappears | 1 |
| `GOAL n` | tile that finishes the level | 2 |
| `RES w h` | play area in cells, `0 0` = the engine's own view | 0 0 |
| `COLLIDE n` | extra hit radius in cells, 0 = the exact cell | 0 |
| `SCROLL axes speed` | `axes`: 1 = horizontal, 2 = vertical, 3 = both; `speed` = the most cells the camera may pan per frame, 1-8 | 3 8 |
| `PARALLAX layer dir speed` | `layer` 1-3, `dir` 0 = still / 1 = right / 2 = left, `speed` in cells per step | 1 0 1 |
| `ON <event> <LIVES\|SCORE> <±n>` | what an event costs or pays; the amount may be a `COUNTER`'s value | `ON PICK SCORE 1`, `ON KILL SCORE 10`, `ON HIT LIVES -1` |
| `ON <event> ADD <name> <±n>` | change a run-time counter | - |
| `VAR name n` | a name that stands for a number, usable anywhere a number goes | - |
| `REPEAT n` … `END` | compile the lines between them `n` times (1-10) | - |
| `LEVEL n <statement>` | `LIVES`, `SPEED`, `DIRS`, `JUMP`, `WALL`, `PICK`, `GOAL`, `COLLIDE`, `RES`, `SCROLL` or `SPAWN` for level `n` alone (`LEVEL 0` = all) | - |
| `START x y` | the cell the player starts each level on | engine's own |
| `SPAWN x y` | an extra enemy at that map cell, up to three per level; a plain `SPAWN` is on every level, `LEVEL n SPAWN` on one | - |
| `COUNTER name n` | a number the game changes while it runs, up to three | - |
| `AT <counter> n` | flash `NAME:nnn` across row 21 each time that counter changes at or past `n`, about once a second | - |
| `ORDER a b c` | which of the three maps levels 1, 2 and 3 play | 1 2 3 |

Events are `HIT` (touched an enemy), `PICK` (took the pickup tile), `KILL`
(shot an invader) and `CLEAR` (finished a wave or a level); each changes `LIVES`
or `SCORE` by `+n`/`-n`, and up to ten `ON` statements are kept. Any line the
compiler does not understand stops the compile and reports its number, so a
typo cannot silently change the game.

A number can be a sum of numbers and names (`JUMP HOP+1`, a `+` or `-` chain),
a name can stand in for a number (`VAR HOP 2`, then `JUMP HOP`), a block can be
compiled more than once (`REPEAT 3` … `END`), and `LEVEL n` gives any rule that
fits a level — `LIVES`, `SPEED`, `DIRS`, `JUMP`, `WALL`, `PICK`, `GOAL`,
`COLLIDE`, `RES` or `SCROLL` — a value for one level only, so the ghosts can
walk slowly on level 1 and chase on level 3 while the base rules still cover the
rest, and a level that names `LIVES` starts with that many. `START x y` moves the
player's start cell and up to three `SPAWN x y` lines add enemies on named map
cells (a `LEVEL n SPAWN` line puts its enemy on that level only), which all
three games move or draw: ghosts in the maze, patrollers in the
run course, and extra targets in the invade game that hold their cell until the
first shot and then march with the formation. `ORDER a b c`
picks which map each level plays, and `COUNTER name n` defines a number the game
itself can change: `ON PICK ADD RAGE 1` raises it, `ON KILL SCORE RAGE` pays
whatever it holds, so a pickup streak can make each kill worth more. `AT RAGE 5`
flashes the counter across row 21 whenever it changes once it has reached five,
and a flash still on screen is left alone, so the message repeats about once a
second and a threshold can be announced without a second kind of event. Every
counter is printed on the playfield as `NAME:nnn` while the game runs, so a rule
that changes one can be watched as it happens.
The menu is the tape's title card, and it prints the values the current text
compiles to — lives, levels, speed, dirs, jump, wall, pick, goal, collide,
resolution, scroll, the three parallax layers, the spawn count and the start
cell — or `SCRIPT BAD LINE n` at the bottom when it does not compile.

`RES` sizes the play area inside the 40×28 screen: the maze view is 24×11 cells
and the run view 16×11 by default, and either can be made smaller or larger — up
to 32 columns for the maze and 18 for the run, 15 rows, and every dimension is
clamped so the view always fits. `SCROLL` decides which axes follow the player,
so `SCROLL 0 0` gives a fixed screen, `SCROLL 1 8` scrolls sideways only and
pans as fast as the player moves, and `SCROLL 3 1` follows both axes a cell at a
time. `PARALLAX` draws three backdrop bands on screen rows 3-5 from map rows
1-3, each with its own direction and speed; the run engine draws them before the
level and skips air tiles, so the bands show through the gaps.

## Memory use

| Range | Use |
| --- | --- |
| `$0500`–… | designer code, strings, charset image, script compiler |
| `$B400`–`$B7FF` | working charset (tiles at `$B700`, edited sprite at `$B600`) |
| `$BB80`–`$BFDF` | text screen (last line at `$BFB8`, 27 rows × 40 bytes) |
| `$B3FF`-down | design data: sprites (576 B), tiles (112 B), map (1440 B), sound (48 B), script (640 B) |
| `$0035` | cassette filename buffer used by `CSAVE`/`CLOAD` |

## Keys

| Context | Keys |
| --- | --- |
| Menu | `1`–`8` select, `9` disk save, `0` disk load, `G` game type, `T` sample design, `S` script editor |
| Script editor | arrows move, printable keys type, `RETURN` next line, `DEL` erase, `ESC` compiles (twice: leave) |
| Sprite / tile editor | arrows move, Space paints, `C` clears, `N` next sprite, Escape |
| Map editor | arrows move, Space paints, `P` next tile, `L` next map (1-3), Escape |
| Sound editor | left/right pick a step, up/down set its pitch, `1`/`2` set its volume, `3` toggles noise, Space toggles the step, `N` next channel, `P` plays, Escape |
| Play-test | maze: arrows; run and jump: left/right and Up/Space to jump; invade: left/right and Space to fire; Escape returns |

## Tape

`6 SAVE` writes the whole image (code, the script source and the design data,
`$0500`–`enddata`) with
name `DESIGN` through the ROM `CSAVE` entry at `$E909`; `8 LOAD` reads it back
with `CLOAD` at `$E858`. `7 GAME` does the same as `6` but sets `bootflag = 1`, so
that tape starts straight in the play-test instead of the menu and behaves as a
playable game.

Those calls go to the Oric ROM, so cassette timing is the machine's own. On a
Microdisc machine the boot sector hands over with the BASIC ROM mapped back in
for exactly this reason.

`9` and `0` drive the Microdisc itself, using the same register contract as the
boot sector: command/status at `$0310`, track `$0311`, sector `$0312`, data
`$0313`, the control latch at `$0314` (drive A, side 0, `%10000100`) and the DRQ
line at `$0318`, where bit 7 low means a byte is ready. Seek is command `$1F`
with the track in the data register; reads are `$80` and writes `$A0`. The boot
sector hands over with the latch at `%10000010` — boot EPROM off, BASIC ROM back
in — so the designer's `CSAVE`/`CLOAD` calls still reach the ROM. Track 4 sector
1 holds a header (length, `"DSGN"`, one checksum per payload sector, the start
track of the live copy and the whole image's XOR) and 256-byte sectors follow
from sector 2, wrapping to the next track after sector 17. A design lives in one
of two slots, tracks 18 and 26, and every save writes the other one, so a save
that goes wrong leaves the previous design where it was; the header it replaced
is kept on track 36, so `DISK LOAD` falls back to that older copy when the live
one is damaged, and says which copy it came from. If both headers are gone, `S`
on the failure screen reads the slots anyway, after checking the copy begins
with the running program, and labels what it found `UNVERIFIED`. The design is saved
with whole-sector reads and writes only; Oricutron's `microdis.rom` boots the
generated image with this same code.

`tools/mkdsk.awk` turns the assembled binary into `designer.dsk`: the
`MFM_DISK` container Oricutron and Euphoric accept (a `MFM_DISK` header plus
42 raw 6400-byte tracks carrying the A1 sync marks, FE ID records, FB data
marks and CRCs), with the image at track 4, matching the machine's own save
layout. Track 0 holds what the boot EPROM checks before it runs anything:
sector 1 carries the `"SEDORIC "` disk name at offset 24 (the EPROM's sanity
check; it is the Jasmin boot slot and is never executed), sector 2 is the boot
sector behind its 23-byte EPROM header, and sector 3 is the DOS build's
directory blob (without it the ROM answers "No operating system on disc").
It reads a byte dump of `boot.bin` plus the image and writes the container,
CRCs included, in well under a second.

## Checks

The build is the first check: it fails if the assembler or linker rejects the
source, if `boot.bin` is not exactly 256 bytes, or if the disk image cannot be
written. After that the images are checked on the machine they are for:

```sh
oricutron -m atmos -t build/designer/designer.tap
oricutron -m atmos -k microdisc -d build/designer/designer.dsk
```

Both are expected to come up on the "ORIC GAME DESIGNER" menu with the app's own
character set, and each demo tape is expected to boot straight into its game:

```sh
oricutron -m atmos -t build/designer/maze.tap
oricutron -m atmos -t build/designer/run.tap
oricutron -m atmos -t build/designer/invade.tap
```

That is what the images were verified with on Oricutron 1.2.0; the screenshots
in [docs/images](docs/images) were taken from those runs. Tape images load at
real tape speed, so allow about a minute before the game appears.

Gameplay itself is checked by the self-test tape, because Oricutron cannot be
driven by synthetic keystrokes:

```sh
oricutron -m atmos -t build/designer/autotest.tap
```

It replaces the keyboard scan with a scripted key stream and the frame wait with
a counter, runs sixty-four checks through the real engines and stops on `SELF
TEST` / `PASS`, or `FAIL n` with the failing state on screen: maze movement and
pickups, level advance, runner jump and landing, goal advance, invade firing, a
bullet hit, the parser reading every keyword (including `RES`, `COLLIDE`,
`SCROLL` and `PARALLAX`), the `ON` rules, `LEVELS` wrap, the `COLLIDE` radius,
the view size and camera from `RES`/`SCROLL`, the drawn ground cell and the
sample design's tiles landing in the character set, then the newer statements:
`LEVEL` rules in force from the level they name and the base rules elsewhere,
`VAR` names used as numbers, the `REPEAT` block reaching both `evt_tab` and the
score, `REPEAT` without `END` and `LEVEL n PARALLAX` reported as errors, the
title card printing the compiled `SPEED`, numbers written as sums (`JUMP HOP+1`,
`SCORE 2+3`) with a dangling sign rejected, `LEVEL n` also setting `WALL`, `RES`
and `SCROLL`, `START`/`SPAWN` placing the player and the extra enemies (a
spawned enemy hits, and a fourth `SPAWN` is refused), a `COUNTER` raised by
`ADD` and paid out by `SCORE`, `ADD` naming a counter that does not exist,
`ORDER 3 1 2` changing which map a level loads and `ORDER 0` rejected, `LEVEL 2
LIVES 5` resetting the count only when level 2 starts, a `SPAWN` invader in the
invade game being alive, counted in the wave and shot down, a `COUNTER` drawn on
the playfield as `NAME:nnn` (and nothing drawn when there is none), `AT` flashing
once at its threshold and not below it, `LEVEL 2 SPAWN` giving one map an extra
enemy the others do not get, a plain `SPAWN` reaching all three, and a `SPAWN`
target holding its cell until a shot is fired and then stepping with the
formation.

The disk save/load round trip has an image of its own, `disktest.dsk`, because
the test needs a controller in the machine:

```sh
oricutron -m atmos -k microdisc -d build/designer/disktest.dsk
```

It runs the same sixty-four checks and then a sixty-fifth (`-D DISK_TEST=1`):
compile a design with a counter, an `AT` threshold, a plain `SPAWN` and a
`LEVEL 3 SPAWN`, stamp known bytes into the sprites, the tiles and the maps, save
it with `DISK SAVE`, overwrite the whole copy in RAM, load it back with `DISK
LOAD`, and compare the text, the threshold, both spawn cells, the stamped
graphics bytes and the XOR of the image with what went out. It then saves a
second time and requires the other slot, with the first copy still loading.

`DISK SAVE` and `DISK LOAD` each print that XOR as `SUM:nnn`, and the save keeps
it in the header sector alongside a checksum for every 256-byte sector. The load
checks each sector before it uses it, so a bad one prints `LOAD FAILED - BAD
CHECKSUM` and offers `ESC` for the menu or any other key for another go, instead
of a quietly wrong design. A sixty-sixth check damages the live copy and requires
the load to fall back to the copy the save replaced and say `PREVIOUS COPY`, then
damages that one too and requires the refusal. A sixty-seventh check wipes both
header sectors and requires `S` to read the design back out of its slot, and a
slot that does not begin with this program to be refused.

Two more disk images boot straight into those screens, so they can be looked at
without pressing a key:

```sh
oricutron -m atmos -k microdisc -d build/designer/savedisk.dsk
oricutron -m atmos -k microdisc -d build/designer/loaddisk.dsk
```

## Status

Working: menu, sprite/tile painting and clearing, map painting, three-channel
sound editing (pitch, per-step volume, tone/noise) and playback, the pseudocode
script editor with its compiler, and three game engines selected with `G` and
play-tested with `5`:

- **maze** - top-down, tile 0 floor, 1 pickup, 2 exit, 3+ wall, four ghosts;
- **run and jump** - side view with gravity and jumping, a 16×11 scrolling view
  over the 32×15 map (two screens wide) that `RES` and `SCROLL` reshape, pits and
  platforms, parallax bands from `PARALLAX`, tile 2 as the goal;
- **invade** - a 5×3 formation of sprite 1, three bullets, waves, tile-free arena.

All three run three levels, with a `LEVEL n` card between them, and play sound
effects while they run.

`T` loads the sample design for the current type, and the build bakes each
sample into its own tape (`maze.tap`, `run.tap`, `invade.tap`) that boots
straight into the game. Tape save/load, disk save/load and the game-tape boot
flag round-trip byte-identically.

The editors and the play-test were driven through a host-side emulator during
development; it has been removed from the tree at the user's request, so the
repository carries no host tooling beyond cc65, the shell and `awk`. The current
checks are the build itself, the self-test builds (`autotest.tap`,
`disktest.dsk`) and booting each image on Oricutron (see Checks).

Verified on real Oricutron 1.2.0, with its `microdis.rom`:

- the tape image loads and the designer menu appears and is legible; that check
  found and fixed a real display bug — `cls` wrote `$00` for paper instead of the
  Oric paper attribute `$10`, which made the whole screen black-on-black on real
  hardware while the emulator used for testing at the time (which did not render
  attributes) still showed text;
- `-m atmos -k microdisc -d build/designer/designer.dsk` boots the disk straight
  into the menu, with no DOS on it. Getting there fixed, in order: the `MFM_DISK`
  container, the paper attribute, the track 0 `"SEDORIC "` header, the track 0
  sector 3 directory blob, the boot sector's 23-byte EPROM header, the real
  register contract (DRQ at `$0318`, seek `$1F`, latch `$0314`) and a stray
  pre-seek DRQ wait that the EPROM leaves asserted.

Limitations:

- the counts the engines start with are fixed: `SPAWN` adds up to three enemies
  per level and `START` moves the player, but the maze still has four ghosts of its own,
  the invade game a 5×3 formation that the extra invaders only join once you
  fire, and the
  run game one runner, and neither a formation nor an enemy's graphic can be set
  from pseudocode;
- the script's arithmetic is compile-time only: a number may be a `+`/`-` chain
  of numbers and `VAR` names, but there is no multiplication and no brackets;
  `COUNTER` names are the only values set while the game runs: plain 8-bit
  numbers that only `ON` rules can read or change; `VAR` names are constants
  fixed when the text is compiled, and `REPEAT` expands the text at compile time
  instead of looping at run time; a block cannot be nested and is worth at most
  ten iterations;
- the engines play four built-in effects (pickup, jump, fire, boom) rather than
  the 3×16 pattern; the pattern itself is still edited and auditioned with `P`;
- `ORDER` chooses which map each level plays but the levels still run 1, 2, 3
  and then wrap, and `LEVELS` stays global; `LIVES`, `SPEED`, `DIRS`, `JUMP`,
  `WALL`, `PICK`, `GOAL`, `COLLIDE`, `RES` and `SCROLL` can be set per level;
- `PARALLAX` is drawn by the run engine only, from the first three map rows;
  the maze and invade views ignore it, and `COLLIDE` only affects the maze
  ghosts' hit test;
- real media are untested: the disk is verified to boot under Oricutron's real
  `microdis.rom`, and a whole design — sprites, tiles, maps and script — pushed
  through `DISK SAVE` then `DISK LOAD` comes back unchanged, checksum and all,
  with a damaged sector refused (`disktest.dsk`), but all of that is the
  emulated controller and no save has been made to a real 3" disk (Oricutron
  could not be driven by synthetic keystrokes here);
- the sound preview plays one note per step with the stored volume and
  tone/noise choice; there is no envelope, vibrato or per-step duration;

## Files

- `src/designer/designer.s` — the whole application
- `src/designer/designer.cfg` — `$0500` load, ZP/CODE/RODATA/BSS segments
- `src/designer/boot.s`, `boot.cfg` — 256-byte Microdisc boot sector at `$0400`
- `src/designer/font.bin` — the 1024-byte charset, a source file
- `tools/mkdsk.awk` — `MFM_DISK` encoder (sectors, CRCs, track layout)
- `tools/mktap.sh` — tape wrapper (`$16` leader, `$24` sync, autostart header)
- `tools/mktemplates.awk` — generates the three sample designs (`templates.inc`)
- `tools/build-designer.sh` — assembles, links, writes both media, the demo tapes
  and the disk test image
- `docs/` — the three-game walk-through, screenshots and technical notes
