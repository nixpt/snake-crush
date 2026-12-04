# snake-crush

A complete snake for Crush terminals, in two pieces: a **game library** that
needs no capabilities at all (`src/snake.crush`) and a **table app** built on
[screen](https://github.com/nixpt/screen-crush), [rng](https://github.com/nixpt/rng-crush), [gameloop](https://github.com/nixpt/gameloop-crush)
and the gameloop runner (`app/main.crush`).

```crush
import snake { new_game, update, draw }

let s = new_game({"w": 20, "h": 12, "seed": 42})
s = update(s, "up", 0)        // one move up
io.write(draw(s))             // a frame: a diff, or plain text when "plain"
```

```sh
./run-tests.sh            # caps audit, default suite, app smoke runs, capsule checks
./run-tests.sh --stress   # the named long AI runs under a bigger quota
```

## Getting the pieces

The library (`capsule.toml`) pulls screen and rng v0.1.0 from git, so a
`[[dependencies]]` row with `git = "https://github.com/nixpt/snake-crush"` and
`tag = "v0.1.0"` is all a game needs.

The app, the launcher and `run-tests.sh` also use the gameloop runner, which
lives in a subdirectory of gameloop-crush, and crush-pkg git dependencies
cannot point into a subdirectory. Clone the four repositories side by side to
run them:

```sh
for r in snake screen rng gameloop; do git clone https://github.com/nixpt/$r-crush; done
cd snake-crush && ./run-tests.sh
```

## The game library — zero capabilities

`src/snake.crush` asks for nothing: no clock, no terminal, no files. Time is an
argument, input is a string, frames are strings, and `crush-run caps` proves it
(`needs no grants`).

### `new_game(opts)` → state

| option | default | |
|---|---|---|
| `w`, `h` | `20`, `12` | board size in cells |
| `seed` | `42` | the seed for the food stream (`fork`s of one rng stream) |
| `wrap` | `false` | walls wrap instead of ending the game |
| `tick_ms` | `120` | the starting pace, recorded in the state |
| `plain` | `false` | `draw` returns `board_text` instead of an escape diff |
| `quiet` | `false` | `draw` returns `""` (a host that wants silent runs) |
| `auto` | `false` | an empty action lets the AI choose (see `update`) |
| `start` | `false` | a player's game opens on a start screen and waits for a key |
| `best` | `0` | the score to beat, from the host that keeps the high-score file |

The state is a plain map: `w`, `h`, `wrap`, `auto`, `body` (head first, a list
of `{x, y}`), `dir`, `want`, `food`, `score`, `alive`, `status`, `eat`, `steps`,
`r` (the rng stream), `seed`, `games`, `tick_ms`, `start_tick_ms`, `plain`,
`quiet`, `first_frame`, `last_frame` (the buffer the diff is taken against),
`message`, `best`, `record` and `plan` (the AI's accepted path, empty for a
player's game). `status` is `"ready"`, `"playing"`, `"paused"`
or `"over"`. Writing to it is how a test puts the food somewhere specific.

The snake starts three cells long in the middle, heading right. The food lands
on a free cell picked by the seeded stream, so a seed reproduces a whole game.

### `update(state, action, dt)` → state

One move. `action` is `"up"`, `"down"`, `"left"`, `"right"`, `"repeat"` or
`""`:

- on `"ready"` (a start screen) any action but `"menu"` begins the game, a
  direction also turns the snake, and the first move comes on the next action;
- a direction turns the snake, unless it is the reverse of where it is going;
- `""` in an AI game (`"auto": true`) lets the AI choose; in a player's game it
  means "carry on", which is what Enter does;
- `"repeat"` and any unknown action are the same as `""` in a player's game;
- `"menu"` pauses (`p`), `"restart"` starts a new game (`r`), and while paused
  `"menu"` or `"repeat"` resumes; on the game-over screen `"repeat"` plays
  again. An AI game never restarts itself.

The step is fixed: `dt` is accepted so the game fits the gameloop's update
contract, but a move is a move. A dead snake returns itself unchanged.

Rules: the head moves into the next cell; leaving the board kills the snake
unless `wrap` is set; hitting any cell of the body except the tail (which
vacates) kills it; eating the food scores 10, grows the snake by one, makes the
pace 3ms quicker down to a floor of 45ms, and places new food.

### `ai_plan(state)` → `[cell, …]`, `ai_direction(state)` → `{x, y}`

The AI asks three questions, in order:

1. **a path to the food that leaves room for the tail.** Breadth-first search
to the food over cells the snake does not occupy (the tail is free: it moves).
The path is accepted only after simulating the whole walk — growing on the food
— and flooding the board from the new head: the tail must still be reachable.
That is what a snake lives on after the meal, and taking a path that seals it
off is exactly how the old AI bit itself.
2. **otherwise, follow the tail.** Its path is the roomiest place to be, and it
is about to move out of the way.
3. **otherwise, the move that keeps the most reachable space** — a flood fill
count for each legal move, so a cornered snake turns into space instead of into
itself.

`ai_plan` returns the whole accepted path (or one cell from the third case);
`ai_direction` answers with its first step, for a host that wants just a
direction. `update` follows the plan to its end: the safety check covered the
whole walk, so deciding again every move would abandon a safe route the moment
one intermediate position is tight, and the snake would walk in, think better
of it, and come back out forever. Cells are numbered `y * w + x` and searched
through flat lists: this runs on every move, and flat lists are several times
cheaper than maps keyed by strings.

The AI is strong, not perfect: if the body closes a loop around the food the
loop cannot be opened from inside, so the snake circles it and stops growing
while staying alive. The stress suite sets the bar it has to clear (see
[Tests](#tests)).

### `draw(state)` → string

The frame the runner writes. In `plain` mode it is `board_text`; otherwise it is
`render_diff(last_frame, frame)`, and the state remembers the frame it drew, so
an unchanged board writes `""`. Named `draw` because screen exports a `render`
of its own.

### `start_layout(w, h)`, `pause_layout(w, h)`, `over_layout(w, h, message, best, record)`

Each returns the panel a waiting screen draws, as `{entries, pad, framed}`: the lines,
whether they are padded inside the frame, and whether there is a frame. They
are plain functions, so a host can see what a screen will say without drawing
one, and each picks the biggest shape the board holds rather than clipping it.
See "The start, pause and game-over screens" for what is on them.

### `board_text(state)`

The board with no escapes: a box, `@` for the head, `o` for the body, `*` for
the food, and a score line under the box (`score`, `length`, `steps`). A game
waiting for a key — the start screen, the pause menu, the game over — draws its
panel as a filled box centred over the board (see below). The frame is widened
when the score line is longer than the board, so a 6-wide game still shows it
whole. Every row ends with a newline, which also means a plain frame flushes.

## The app

```sh
./snake-app --time --steps                        # a key per line: Enter starts, w/a/s/d move, q quits
./snake-app --time --steps --scores snake-best --fs --fs-root .   # keep the best score in a file
./snake-app --time --auto 300 --seed 7            # the AI plays 300 moves, animated
./snake-app --time --auto 300 --plain --fast      # the same, no escapes, no sleeping
./snake-app --time --size 10x10 --wrap --seed 3 --auto 200
```

`./snake-app` is a thin launcher: it adds the `-L` include paths, always grants
`--time`, lifts the step and wall-clock quotas (a game runs until the player
stops it; `MAX_STEPS` / `MAX_WALL_MS` override), and forwards `--fs` /
`--fs-root` to `crush-run`. That preflights every capability the program can
reach, and the score code is reachable even when `--scores` is off, so the
launcher grants `--fs` quietly for a plain run. `--scores` is the part that actually writes a file, so it asks for
the grant by name: without `--fs` it prints one line —
`--scores needs the filesystem grant: add --fs (and --fs-root DIR) to the
command.` — and exits 2, instead of letting the run die at the first `fs` call
(a missing capability is a fatal VM fault the program cannot catch). The raw
command below still works; there the runner refuses before anything runs and
names the missing `--fs` grant itself.

| flag | |
|---|---|
| `--steps` | one input line per key: Enter starts the game and repeats a move, `w`/`a`/`s`/`d` (and `ArrowUp` … by name) move, `q`/`Escape` quits, `p` opens the menu |
| `--auto [MOVES]` | the AI plays, default 300 moves |
| `--seed N` | the food and the board seed (default 42) |
| `--size WxH` | the board (default 20x12, between 6x6 and 120x60) |
| `--speed MS` | the animated tick (default 120) |
| `--wrap` | walls wrap |
| `--plain` | no escapes at all, for pipes and tests |
| `--fast` | no sleeping: one move per frame, no clock |
| `--scores PATH` | keep the best score in this file (one integer; needs `--fs` at run time) |

The app runs the game through the gameloop runner: it enters the alternate
screen, writes one diff per frame, and restores the screen and the cursor when
the game ends or the input ends. End of input leaves the table cleanly and the
app prints the final board and a one-line report. A bad flag exits 2, and
`--scores` without `--fs` exits 2 from the launcher with the one-line guard.

`--auto --plain` writes one board at the end instead of a frame per move, so a
piped AI run costs a few kilobytes. `--steps --plain` writes a board per move,
which is what the tests check.

### The start, pause and game-over screens

A player's game opens on a start screen and waits for one key: a direction
begins and turns the snake, Enter begins heading as it is, and `p` does nothing
until the game is under way. The first move comes on the next key. An AI game
(`"auto": true`) has nobody to press it and starts at once.

`p` opens a menu (`Enter` resumes, `r` restarts, `q` quits) and a game that ends
stays on screen with the reason: `Enter` plays again, `r` also restarts, `q`
quits. All three are the game's own state, drawn like any other frame, so
nothing exits until the player says so — the runner never sees a special case
for them. A restart keeps the board and the pace and moves the seed on, so it
is a new game and not a replay of the lost one.

Each is a filled box centred over the board, not another status line: the snake
stays visible around it and the score line stays under the board. The shape is
picked from what the board holds, biggest first, and never clipped — a padded
16-wide panel where there is room, the same lines unpadded where the padding
does not fit, then a shorter panel, then a bare title and `Enter` on a board
too narrow even for a frame. A wide game-over box also names the cause (`hit
the wall`, `bit itself`); the step it died at is in the score line, and under
twelve cells a board gets a one-word cause or just the title.

A steps run reads before it draws, so the app asks the runner for
`draw_first`: the start screen is on the board before the first key arrives.

The game-over box also carries the best score — `best 120`, or `new best 120`
when this game beat it — and drops that line before the title when the board is
too narrow for it. That number comes from the state, not from the file: the game
never opens a file (see "High scores").

With `--steps` the input is a line, so these screens are driven by typing the
key names (`enter`, `w`, `p`, `r`, `q`); the key names are the ones a real key
source will hand over unchanged (crush-ast#636).

Run it with `./snake-app --time --auto 300`, or the same command it runs:
`crush-run run --time -L src -L ../screen-crush/src … app/main.crush -- --auto …`.
The app declares `io.write`, `io.read_line`, `time.now_ms` and `time.sleep` as
optional capabilities (the runner's default hooks name the clock and the sleep),
so `--time` grants them at run time. The score file makes the app declare
`fs.exists`, `fs.read` and `fs.write` too, and a run is refused before it runs
without them: add `--fs --fs-root <dir>` (score paths resolve inside that root;
without `--scores` nothing is written). The launcher checks that pairing for
you; the game library itself is unaffected — it never names a filesystem
capability.

## High scores

The game library reports the best score but never stores it: `new_game` takes
`"best"` (the score to beat, `0` by default), and every meal that takes the
score past it sets `state.best` and `state.record`, so the game-over box can
say `new best 120`. Nothing in `src/snake.crush` opens a file, which is what
keeps `crush-run caps` reporting `needs no grants`.

The app owns the file. `--scores PATH` reads one integer from it before the
game (a missing file, a directory or junk means `0`) and writes the best back
when the table closes; the file the app writes is always the higher of the two,
so an existing score is never lowered. AI games (`--auto`) neither read nor
write it. The score file needs the `fs` grant: `./snake-app ... --scores best
--fs --fs-root .` checks that flag first, and a raw `crush-run` without `--fs`
is refused by the runner before anything runs. Two runs against the same file:

```sh
printf '120\n' > best
./snake-app --time --steps --plain --scores best --fs --fs-root . --size 20x12   # the box shows best 120
```

## What this is not

- **Real single-key input does not exist yet** (crush-ast#636): there is no
  `term.read_key`, so `--steps` reads whole lines and Enter repeats the last
  direction. Nothing here fakes a keypress; a later key source can hand the same
  action names to `update`.
- **The pace is the runner's tick, not the state's speed-up.** The state records
  its own `tick_ms` (it drops as the snake eats) because that is the game's
  property, but a fixed-timestep runner keeps one tick for the whole run. A host
  that wants the acceleration can read `state.tick_ms` and re-time itself.
- **stdout buffering.** `crush-pkg run` does not flush stdout until a newline or
  program exit (crush-ast `crates/crush-pkg/src/runners.rs`), so an animated
  frame (cursor moves, no trailing newline) can sit in the buffer while
  `time.sleep` runs. Run animated games with `crush run -L <src dirs>`; plain
  frames end in a newline and flush.
- **The AI is not perfect.** It checks that the tail stays reachable after a
  meal, follows its tail when the food path is unsafe, and keeps the roomiest
  move when neither works — but it has no Hamiltonian cycle, so a loop closed
  around the food ends its growth (it stays alive, circling).
- **With `--wrap` the AI ignores the shortcut**: its search treats the edges as
  walls, so a wrapped route is never chosen even when it is shorter.
- One high score, not a table: the file is a single integer, because the
  game-over box has room for one line. No undo, no sound, no colours beyond the
  eight named ones screen knows, and no resize handling mid-game. The waiting
  screens are boxes over the board, but they have no buttons: they list keys,
  they do not take a pointer.

## Crush limits this leaned on

- #626 — a missing map key throws, so every read is either after a write or
  behind `has_key`.
- #627 — no one-line map literals or call arguments: the cells and options are
  built across lines.
- #628 — `null` and a number cannot be compared, so the app checks text before
  `conv.to_int` and the tests copy `ai_direction`'s answer through a typed
  helper before reading its fields.
- #632 — `str.substring` slices bytes; nothing here slices strings.
- #634 — a `let` in a block shadows a function, so helpers are not named after
  the functions they call.

## Tests

`tests/` is the default suite: 29 tests over the board, the rules, the seeded
food, the AI, the frames and the menus, inside the default instruction quota
(985k of the 1M steps — the AI does two searches per move). `tests/stress/`
is the named stress suite (hundreds of AI moves on 10x10, 20x12 and wrapped
boards); `./run-tests.sh --stress` runs it under a bigger quota (150M steps).
It holds the fixed-seed length bar the plan asked for: **on 10x10, seeds 1, 2
and 3 reach at least length 38 after 400 moves without dying**. The bar is 38
rather than 30 because those seeds land at 44, 42 and 42 — it has margin and
still catches a regression; before the tail check, seed 3 trapped itself at 24.
The app is smoke-tested by `run-tests.sh`: `--steps` on closed input, `--auto
--plain --fast`, a bad flag exiting 2, and `--scores` without `--fs` printing
the one-line guard and exiting 2.

`crush-pkg check` passes for the game (`capabilities used:` empty), the app, the
tests and the stress tests.

## License

MIT or Apache-2.0, at your option.
