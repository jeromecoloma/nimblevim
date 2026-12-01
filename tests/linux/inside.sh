#!/usr/bin/env bash
# Runs inside the container that run.sh starts: installs Nimble Vim as a new user would, from the
# read-only checkouts at /src, then runs the tests and a real start in tmux. Results go to /out.
set -uo pipefail

out=/out
src="$HOME/src"
e2e_tests="${NIMBLEVIM_LINUX_E2E:-smoke syntax lsp format completion php keys panel panel_restart theme all_modules}"
failed=()

step() {
  echo
  echo "==== $1"
}
fail() {
  echo "FAIL step: $1"
  failed+=("$1")
}
finish() {
  echo
  if [ "${#failed[@]}" -gt 0 ]; then
    echo "==== FAILED steps: ${failed[*]}"
    exit 1
  fi
  echo "==== all steps passed"
  exit 0
}
# Waits up to $1 seconds for a command to succeed.
waitfor() {
  local limit="$1" start=$SECONDS
  shift
  until "$@"; do
    [ $((SECONDS - start)) -ge "$limit" ] && return 1
    sleep 2
  done
}

step "versions"
uname -sm
grep PRETTY_NAME /etc/os-release
nvim --version | head -1
for p in git cc make curl unzip rg fdfind node npm php composer python3 tmux; do
  printf '%-9s %s\n' "$p" "$(command -v "$p" || echo missing)"
done

step "clone"
# The checkouts at /src belong to another user: git refuses them without safe.directory.
git config --global --add safe.directory /src/nimblevim
git config --global --add safe.directory /src/nimblevim-starter
mkdir -p "$src"
for repo in nimblevim nimblevim-starter; do
  if ! git clone --quiet "/src/$repo" "$src/$repo"; then
    fail "clone $repo"
    finish
  fi
  # Uncommitted work in the checkout is tested too, unless NIMBLEVIM_LINUX_COMMITTED=1.
  if [ "${NIMBLEVIM_LINUX_COMMITTED:-0}" != 1 ]; then
    (cd "/src/$repo" && git ls-files -z --cached --others --exclude-standard | tar --null -T - -cf -) |
      (cd "$src/$repo" && tar -xf -) || fail "copy uncommitted work in $repo"
  fi
  echo "$repo: $(git -C "/src/$repo" rev-parse --abbrev-ref HEAD) $(git -C "/src/$repo" rev-parse --short HEAD)"
done

step "install"
mkdir -p "$HOME/.config"
ln -s "$src/nimblevim-starter" "$HOME/.config/nimble" || fail "install: link the starter"
ls -l "$HOME/.config/nimble"

step "make test"
(cd "$src/nimblevim" && make test) || fail "make test"

step "e2e"
started=$SECONDS
if [ "$e2e_tests" = all ]; then
  list=$(cd "$src/nimblevim" && ls tests/e2e/*.lua | grep -v '/helper\.lua$')
else
  list=$(for t in $e2e_tests; do echo "tests/e2e/$t.lua"; done)
fi
for t in $list; do
  t0=$SECONDS
  (cd "$src/nimblevim" && NIMBLE_E2E_ROOT="$HOME/e2e" NIMBLEVIM_STARTER="$src/nimblevim-starter" tests/e2e/run.sh "$t") ||
    fail "e2e $(basename "$t" .lua)"
  echo "-- $(basename "$t" .lua): $((SECONDS - t0))s"
done
echo "-- e2e took $((SECONDS - started))s"

step "start in tmux"
sock="$HOME/nv.sock"
# nvim serves no requests while it waits at a prompt, so neither call may wait long.
probe() {
  timeout 20 nvim --server "$sock" --remote-expr "luaeval('dofile(_A[1])(_A[2])', ['$src/nimblevim/tests/linux/probe.lua', '$1'])" 2>/dev/null
}
send() {
  timeout 20 nvim --server "$sock" --remote-send "$1" >/dev/null 2>&1
}
# A new tmux server for each start: a new session on one that is still shutting down fails.
starts=0
tx() { tmux -L "nv$starts" "$@"; }
idle() {
  case "$(probe busy)" in idle*) return 0 ;; esac
  return 1
}
blocked() { tx capture-pane -t nv -p 2>/dev/null | grep -q 'Press ENTER'; }
settled() { blocked || idle; }
on_start_screen() { [ "$(probe start)" = nimblestart ]; }
php_ready() { probe php | grep -q '^php ts=on lsp=.*intelephense'; }
exited() { tx capture-pane -t nv -p 2>/dev/null | grep -q '^nv exited'; }
capture() {
  tx capture-pane -t nv -p >"$out/$1.txt"
  tx capture-pane -t nv -p -e >"$out/$1.ansi"
  echo "-- screen $1:"
  cat "$out/$1.txt"
}
start_nv() {
  starts=$((starts + 1))
  rm -f "$sock"
  tx new-session -d -s nv -x 140 -y 40 "$src/nimblevim/bin/nv --listen $sock; echo nv exited with \$?; sleep 600"
  waitfor 60 test -S "$sock"
}
quit_nv() {
  send '<C-\><C-n>:qa!<CR>'
  waitfor 30 exited || fail "$1: nvim did not quit"
  tx capture-pane -t nv -p | grep '^nv exited'
  tx kill-server 2>/dev/null
}
cat >"$HOME/.tmux.conf" <<'EOF'
set -g default-terminal tmux-256color
set -as terminal-features ',*:RGB'
set -g escape-time 10
EOF

# The first start installs the plugins, parsers and Mason tools.
if ! start_nv; then
  fail "start: nvim did not start"
  tx capture-pane -t nv -p 2>/dev/null
  finish
fi
first=$SECONDS
stop_if_blocked() {
  if blocked; then
    capture blocked
    fail "$1: nvim is blocked at a prompt"
    tx kill-server 2>/dev/null
    finish
  fi
}
# Mason queues some tools only once others are done: idle twice, 10s apart.
waitfor 1800 settled && ! blocked && sleep 10 && waitfor 600 settled
stop_if_blocked "start"
busy=$(probe busy)
case "$busy" in
  idle) echo "-- the first start installed everything in $((SECONDS - first))s" ;;
  idle*) echo "-- the first start finished with failures in $((SECONDS - first))s: ${busy#idle }" ;;
  *) fail "start: the install did not finish (busy: $busy)" ;;
esac
# A download cut off by the network: once more, as a user would with :Lazy install.
if [ "$busy" != idle ]; then
  echo "-- lazy.nvim: $busy; running :Lazy install once more"
  send '<C-\><C-n>:Lazy install<CR>'
  sleep 5
  waitfor 600 settled
  stop_if_blocked "start: :Lazy install"
  [ "$(probe busy)" = idle ] || fail "start: lazy.nvim could not install everything ($(probe busy))"
fi
capture first-start
echo "$(probe health)" >"$out/health.txt"
echo "-- health after the first start:"
cat "$out/health.txt"
grep -E '^(warn|error) ' "$out/health.txt" >/dev/null && fail "start: Health has warnings"
probe messages >"$out/messages-first.txt"
quit_nv "first start"

# The second start is what a user sees from then on.
if ! start_nv; then
  fail "start: nvim did not start the second time"
  finish
fi
waitfor 60 on_start_screen && sleep 2 || fail "start: no start screen (filetype: $(probe start))"
capture start-screen

step "PHP file in tmux"
project="$HOME/laravel"
cp -R "$src/nimblevim/tests/e2e/fixtures/laravel" "$project"
file=$(grep -rl 'extends Controller' "$project/app/Http/Controllers" | sort | head -1)
send "<C-\\><C-n>:cd $project | edit $file<CR>"
waitfor 120 php_ready && sleep 3 || fail "PHP: no highlighting or no Intelephense"
echo "-- $(probe php)"
capture php
probe messages >"$out/messages.txt"
quit_nv "PHP"

finish
