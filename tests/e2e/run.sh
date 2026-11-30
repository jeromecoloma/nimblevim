#!/usr/bin/env bash
# Runs e2e tests against a real Nimble Vim in an isolated root. See tests/e2e/README.md.
set -uo pipefail

repo="$(cd "$(dirname "$(realpath "$0")")/../.." && pwd)"
starter="${NIMBLEVIM_STARTER:-$repo/../nimblevim-starter}"
root="${NIMBLE_E2E_ROOT:-${XDG_CACHE_HOME:-$HOME/.cache}/nimblevim-e2e}"
limit="${NIMBLE_E2E_TIMEOUT:-300}"

if [ "$#" -eq 0 ]; then
  echo "usage: $0 <test.lua> [more.lua ...]" >&2
  exit 2
fi
if [ ! -f "$starter/init.lua" ]; then
  echo "starter config not found at $starter (set NIMBLEVIM_STARTER)" >&2
  exit 2
fi
starter="$(cd "$starter" && pwd)"
mkdir -p "$root"
root="$(cd "$root" && pwd)"

export XDG_CONFIG_HOME="$root/config"
export XDG_DATA_HOME="$root/data"
export XDG_STATE_HOME="$root/state"
export XDG_CACHE_HOME="$root/cache"
export NVIM_APPNAME=nimble
export NIMBLEVIM_DEV="$repo"
export NIMBLE_E2E_ROOT="$root"
unset NVIM NVIM_LISTEN_ADDRESS VIMINIT MYVIMRC

config="$XDG_CONFIG_HOME/nimble"
logs="$root/logs"
mkdir -p "$XDG_DATA_HOME" "$XDG_STATE_HOME" "$XDG_CACHE_HOME" "$logs"

run_one() {
  local test="$1" name log out marker pid watcher status
  test="$(cd "$(dirname "$test")" && pwd)/$(basename "$test")"
  name="$(basename "$test" .lua)"
  log="$logs/$name.log"
  out="$logs/$name.out"
  marker="$logs/$name.timeout"
  rm -f "$log" "$out" "$marker"

  mkdir -p "$config"
  rsync -a --delete --exclude .git "$starter/" "$config/"
  if [ -f "${test%.lua}.json" ]; then
    cp "${test%.lua}.json" "$config/nimble.json"
  else
    echo "{}" >"$config/nimble.json"
  fi

  echo "== $name"
  NIMBLE_E2E_TEST="$test" NIMBLE_E2E_OUT="$out" nvim --headless \
    --cmd "lua package.path = vim.env.NIMBLEVIM_DEV .. '/tests/?.lua;' .. package.path" \
    --cmd "lua vim.g.clipboard = require('e2e.helper').clipboard" \
    --cmd "autocmd VimEnter * ++once lua require('e2e.helper').run(vim.env.NIMBLE_E2E_TEST)" \
    </dev/null >"$log" 2>&1 &
  pid=$!
  (
    sleep "$limit" && touch "$marker" && kill -TERM "$pid" && sleep 5 && kill -KILL "$pid"
  ) >/dev/null 2>&1 &
  watcher=$!
  wait "$pid" 2>/dev/null
  status=$?
  pkill -P "$watcher" 2>/dev/null
  kill "$watcher" 2>/dev/null
  wait "$watcher" 2>/dev/null

  [ -f "$out" ] && cat "$out"
  if [ -f "$marker" ]; then
    echo "FAIL $name: timed out after ${limit}s"
    status=124
  elif [ "$status" -eq 0 ] && grep -q '^FAIL ' "$out" 2>/dev/null; then
    status=1
  elif [ "$status" -eq 0 ] && ! grep -q '^PASS ' "$out" 2>/dev/null; then
    echo "FAIL $name: nvim exited without finishing the test"
    status=1
  fi
  if [ "$status" -ne 0 ]; then
    echo "-- nvim output ($log):"
    cat "$log"
    return "$status"
  fi
}

for t in "$@"; do
  if [ ! -f "$t" ]; then
    echo "FAIL $t: no such file"
    exit 2
  fi
  run_one "$t" || exit $?
done
