#!/bin/sh
# Run from any directory. Keep the fallback scoped to this process.
set -eu
cd "$(dirname "$0")"

if [ -z "${MOON_CORE_OVERRIDE:-}" ] && [ ! -f "${MOON_HOME:-$HOME/.moon}/lib/core/moon.mod" ]; then
  export MOON_CORE_OVERRIDE="$PWD/offline/core"
  echo "Using the repository's offline MoonBit core subset (JS only)."
  moon -C offline/core fmt --check
  moon -C offline/core check --deny-warn
fi

moon fmt --check
moon build --deny-warn
moon test --deny-warn
moon test --release --deny-warn
moon run . --deny-warn

# Exercise every custom-input path against the same fixture.
file_report=$(moon run . -- examples/trace.json)
stdin_report=$(moon run . -- - < examples/trace.json)
inline_report=$(moon run . -- --json "$(cat examples/trace.json)")
if [ "$file_report" != "$stdin_report" ] || [ "$file_report" != "$inline_report" ]; then
  echo "CLI input modes disagree" >&2
  exit 1
fi
printf '%s\n' "$file_report" | grep -Fxq 'Spans: 3 | LLM calls: 1 | Tool calls: 1 | Cache hits: 1'
printf '%s\n' "$file_report" | grep -Fxq 'Tokens: 160 input / 40 output'
if result=$(moon run . -- --json '[{}]' 2>&1); then
  echo "CLI accepted a span without required fields" >&2
  exit 1
fi
printf '%s\n' "$result" | grep -Fq 'missing field name'
echo "CLI checks passed (file, stdin, inline JSON, invalid input)."
