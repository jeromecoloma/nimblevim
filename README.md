# Nimble Vim

A Neovim distribution built on lazy.nvim: flat shortcuts, lean defaults, and a panel to switch modules on and off.

Status: step 2, lean core modules. On top of the step 1 core, these modules now load real plugins: finder, file tree, syntax and text objects, language servers and tool installer, formatting, completion and snippets, comment / surround / pairs / split-join, buffer tabs, git change markers, PHP / Laravel / Blade, web (JS, TS, Vue, Tailwind, CSS, HTML), and the modules that own the rest of the key map: jump, multi-cursor, outline, copy over SSH, floating terminal, indent guides and text objects, message popups, and the Option-key twins. Every key in the plan's map works except the "Only when the module is on" group (REPL, AI, tests, PHP refactor, tag jumps), which comes with those modules in step 4, and the panel keys `,m` `,k` of step 3. The other modules declare their keys but load no plugins yet.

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
- `lua/nimblevim/util/` - code shared by modules (finder pickers, LSP setup, Mason installs, tree-sitter).
- `lua/nimblevim/theme/` - the interim colour scheme (tokyonight, moon).

## Built modules

| Module | What it does | Main plugins |
| --- | --- | --- |
| `editor.finder` | Find files, text, buffers, recent files, symbols, functions | telescope, live-grep-args, fzf-native |
| `editor.tree` | File tree | neo-tree, nvim-window-picker |
| `editor.syntax` | Highlighting, indent, text objects, jumps, grow / shrink selection, parameter swap | nvim-treesitter (main), nvim-treesitter-textobjects |
| `editor.lsp` | Language servers, and Mason installs every on module's tools | nvim-lspconfig, mason.nvim |
| `editor.format` | Format on `<leader>f` (not on save) | conform.nvim |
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

## Switching modules

`:NimbleOn <id>` switches a module on now: it is saved to `nimble.json`, lazy.nvim installs and loads its plugins (and those of the modules it needs), and its keys are set, all without a restart. If that cannot be done live, the module is still saved as on and the message says to restart.

`:NimbleOff <id>` only marks the module "off after restart". Nothing is unloaded; the next start turns it off for good. A module another on module needs stays on, and the message names what needs it.

Your own options and keys go in `lua/user/options.lua` and `lua/user/keys.lua` in the starter. They run last, so they win. `:NimbleKeys` lists every key.

## Test

    make test        # unit tests: offline, fast, no plugins needed
    make test-e2e    # e2e tests: real plugins, headless, needs the network the first time

The e2e tests run Nimble Vim in its own root (`${XDG_CACHE_HOME:-~/.cache}/nimblevim-e2e`, or `NIMBLE_E2E_ROOT`), so your own `~/.local/share/nimble` is not touched. One test: `tests/e2e/run.sh tests/e2e/keys.lua`. `tests/e2e/php.lua` runs on a copy of the small project in `tests/e2e/fixtures/laravel`; to run it on a real Laravel project, read only, set `NIMBLE_E2E_LARAVEL=/path/to/www`. See `tests/e2e/README.md`.
