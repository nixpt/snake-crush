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
- Screens: `p` opens a pause menu (`Enter` resumes, `r` restarts, `q` quits)
  drawn as a filled box centred over the board — the layout shrinks with the
  board instead of clipping, and only a board narrower than eight cells loses
  the frame — and a dead snake stays on a game-over status line (`Enter` plays
  again) instead of exiting. A restart keeps the board and pace, moves the seed
  on, and counts itself in `games`; an AI game never restarts itself.
- Frames: `draw` writes a diff against the previous frame (or plain text, or
  nothing when quiet); `board_text` is the escape-free board with a status line
  that widens the frame rather than clipping itself.
- **App** (`app/main.crush`): `--steps` (a move per line, Enter repeats, `q` /
  `Escape` quits, `p` pauses), `--auto [MOVES]`, `--seed`, `--size WxH`,
  `--speed`, `--wrap`, `--plain` and `--fast`, run through the gameloop runner
  with the alternate screen restored on every exit; end of input ends the game
  cleanly and a bad flag exits 2.
- Tests: 28 in the default suite (inside the default instruction quota) and a
  named stress suite for the long AI runs.
