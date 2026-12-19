# e2e tests

Real Nimble Vim, real plugins, headless. Needs the network the first time; `make test` stays offline and does not run these.

    make test-e2e                                   # every tests/e2e/*.lua
    NIMBLE_E2E_ROOT=/some/dir tests/e2e/run.sh tests/e2e/smoke.lua

- Root: `$NIMBLE_E2E_ROOT`, else `${XDG_CACHE_HOME:-$HOME/.cache}/nimblevim-e2e`. Config, data, state and cache all live under it and are kept between runs, so plugins and Mason tools download once. Give each parallel builder its own root.
- lazy.nvim: the commit the starter's `lazy-lock.json` pins. The starter checks it out when it clones lazy.nvim; in a root kept from before, the harness moves lazy.nvim to that commit first.
- Config: a fresh copy of the starter (`../nimblevim-starter`, or `$NIMBLEVIM_STARTER`) at `<root>/config/nimble` for every test. Tests see the starter's path in `$NIMBLEVIM_STARTER`. `NIMBLEVIM_DEV` points at this checkout.
- `nimble.json`: `<test>.json` beside the test if there is one, else `{}`.
- Each test runs in its own nvim, after VimEnter. The harness fires `UIEnter` first, as a real UI does, so lazy.nvim's `VeryLazy` has run.
- Output: the test's `ok`/`FAIL` lines, then `PASS <name>`. On failure the full nvim output (lazy's install log included) follows. Logs stay in `<root>/logs/`.
- `all_modules.lua` starts with all 45 modules off and switches each one on from the panel; `all_on.lua` starts with all 45 on (start screen, session, panel restart, every plugin's keys, Health, startup time). On a fresh root they download every plugin and Mason tool.
- `lock_file.lua` checks that a lock write keeps the pins of plugins that are not installed, then installs the starter from GitHub into `<root>/lk` (Nimble Vim on its pinned commit, not this checkout) and starts it twice: `lazy-lock.json` must stay byte for byte the starter's. It downloads every default plugin on each run.
- Keep the root path short: some plugins have deep file paths, and Neovim's Lua cache fails with ENAMETOOLONG under a long root.
- Stops at the first failing test. Timeout per test: `NIMBLE_E2E_TIMEOUT` seconds (default 300), exit code 124.
- A test that returns without error passes; a Lua error fails it.

## helper

    local t = require("e2e.helper")

- `t.check(name, ok, detail)` - `ok` line, or `FAIL` and exit 1.
- `t.fail(name, detail)` - fail now.
- `t.wait(ms, predicate, interval?)` - `vim.wait`; errors in the predicate count as false. Returns true or false.
- `t.edit(path)` - `:edit`, returns the buffer.
- `t.keys(str)` - typed keys with mappings and termcodes (`"<leader>f"`, `"<Esc>"`), run now.
- `t.wait_lazy(ms?)` - until lazy.nvim has nothing left to install or build. Returns ok, pending names.
- `t.lazy_pending()` - those names.
- `t.wait_mason(name, ms?)` / `t.mason_installed(name)` - a Mason package is installed and not installing.
- `t.key_conflicts()` - after plugins have loaded: the Nimble keys a plugin replaced, and plugin keys that start with a Nimble key. Two lists of lines; `keys.lua` and `all_on.lua` expect both empty.
- `t.bar()`, `t.winbar(win?)`, `t.gutter(lnum, win?)` - the top bar, a window bar, a line's gutter as drawn: `{ text, at(col) }`, `at` giving the group of a 0-based cell.
- `t.cell(row, col)` - a screen cell (0-based) as drawn: `{ char, fg, bg, bold, groups, win }`. Floats first, highest first, borders included; then the top bar, window bars, gutters and text. Text rows count from the first line shown, under the empty row above it, without wrapping, folds or other virtual lines.
- `t.text_cell(win, lnum, vcol)` - the same for a buffer cell of a window.
- `t.hex(group, attr?)` - a group's `"#rrggbb"`, links followed; attr `"fg"` (default), `"bg"` or `"sp"`.
- `t.done()` - pass and quit 0. Called for you when the test file returns.
- `t.root`, `t.repo`, `t.name` - the e2e root, this checkout, the test name.
