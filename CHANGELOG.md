# Changelog

## 0.1.0

First release: the game itself, and an app built on the three capsules before it.

- **Game library** (`src/snake.crush`, zero capabilities): `new_game(opts)` with
  `w`, `h`, `seed`, `wrap`, `tick_ms`, `plain`, `quiet` and `auto`; `update`,
  `ai_direction`, `draw` and `board_text`.
- Rules: walls or wrapping, growth on food, +10 a food, a 3ms speed-up per food
  down to a 45ms floor, self-collision except into the tail cell, no 180° turns,
  a fixed step that ignores `dt`.
- Seeded food from an rng stream, never on the snake, so a seed reproduces a
  whole game.
- A breadth-first AI to the food with a roomier-neighbour fallback when the food
  is walled off; cells are searched as `y * w + x` in flat lists because the
  search runs on every move.
- Screens, each a filled box centred over the board rather than a status line,
  each shrinking with the board instead of clipping (a padded panel, the same
  lines unpadded, a shorter panel, then a bare title):
  - a start screen (`"start": true`, what the app opens on) waits for one key:
    a direction begins and turns the snake, Enter begins heading as it is, and
    the first move comes on the next key. An AI game starts by itself.
  - `p` opens a pause menu (`Enter` resumes, `r` restarts, `q` quits).
  - a dead snake stays on a game-over box naming the cause where it fits
    (`Enter` plays again) instead of exiting.
  A restart keeps the board and pace, moves the seed on, and counts itself in
  `games`; an AI game never restarts itself.
- `start_layout`, `pause_layout` and `over_layout` expose each panel's shape for
  a board, so a host can see what a screen will say without drawing one.
- Frames: `draw` writes a diff against the previous frame (or plain text, or
  nothing when quiet); `board_text` is the escape-free board with a status line
  that widens the frame rather than clipping itself.
- **App** (`app/main.crush`): `--steps` (one key per line: Enter starts and
  repeats, `q` / `Escape` quits, `p` pauses), `--auto [MOVES]`, `--seed`,
  `--size WxH`, `--speed`, `--wrap`, `--plain` and `--fast`, run through the
  gameloop runner with the alternate screen restored on every exit; end of
  input ends the game cleanly and a bad flag exits 2. The runner's
  `draw_first` puts the start screen up before the first key.
- Tests: 29 in the default suite (inside the default instruction quota) and a
  named stress suite for the long AI runs.
