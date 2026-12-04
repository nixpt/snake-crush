#!/usr/bin/env bash
# snake-crush checks:
#   1. zero-capability audit of the game (src/snake.crush)
#   2. the default test suite, inside the default instruction quota
#   3. the app: --steps exits on end of input, --auto plays and reports
#   4. the launcher: --scores without --fs is one clear line and exit 2
#   5. crush-pkg check for the game, the app, the tests and the stress tests
#   6. with --stress, the named long AI runs under a bigger quota
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
CRUSH_RUN="${CRUSH_RUN:-crush-run}"
CRUSH_PKG="${CRUSH_PKG:-crush-pkg}"
STRESS=0
if [ "${1:-}" = "--stress" ]; then
    STRESS=1
fi
MAX_STEPS="${MAX_STEPS:-150000000}"

for tool in "$CRUSH_RUN" "$CRUSH_PKG"; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        echo "FAIL: $tool is not on PATH (override with CRUSH_RUN / CRUSH_PKG)" >&2
        exit 1
    fi
done

INC=(-L "$ROOT/src" -L "$ROOT/../screen-crush/src" -L "$ROOT/../rng-crush/src" -L "$ROOT/../gameloop-crush/src" -L "$ROOT/../gameloop-crush/runner/src")

echo "=== 1. zero-capability audit: src/snake.crush ==="
CAPS="$("$CRUSH_RUN" caps -L "$ROOT/../screen-crush/src" -L "$ROOT/../rng-crush/src" "$ROOT/src/snake.crush")"
echo "$CAPS"
if ! echo "$CAPS" | grep -q "needs no grants"; then
    echo "FAIL: the game must require zero capabilities" >&2
    exit 1
fi

echo ""
echo "=== 2. default suite (crush-pkg run, default quota) ==="
(cd "$ROOT/tests" && "$CRUSH_PKG" run)

echo ""
echo "=== 3. the app ==="
# The app declares the filesystem for --scores, so every run grants it. The
# scratch root keeps the score file out of the repository.
FS_ROOT="$(mktemp -d)"
APP_RUN=("$CRUSH_RUN" run --time --fs --fs-root "$FS_ROOT" "${INC[@]}")
echo "-- --steps with no input"
"${APP_RUN[@]}" "$ROOT/app/main.crush" -- --steps --plain </dev/null | tail -3
echo "-- --auto 20 --plain --fast"
"${APP_RUN[@]}" "$ROOT/app/main.crush" -- --auto 20 --plain --fast --seed 7 --size 10x10 | tail -3
echo "-- --steps with a high-score file"
printf '120\n' > "$FS_ROOT/best"
printf '\nd\nd\nd\nd\nd\nd\nd\nd\nd\nd\nq\n' | "${APP_RUN[@]}" "$ROOT/app/main.crush" -- --steps --plain --scores best --size 20x12 | tail -8
KEPT="$(cat "$FS_ROOT/best")"
if [ "$KEPT" != "120" ]; then
    echo "FAIL: the high-score file should still hold 120, it holds '$KEPT'" >&2
    exit 1
fi

echo "-- the launcher plays with --time alone"
printf 'q\n' | CRUSH_RUN="$CRUSH_RUN" "$ROOT/snake-app" --time --steps --plain | tail -2

echo "-- --scores without --fs is one line and exit 2"
set +e
SCORES_OUT="$(CRUSH_RUN="$CRUSH_RUN" "$ROOT/snake-app" --time --steps --scores best </dev/null 2>&1)"
SCORES_STATUS=$?
set -e
if [ "$SCORES_STATUS" -ne 2 ] || ! printf '%s' "$SCORES_OUT" | grep -q "add --fs"; then
    echo "FAIL: --scores without --fs should print one 'add --fs' line and exit 2 (status $SCORES_STATUS)" >&2
    echo "$SCORES_OUT" >&2
    exit 1
fi

echo "-- a bad flag exits 2"
set +e
"${APP_RUN[@]}" "$ROOT/app/main.crush" -- --nope >/dev/null 2>&1
BAD=$?
set -e
rm -rf "$FS_ROOT"
if [ "$BAD" -ne 2 ]; then
    echo "FAIL: a bad flag should exit 2, got $BAD" >&2
    exit 1
fi

echo ""
echo "=== 5. crush-pkg check ==="
(cd "$ROOT" && "$CRUSH_PKG" check)
(cd "$ROOT/app" && "$CRUSH_PKG" check)
(cd "$ROOT/tests" && "$CRUSH_PKG" check)
(cd "$ROOT/tests/stress" && "$CRUSH_PKG" check)

if [ "$STRESS" -eq 1 ]; then
    echo ""
    echo "=== 6. named stress tests (--max-steps $MAX_STEPS) ==="
    (cd "$ROOT/tests/stress" && "$CRUSH_PKG" run --max-steps "$MAX_STEPS")
else
    echo ""
    echo "(skipping the named stress tests; ./run-tests.sh --stress runs them)"
fi

echo ""
echo "SNAKE-CRUSH CHECKS PASSED."
