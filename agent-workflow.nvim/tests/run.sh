#!/usr/bin/env bash
set -u

root="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
sandbox="$(mktemp -d)"
trap 'rm -rf "$sandbox"' EXIT

export XDG_CONFIG_HOME="$sandbox/config" XDG_DATA_HOME="$sandbox/data"
export XDG_STATE_HOME="$sandbox/state" XDG_CACHE_HOME="$sandbox/cache"
unset TMUX TMUX_PANE NVIM REX_BLOCK REX_SESSION REX_SERVER REX_BIN_DIR

if [ "$#" -gt 0 ]; then
  specs=("$@")
else
  specs=("$root"/tests/*_spec.lua)
fi

failed=0
for spec in "${specs[@]}"; do
  output="$(nvim --headless -u "$root/tests/minimal_init.lua" -l "$root/tests/run_file.lua" "$spec" 2>&1)" || failed=1
  printf '%s\n' "$output"
  if ! printf '%s\n' "$output" | grep -q "^$(basename "$spec"): [0-9]* passed"; then
    echo "FAIL $(basename "$spec") stopped before its summary"
    failed=1
  fi
done

if [ "$failed" -eq 0 ]; then echo "ALL PASSED"; else echo "FAILURES"; fi
exit "$failed"
