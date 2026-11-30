# Nimble Vim

A Neovim distribution built on lazy.nvim: flat shortcuts, lean defaults, and a panel to switch modules on and off.

Status: step 3, the panel. The step 2 core modules load real plugins, and the panel (`,m`) switches modules on and off, lists every key, changes settings, applies presets, shows what needs fixing, and restarts Nimble Vim into the same files. The modules that start off (REPL, tests, AI, diff viewer and the rest) are declared with their keys but load no plugins until step 4; their keys show as "not built yet".

## Run it from this checkout

Nimble Vim runs beside your normal Neovim config. It uses its own config and data folders (`~/.config/nimble`, `~/.local/share/nimble`).

1. Link the starter as the `nimble` config: `ln -s /path/to/nimblevim-starter ~/.config/nimble`
2. Start it: `bin/nv`

`bin/nv` sets `NVIM_APPNAME=nimble` and points `NIMBLEVIM_DEV` at this checkout.

## Layout

- `lua/nimblevim/config/` - editor options and autocmds.
- `lua/nimblevim/keys/` - the key registry (declare, apply, clash check) and the core keys no module owns.
- `lua/nimblevim/modules/` - the loader, and one file per module at `<group>/<name>.lua`.
- `lua/nimblevim/state.lua` - reads and writes `nimble.json`, which stores only what differs from the defaults.
- `lua/nimblevim/panel/` - the panel: the frame (`init.lua`) and one file per tab. `health.lua` holds the checks the Health tab and `:checkhealth` share; `presets.lua` the built-in presets.
- `lua/nimblevim/util/` - code shared by modules (finder pickers, LSP setup, Mason installs, tree-sitter).
- `lua/nimblevim/theme/` - the interim colour scheme (tokyonight, moon).

## Built modules

| Module | What it does | Main plugins |
| --- | --- | --- |
| `editor.finder` | Find files, text, buffers, recent files, symbols, functions | telescope, live-grep-args, fzf-native |
| `editor.tree` | File tree | neo-tree, nvim-window-picker |
| `editor.syntax` | Highlighting, indent, text objects, jumps, grow / shrink selection, parameter swap | nvim-treesitter (main), nvim-treesitter-textobjects |
| `editor.lsp` | Language servers, and Mason installs every on module's tools | nvim-lspconfig, mason.nvim |
| `editor.format` | Format on `<leader>f`, and on save when the setting is on (off by default) | conform.nvim |
| `editor.completion` | Completion menu and snippets | nvim-cmp, LuaSnip |
| `editor.editing` | Comment, surround, pairs, split / join | ts-comments, nvim-surround, nvim-autopairs, treesj |
| `editor.buffers` | Buffer tabs, go to buffer N, close buffers | bufferline, cybu, mini.bufremove |
| `git.signs` | Change markers, preview, blame | gitsigns |
| `lang.php` | Intelephense (PHP 8.4), Pint, blade-formatter, Blade parsers, Laravel `gf` | blade-nav |
| `lang.web` | vtsls with Vue, vue_ls, Tailwind, CSS, HTML, Emmet, prettier | nvim-emmet |
| `editor.jump` | Jump anywhere on screen (`s`, `S`) | leap.nvim (now on Codeberg) |
| `editor.multicursor` | Multi-cursor on the word or selection (`Ctrl-n`, Esc to finish) | multicursor.nvim |
| `editor.outline` | Outline sidebar (`space o`) | outline.nvim |
| `editor.remote-copy` | Copy through the terminal for SSH (`space y`, `space yy`) | Neovim's own OSC 52 |
| `editor.terminal` | Floating terminal (`space /`, `Ctrl-/` inside to hide) | vim-floaterm |
| `ui.indent` | Indent guides and scope, `ii` / `ai` | indent-blankline, mini.indentscope |
| `ui.messages` | Message popups and history (`space nl` `nh` `na` `nd`) | noice, nvim-notify |
| `keys.mac-option` | Option-key twins of the finder and buffer keys (US Mac layout) | none |

Language modules add their servers, formatters and parsers to the plugins `editor.lsp`, `editor.format` and `editor.syntax` own, through lazy.nvim's spec merging. Switched on live, they reach those plugins without a restart.

## Panel

`,m` (or `:Nimble`) opens the panel on Modules, `,k` on Keys, `:Nimble <tab>` on any tab. Tab / Shift-Tab or 1-5 switch tabs, `/` filters as you type, `q` closes. The same keys do the same thing on every tab: Space switches or changes the row, Enter opens it (on Settings it changes it too), `d` puts it back to its default, Esc goes back from a details view.

- **Modules** - every module by group, its keys and its state: "on", "on, live" (switched on this session), "off", "off after restart". Enter shows what it needs, installs and sets.
- **Keys** - every key the registry knows, by owner, marked when it does nothing yet (module off, not built yet, replaced by yours).
- **Settings** - PHP version, format on save, indent width; saved in `nimble.json` and put to use at once where the setting allows.
- **Presets** - PHP / Laravel, Python, Flutter, Writing, Minimal and Defaults, plus yours from `lua/user/presets.lua`. Enter shows what a preset changes before it is applied.
- **Health** - missing tools (`i` installs), programs on your PATH, plugin updates (`u` checks), plugins gone quiet upstream, and problems with `nimble.json`, module files or keys. Also `:checkhealth nimblevim`.

Switching on happens now; switching off waits for a restart. The footer then shows `R restart (N pending)`: R saves the open files, quits, and `bin/nv` starts Nimble Vim again into them. R refuses while a file has unsaved changes, and asks for a second R while a program runs in a terminal. Without `bin/nv` it says to quit and start again. While `nimble.json` is not valid JSON the panel says so and saves nothing, so the file is never overwritten.

## Switching modules

`:NimbleOn <id>` switches a module on now: it is saved to `nimble.json`, lazy.nvim installs and loads its plugins (and those of the modules it needs), and its keys are set, all without a restart. If that cannot be done live, the module is still saved as on and the message says to restart.

`:NimbleOff <id>` only marks the module "off after restart". Nothing is unloaded; the next start turns it off for good. A module another on module needs stays on, and the message names what needs it.

Your own options and keys go in `lua/user/options.lua` and `lua/user/keys.lua` in the starter, your presets in `lua/user/presets.lua`. They run last, so they win. `:NimbleKeys` lists every key.

## Test

    make test        # unit tests: offline, fast, no plugins needed
    make test-e2e    # e2e tests: real plugins, headless, needs the network the first time

The e2e tests run on the lazy.nvim commit the starter's `lazy-lock.json` pins (the starter clones lazy.nvim and checks that commit out). They run Nimble Vim in its own root (`${XDG_CACHE_HOME:-~/.cache}/nimblevim-e2e`, or `NIMBLE_E2E_ROOT`), so your own `~/.local/share/nimble` is not touched. One test: `tests/e2e/run.sh tests/e2e/keys.lua`. `tests/e2e/php.lua` runs on a copy of the small project in `tests/e2e/fixtures/laravel`; to run it on a real Laravel project, read only, set `NIMBLE_E2E_LARAVEL=/path/to/www`. See `tests/e2e/README.md`.
