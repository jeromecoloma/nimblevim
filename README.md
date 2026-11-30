# Nimble Vim

A Neovim distribution built on lazy.nvim: flat shortcuts, lean defaults, and a panel to switch modules on and off.

Status: step 5, the Nimble theme and the start-screen leaf. All 45 modules load real plugins (or Neovim's own features), switch on from the panel without a restart and list their keys in the Keys tab. The panel (`,m`) switches modules on and off, lists every key, changes settings, applies presets, shows what needs fixing, and restarts Nimble Vim into the same files. Nimble Vim has its own colour scheme, built on the logo's navy, and keeps tokyonight (with your tweaks) one setting away.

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
- `lua/nimblevim/theme/` - the colours: `palette.lua` (the Nimble colours by role), `nimble.lua` (the scheme's groups), `plugins.lua` (each plugin's groups), `tokyonight.lua` (tokyonight with your tweaks), `leaf.lua` (the start screen's text-art leaf). `colors/nimble.lua` and `lua/lualine/themes/nimble.lua` load them.

## Modules

On: on by default. Off: switch it on in the panel (`,m`, Space) or with `:NimbleOn <id>`.

| Module | Default | What it does | Main plugins |
| --- | --- | --- | --- |
| `editor.finder` | on | Find files, text, buffers, recent files, symbols, functions | telescope, live-grep-args, fzf-native |
| `editor.tree` | on | File tree; Enter asks which window when there are several | neo-tree (window picker built in) |
| `editor.syntax` | on | Highlighting, indent, text objects, jumps, grow / shrink selection, parameter swap | nvim-treesitter (main), nvim-treesitter-textobjects |
| `editor.lsp` | on | Language servers, and Mason installs every on module's tools | nvim-lspconfig, mason.nvim |
| `editor.format` | on | Format on `space f`, and on save when the setting is on (off by default) | conform.nvim |
| `editor.completion` | on | Completion menu and snippets | nvim-cmp, LuaSnip |
| `editor.editing` | on | Comment, surround, pairs, split / join | ts-comments, nvim-surround, nvim-autopairs, treesj |
| `editor.jump` | on | Jump anywhere on screen (`s`, `S`) | leap.nvim (on Codeberg) |
| `editor.multicursor` | on | Multi-cursor on the word or selection (`Ctrl-n`, Esc to finish) | multicursor.nvim |
| `editor.buffers` | on | Buffer tabs, go to buffer N, next / previous, close buffers | mini.tabline, cybu, mini.bufremove |
| `editor.session` | on | Saves the open files of a folder on quit; the start screen (`s`) or `:NimbleSession` brings them back | Neovim's own `:mksession` |
| `editor.terminal` | on | Floating terminal (`space /`, `Ctrl-/` inside to hide) | vim-floaterm |
| `editor.outline` | on | Outline sidebar (`space o`) | outline.nvim |
| `editor.remote-copy` | on | Copy through the terminal for SSH (`space y`, `space yy`) | Neovim's own OSC 52 |
| `keys.mac-option` | on | Option-key twins of the finder and buffer keys (US Mac layout) | none |
| `lang.php` | on | Intelephense (PHP 8.4), Pint, blade-formatter, Blade parsers, Laravel `gf` | blade-nav |
| `lang.web` | on | vtsls with Vue, vue_ls, Tailwind, CSS, HTML, Emmet wrap on `Ctrl-e`, prettier | emmet-language-server (no plugin) |
| `lang.python` | on | pyright, the ruff server, ruff format | none |
| `lang.dart` | on | Dart server and Flutter commands from the Flutter SDK; highlighting only without it | flutter-tools.nvim |
| `lang.rust` | on | rust-analyzer and rustfmt from your Rust toolchain | none |
| `lang.markdown` | on | marksman, prettier, markdown-toc | none |
| `lang.data` | on | Docker, docker compose, JSON and YAML servers with schemas, prettier | SchemaStore.nvim |
| `lang.shell` | on | shfmt for sh and bash, bash highlighting | none |
| `lang.lua` | on | lua_ls set up for Neovim, stylua | none |
| `git.signs` | on | Change markers, preview, blame | gitsigns |
| `git.fugitive` | off | Git commands (`:Git`, `:G`) | vim-fugitive |
| `git.diffview` | off | Diff viewer (`:DiffviewOpen`, `:DiffviewFileHistory`) | diffview-plus.nvim (maintained fork of diffview.nvim) |
| `ui.statusline` | on | Status line | lualine |
| `ui.dashboard` | on | Start screen when Nimble Vim starts with no file | alpha-nvim |
| `ui.indent` | on | Indent guides and scope, `ii` / `ai` | indent-blankline, mini.indentscope |
| `ui.messages` | on | Message popups and history (`space nl` `nh` `na` `nd`) | noice |
| `ui.breadcrumbs` | on | Breadcrumb bar at the top of each window | dropbar.nvim |
| `ui.scrollbar` | on | Scrollbar on the right of each window | nvim-scrollbar |
| `ui.colorizer` | on | Colour previews, Tailwind classes too | nvim-colorizer.lua |
| `ui.rainbow` | on | Rainbow brackets | rainbow-delimiters.nvim |
| `ui.illuminate` | on | Highlights the word under the cursor where the language server finds it | vim-illuminate |
| `tools.repl` | off | Python REPL in a float (`space rr` `rR` `rs` `rl` `rf` `rc` `rp` `rb` `rj` `rx`) | iron.nvim |
| `tools.test` | off | Run the nearest test or the file's tests with Pest (`space tn`, `space tf`) | neotest, neotest-pest |
| `tools.php-refactor` | on | PHP refactor menu and new class (`space pm`, `space pn`) | phpactor (built with Composer) |
| `tools.diagnostics-list` | off | Diagnostics list (`:Trouble diagnostics`) | trouble.nvim |
| `tools.markdown-render` | on | Renders Markdown in the buffer | render-markdown.nvim |
| `tools.tag-jump` | on | Jump to the parent, sibling or child tag (`space jp` `js` `jS` `jc`) | Neovim's own tree-sitter |
| `ai.sidekick` | off | AI tool in a terminal: Claude, Codex and others (`space aa` `ac` `as` `at` `af` `av` `ap`) | sidekick.nvim |
| `ai.copilot` | off | Copilot suggestions while typing (`Ctrl-e` accepts) | copilot.vim |
| `ai.claudecode` | off | Claude Code connects to this Neovim (`:ClaudeCode` and its commands, no keys) | claudecode.nvim |

Language modules add their servers, formatters and parsers to the plugins `editor.lsp`, `editor.format` and `editor.syntax` own, through lazy.nvim's spec merging. Switched on live, they reach those plugins without a restart. A module switched on live shows the start screen (`ui.dashboard`) only from the next start.

### What needs an outside program or an account

Mason installs the language servers and formatters itself. These come from you; Health (`,m` then `5`) says which are missing.

- Always: git, a C compiler, make, rg (fd optional), curl, unzip.
- Node.js and npm: the language servers of PHP, web, Python, Markdown and data files; Copilot.
- PHP and Composer: Pint, the phpactor build (`tools.php-refactor`) and Pest (`tools.test`, in a project with Pest).
- Python 3: ruff and the REPL (IPython is used when it is there).
- The Flutter SDK (or the Dart SDK): Dart's server and the Flutter commands.
- The Rust toolchain from rustup: rust-analyzer, rustfmt, cargo.
- `ai.copilot`: a GitHub Copilot subscription; sign in with `:Copilot setup`.
- `ai.sidekick`: the AI tools you pick (Claude Code by default), each with its own account; tmux is optional.
- `ai.claudecode`: Claude Code (`claude`) and its account.

## Panel

`,m` (or `:Nimble`) opens the panel on Modules, `,k` on Keys, `:Nimble <tab>` on any tab. Tab / Shift-Tab or 1-5 switch tabs, `/` filters as you type, `q` closes. The same keys do the same thing on every tab: Space switches or changes the row, Enter opens it (on Settings it changes it too), `d` puts it back to its default, Esc goes back from a details view.

- **Modules** - every module by group, its keys and its state: "on", "on, live" (switched on this session), "off", "off after restart". Enter shows what it needs, installs and sets.
- **Keys** - the keys that work now, by owner; `a` shows every key the registry knows, marked when it does nothing (module off, replaced by yours).
- **Settings** - colour theme, indent width, PHP version, format on save; saved in `nimble.json` and put to use at once where the setting allows.
- **Presets** - PHP / Laravel, Python, Flutter, Writing, Minimal and Defaults, plus yours from `lua/user/presets.lua`. Enter shows what a preset changes before it is applied.
- **Health** - missing tools (`i` installs), programs on your PATH, plugin updates (`u` checks), plugins gone quiet upstream, and problems with `nimble.json`, module files or keys. Also `:checkhealth nimblevim`.

Switching on happens now; switching off waits for a restart. The footer then shows `R restart (N pending)`: R saves the open files, quits, and `bin/nv` starts Nimble Vim again into them. R refuses while a file has unsaved changes, and asks for a second R while a program runs in a terminal. Started without `bin/nv`, the footer reads `N pending: quit and start again` instead. While `nimble.json` is not valid JSON the panel says so and saves nothing, so the file is never overwritten.

## Theme

Two colour schemes, one setting:

- **nimble** (the default) - Nimble Vim's own scheme, plain Lua in this repo: the logo's navy (#101a29), green strings, blue functions, purple keywords, cyan types, yellow numbers. Editor, status line, tabs, finder, file tree, panel and start screen share one family of colours. It also loads in plain Neovim: `:colorscheme nimble` with this checkout on the runtimepath.
- **tokyonight** - tokyonight (moon) with your tweaks. It is downloaded the first time you choose it.

Switch from the panel: `,m`, Settings, "Colour theme", Enter. The change shows at once, nothing waits for a restart. Or in `nimble.json`:

    { "settings": { "core": { "theme": "tokyonight" } } }

Your own highlight changes go in `lua/user/options.lua` in the starter. For the Nimble scheme, `add` takes a function of the palette and returns groups (a string is a link); they are set now and again on every `:colorscheme nimble`:

    require("nimblevim.theme").add(function(p)
      return {
        Comment = { fg = p.muted },       -- no italics
        CursorLine = { bg = p.bg_raised },
        NeoTreeNormal = "Normal",          -- the tree on the editor navy
      }
    end)

`require("nimblevim.theme.palette")` lists every colour by role; `p.mix(a, b, amount)` mixes two. For tokyonight, change its options in `lua/nimblevim/theme/tokyonight.lua`, or set groups from a `ColorScheme` autocmd in `lua/user/options.lua`.

## Start screen

With no file to open, Nimble Vim starts on the logo's leaf in text art, the name under it, and buttons for finding files, recent files, a new file, the terminal, the last session and quitting. The leaf is drawn in Unicode block elements (half and quarter blocks), in two sizes: the biggest that fits the window is used (the blank lines between the buttons go first when that makes room), and only the name when the window is very small.

## Switching modules

`:NimbleOn <id>` switches a module on now: it is saved to `nimble.json`, lazy.nvim installs and loads its plugins (and those of the modules it needs), and its keys are set, all without a restart. If that cannot be done live, the module is still saved as on and the message says to restart.

`:NimbleOff <id>` only marks the module "off after restart". Nothing is unloaded; the next start turns it off for good. A module another on module needs stays on, and the message names what needs it.

Your own options and keys go in `lua/user/options.lua` and `lua/user/keys.lua` in the starter, your presets in `lua/user/presets.lua`. They run last, so they win. `:NimbleKeys` lists every key.

## Test

    make test        # unit tests: offline, fast, no plugins needed
    make test-e2e    # e2e tests: real plugins, headless, needs the network the first time

The e2e tests run on the lazy.nvim commit the starter's `lazy-lock.json` pins (the starter clones lazy.nvim and checks that commit out). They run Nimble Vim in its own root (`${XDG_CACHE_HOME:-~/.cache}/nimblevim-e2e`, or `NIMBLE_E2E_ROOT`), so your own `~/.local/share/nimble` is not touched. One test: `tests/e2e/run.sh tests/e2e/keys.lua`. `tests/e2e/php.lua` runs on a copy of the small project in `tests/e2e/fixtures/laravel`; to run it on a real Laravel project, read only, set `NIMBLE_E2E_LARAVEL=/path/to/www`. See `tests/e2e/README.md`.
