# Nimble Vim

A Neovim setup with flat shortcuts and features you switch on and off in a panel.

Documentation, with a short replay of the editor for each feature: [jeromecoloma.github.io/nimblevim](https://jeromecoloma.github.io/nimblevim/).

## What it is

Nimble Vim is a Neovim setup with flat shortcuts: one or two keys after Space or comma, no menus to walk through. Diagnostic text shows beside the cursor's line only, format on save is off, and indent is 2 spaces (4 in PHP and Blade, as Pint writes PHP). Rust is the lead language: rust-analyzer through rustaceanvim, with clippy on save, Cargo runnables, macro expansion and error explanations on keys, crate versions in `Cargo.toml` from crates.nvim, and cargo tests in a sidebar. PHP and Laravel, the web, Python, Dart, Markdown and more are there too. Most features are modules that you switch on and off in a panel (`,m`). It is built on plain lazy.nvim, with no LazyVim underneath.

It comes in two repositories: this plugin (`nimblevim`) and a starter config ([nimblevim-starter](https://github.com/jeromecoloma/nimblevim-starter)) that loads it and holds your own settings. You clone the starter; lazy.nvim installs the plugin.

## Requirements

- Neovim 0.11.0 or newer. Nimble Vim is developed on 0.11.6.
- macOS, or Linux with glibc 2.39 or newer: Ubuntu 24.04 or Debian 13, or later. Older releases, such as Debian 12, are not supported: the tree-sitter program that Mason installs does not run there, so no syntax parsers are built (Health shows it as "does not run"), and their PHP is too old for Pint.
- A [Nerd Font](https://www.nerdfonts.com) (version 3) as your terminal's font, for example JetBrainsMono Nerd Font. Nimble Vim draws its icons with it and has no text fallback: in any other font they show as boxes or question marks. Neovim cannot see which font your terminal uses, so Health only reminds you to check it.

Needed by modules that are on by default:

| Program | Used for | Module |
| --- | --- | --- |
| git | downloads and updates plugins | always |
| a C compiler (cc, clang or gcc) | builds the syntax parsers | `editor.syntax` |
| make | builds the finder's fast sorting | `editor.finder` |
| rg (ripgrep) | searches text in files | `editor.finder` |
| curl, unzip | Mason, which installs language tools inside Nimble Vim, downloads and unpacks them with these | `editor.lsp` |

Needed only for the module that uses it. Without it, that language or tool does not work, and the rest of Nimble Vim does:

| Program | Used for | Modules |
| --- | --- | --- |
| node, npm | language servers for PHP, the web, Python, Markdown and data files; Copilot | `lang.php`, `lang.web`, `lang.python`, `lang.markdown`, `lang.data`, `ai.copilot` |
| php 8.3 or newer (on Linux with its XML extension) | Pint (PHP formatter), phpactor (PHP refactoring) and Pest (PHP tests) | `lang.php`, `tools.php-refactor`, `tools.test` |
| composer | installs Pint, builds phpactor | `lang.php`, `tools.php-refactor` |
| python3 (on Linux with venv) | installs ruff, runs the REPL | `lang.python`, `tools.repl` |

Optional. Nimble Vim works without them:

| Program | Used for | Module |
| --- | --- | --- |
| rust-analyzer, rustfmt, cargo, clippy (from rustup) | the Rust language server, formatter, runnables and tests; clippy checks each save (cargo check without it) | `lang.rust` |
| fd | lists files faster; rg is used without it | `editor.finder` |
| ipython | the REPL uses it when it is there | `tools.repl` |
| flutter or dart | the Dart language server and Flutter commands; without it Dart files get highlighting only | `lang.dart` |
| claude (Claude Code) | the AI tool Sidekick (an AI terminal beside your code) opens by default, and what Claude Code integration talks to | `ai.sidekick`, `ai.claudecode` |
| tmux | keeps Sidekick's AI sessions running | `ai.sidekick` |
| wl-clipboard or xclip (Linux only) | yanks reach the system clipboard; without one they stay inside Nimble Vim. macOS has `pbcopy` | always |

The AI modules also need an account with their service: `ai.copilot` a GitHub Copilot subscription (sign in with `:Copilot setup`), `ai.sidekick` and `ai.claudecode` the AI tool you use.

Mason installs the language servers and formatters itself, Intelephense (the PHP language server) among them.

Health (`,m` then `5`, or `:checkhealth nimblevim`) lists what is missing for the modules you have on.

## Install

Nimble Vim runs beside your normal Neovim config. It uses its own folders: `~/.config/nimble` for the config, `~/.local/share/nimble` for plugins and tools. Nothing in `~/.config/nvim` changes.

### 1. Install the programs

Leave out any program in the second table under [Requirements](#requirements) whose language you do not use.

macOS, with the Xcode command line tools (git, a C compiler, make; `xcode-select` says so when they are already installed) and [Homebrew](https://brew.sh):

    xcode-select --install
    brew install neovim ripgrep fd node php composer python
    brew install --cask font-jetbrains-mono-nerd-font

Then pick "JetBrainsMono Nerd Font" in your terminal's font settings.

Ubuntu 24.04 or Debian 13, or later (`fd-find` installs fd as `fdfind`, which Nimble Vim finds):

    sudo apt update
    sudo apt install git build-essential curl unzip ripgrep fd-find \
      nodejs npm php-cli php-xml composer python3 python3-venv

Debian and Ubuntu ship a Neovim older than 0.11. Install the Neovim project's own build instead. The first line picks the build for your machine (`x86_64` or `arm64`):

    arch=$(uname -m | sed s/aarch64/arm64/)
    curl -LO https://github.com/neovim/neovim/releases/download/v0.11.6/nvim-linux-$arch.tar.gz
    sudo tar -C /opt -xzf nvim-linux-$arch.tar.gz
    sudo ln -sf /opt/nvim-linux-$arch/bin/nvim /usr/local/bin/nvim
    nvim --version

The last line should print `NVIM v0.11.6`.

Install a Nerd Font too. Download one from [nerdfonts.com](https://www.nerdfonts.com/font-downloads), for example JetBrainsMono, unpack it into `~/.local/share/fonts`, run `fc-cache -f`, and pick it in your terminal's font settings.

### 2. Clone the starter as the `nimble` config

    mkdir -p ~/.config
    git clone https://github.com/jeromecoloma/nimblevim-starter.git ~/.config/nimble

The starter holds your settings. To keep them in a repository of your own, fork the starter and clone your fork instead (see "Make it your own" in the starter's README).

### 3. Start it

    NVIM_APPNAME=nimble nvim

The first start downloads Nimble Vim and its plugins (see [First start](#first-start)). `:q` quits.

### 4. Add the `nv` command

Nimble Vim comes with `bin/nv`, which starts Neovim with the `nimble` config and lets the panel restart Nimble Vim. It takes the same arguments as `nvim`, for example `nv README.md`. Link it into `~/.local/bin`:

    mkdir -p ~/.local/bin
    ln -s ~/.local/share/nimble/lazy/nimblevim/bin/nv ~/.local/bin/nv

Then log out and back in, and type `nv`. Debian and Ubuntu put `~/.local/bin` on your PATH when you log in, once the folder exists; a new terminal window is not enough. If `nv` is still not found (macOS does not do this), or to skip logging out, add `export PATH="$HOME/.local/bin:$PATH"` to your shell's startup file (`~/.bashrc` for bash, `~/.zshrc` for zsh) and open a new terminal.

### Use it as your main config

To start Nimble Vim as plain `nvim`, from `~/.config/nvim`:

1. If you have a `~/.config/nvim`, move it and its data out of the way first:

       mv ~/.config/nvim ~/.config/nvim.bak
       mv ~/.local/share/nvim ~/.local/share/nvim.bak

2. Link the starter there:

       ln -s ~/.config/nimble ~/.config/nvim

3. Run `nvim`.

Plugins and tools then go to `~/.local/share/nvim`, so the first start downloads them again. Your modules and settings stay shared with `~/.config/nimble`, as both are the same folder.

Started as plain `nvim`, everything works except the panel's restart: `R` cannot restart Nimble Vim and reopen your files, and the footer says "quit and start again" instead. To get `R` back, make `nvim` start it through `bin/nv` (`~/.zshrc` instead of `~/.bashrc` for zsh), then open a new terminal:

    echo "alias nvim='NVIM_APPNAME=nvim ~/.local/share/nvim/lazy/nimblevim/bin/nv'" >> ~/.bashrc

`bin/nv` itself still runs the real `nvim`.

## First start

The first start needs the network. In order:

1. The starter clones lazy.nvim, on the commit its `lazy-lock.json` pins.
2. lazy.nvim opens its window and installs Nimble Vim and the plugins of the modules that are on (about 50 with the defaults), on the versions in `lazy-lock.json`. Press `q` to close the window when it is done.
3. The start screen appears. In the background, Mason installs the language servers and formatters of every module that is on (22 with the defaults), and the syntax parsers are built.

On a fast connection the plugins took under a minute and the tools about a minute more, on macOS and on Debian alike. Everything together takes about 1 GB in `~/.local/share/nimble`. Later starts use what is there and need no network.

If you have an Intelephense licence file, the first PHP file you open after Intelephense is installed shows "Your Intelephense licence key has been activated." Press Enter. It does not come back. Intelephense reads the licence from `~/intelephense/licence.txt` or `~/.config/intelephense/global/licence.txt`; to keep it elsewhere, see `lua/user/plugins/init.lua` in the starter.

## Quick start

- `,m` opens the panel: switch modules on and off, change settings, and see in Health what is missing.
- `,k` lists the keys that work now. The full list is under [Keys](#keys).
- `Ctrl-p` finds a file, `space g` searches text in files, `space e` opens the file tree.
- `:help nimblevim` has the reference.

## The panel

`,m` (or `:Nimble`) opens the panel on Modules, `,k` on Keys, and `:Nimble <tab>` on any tab. Tab and Shift-Tab, or `1` to `5`, switch tabs. `/` filters as you type, `[` and `]` jump between groups, `?` lists every key of the tab, and `q` closes.

The list is on the left and the details of the row under the cursor on the right; `Ctrl-d` and `Ctrl-u` scroll the details, and `Ctrl-f` and `Ctrl-b` move the list a page. On Keys, and in a narrow terminal, `Ctrl-d` and `Ctrl-u` move the list half a page instead. In a narrow terminal the list takes the whole width and Enter opens the details under the row. The footer lists the keys of the tab, and shows the panel's messages until the next key.

The same keys do the same thing on every tab. Space switches or changes the row, `d` puts it back to its default.

- **Modules** (`1`): every module by group, on (a checked box) or off (an empty one); the details show its state ("on", "on, live" switched on this session, "on, needed" another module needs it, "on after restart", "off", "off after restart"), keys, what it needs, installs and sets, and its plugins. `s` opens its settings.
- **Keys** (`2`): the keys that work now, by owner. `a` shows every key Nimble Vim knows, marked when it does nothing (module off, or replaced by yours). Enter goes to the key's module.
- **Settings** (`3`): colour theme, indent width, PHP version, format on save, Sidekick's AI tool. Saved in `nimble.json` and put to use at once where the setting allows. The details show the choices and when a change takes effect. In a narrow terminal Enter opens them under the row and Space changes the setting.
- **Presets** (`4`): Rust, PHP / Laravel, Python, Flutter, Writing, Minimal and Defaults, plus yours from `lua/user/presets.lua`. The details show what a preset changes; Enter asks once, a second Enter applies it.
- **Health** (`5`): what needs a look comes first, then what is all good and what is worth knowing, each kind of check in a section that Enter opens and closes: tools (`i` installs a missing one), programs on your PATH, plugin updates (`u` checks, `U` updates), plugins with no upstream commit for a year, and problems with `nimble.json`, module files or keys. The details say what a row is, what it is for, which modules use it and what to do. `r` checks again.

Switching a module on happens now. Switching one off waits for a restart. The footer then shows `R restart (N pending)`: `R` saves the list of open files, quits, and `bin/nv` starts Nimble Vim again with them open. `R` refuses while a file has unsaved changes. While a program runs in a terminal, `R` first opens a window that lists what waits for the restart and the programs it would end: `R` there restarts, Esc goes back to the panel.

## Commands

| Command | What it does |
| --- | --- |
| `:Nimble [tab]` | Open the panel, on `modules` (default), `keys`, `settings`, `presets` or `health` |
| `:NimbleOn <id>` | Switch a module on now, and save it |
| `:NimbleOff <id>` | Switch a module off at the next start |
| `:NimbleKeys` | List every key in a split: owner, mode, key, what it does. `q` closes it |
| `:NimbleSession` | Open the files of the last session in this folder (while `editor.session` is on) |
| `:NimbleStart` | Show the start screen (while `ui.dashboard` is on) |
| `:Outline` | Open or close the outline sidebar (while `editor.outline` is on) |
| `:OutlineClose` | Close the outline sidebar |
| `:Rfinder` | Show the current file in Finder on macOS; elsewhere open its folder |

`:NimbleOn` saves the module as on in `nimble.json`, lets lazy.nvim install and load its plugins (and those of the modules it needs), and sets its keys, without a restart. If that cannot be done live, the module stays saved as on and the message says to restart.

`:NimbleOff` only marks the module "off after restart". Nothing is unloaded; the next start leaves it out. A module that another module still needs stays on, and the message names that module.

## Keys

Space is the leader: `space f` means Space, then `f`. The Module column says which module sets the key; `core` keys belong to no module and are always there. A key whose module is off does nothing. Keys marked "Neovim's own" are Neovim's defaults, and keys marked with a plugin's name, such as "nvim-cmp's own", are that plugin's; both are listed so you can find them.

The `Option` keys are for a US Mac keyboard and are set on macOS only (see [Troubleshooting](#troubleshooting)). `,k` shows the same list in Neovim, filtered to what works now.

### Panel

| Key | Mode | What it does | Module |
| --- | --- | --- | --- |
| `,m` | normal | Open the panel | `core` |
| `,k` | normal | Open the panel on Keys | `core` |

### Find

| Key | Mode | What it does | Module |
| --- | --- | --- | --- |
| `Ctrl-p` | normal | Find a file | `editor.finder` |
| `space F` | normal | Find a file, including ignored ones | `editor.finder` |
| `space g` | normal | Search text in files | `editor.finder` |
| `Shift-Option-F` | normal | Search text in files | `keys.mac-option` |
| `space b` | normal | List open buffers | `editor.finder` |
| `Shift-Option-P` | normal | List open buffers | `keys.mac-option` |
| `space h` | normal | Recent files | `editor.finder` |
| `Shift-Option-U` | normal | Recent files | `keys.mac-option` |
| `space s` | normal | Symbols in this file | `editor.finder` |
| `,f` | normal | Functions in this file | `editor.finder` |
| `Shift-Option-2` | normal | Functions in this file | `keys.mac-option` |
| `space e` or `,e` | normal | File tree | `editor.tree` |
| `space o` | normal | Outline sidebar | `editor.outline` |

### Jump

`s` jumps anywhere on screen, up or down, in any window: type some of the text there, as much as you like, and each match gets a label (a letter on a peach block after it). Type the label to go there, `enter` for the next match, `Esc` to stay. While it asks, the rest of the window is dimmed and the bottom row says what you typed, how many matches there are and the labels of the nearest. After an operator `s` is a motion: `gUs` and a label uppercases up to the match. `d`, `c` and `y` followed by `s` are surround's `ds`, `cs` and `ys`; with those, `r` acts on text elsewhere. During a `/` search, `Ctrl-s` puts labels on the matches. `f`, `F`, `t` and `T` work across lines and mark each place they would stop in the label colours; `f` again goes on to the next one, `F` back. `,` is left to Nimble Vim's own keys (`,m`, `,k` and the rest), so it does not repeat them backwards: use `F`. flash.nvim does all of this; its own keys are marked "flash's own" in the Keys tab.

| Key | Mode | What it does | Module |
| --- | --- | --- | --- |
| `s` | normal, visual, operator | Jump anywhere on screen: type some of the text there, then its label | `editor.jump` |
| `S` | normal, operator | Select a syntax node around the cursor by its label | `editor.jump` |
| `r` | operator | After an operator: act on text anywhere on screen, then come back (yr, then a motion) | `editor.jump` |
| `R` | operator, visual | Search on screen, then select a syntax node around a match by its label | `editor.jump` |
| `Ctrl-s` | command | Labels on the matches of a / search, on or off | `editor.jump` |
| `f` | normal, visual, operator | To the next character you type, across lines; f again goes on | `editor.jump` |
| `F` | normal, visual, operator | Back to the character you type, across lines; F again goes on | `editor.jump` |
| `t` | normal, visual, operator | Till the next character you type, across lines | `editor.jump` |
| `T` | normal, visual, operator | Back till the character you type, across lines | `editor.jump` |
| `;` | normal, visual, operator | Repeat the last f, F, t or T | `editor.jump` |

### Buffers

| Key | Mode | What it does | Module |
| --- | --- | --- | --- |
| `space 1` `space 2` `space 3` `space 4` `space 5` `space 6` `space 7` `space 8` `space 9` | normal | Go to buffer 1 to 9 | `editor.buffers` |
| `Option-1` `Option-2` `Option-3` `Option-4` `Option-5` `Option-6` `Option-7` `Option-8` `Option-9` | normal, visual, insert | Go to buffer 1 to 9 | `keys.mac-option` |
| `space 0` | normal | Go to the last buffer | `editor.buffers` |
| `Option-0` | normal, visual, insert | Go to the last buffer | `keys.mac-option` |
| `[b` | normal | Previous buffer | `editor.buffers` |
| `Shift-Option-[` | normal | Previous buffer | `keys.mac-option` |
| `]b` | normal | Next buffer | `editor.buffers` |
| `Shift-Option-]` | normal | Next buffer | `keys.mac-option` |
| `space q` | normal | Close this buffer | `editor.buffers` |
| `space Q` | normal | Close all buffers | `editor.buffers` |

### Code

| Key | Mode | What it does | Module |
| --- | --- | --- | --- |
| `gd` | normal | Go to definition | `editor.lsp` |
| `grr` | normal | References (Neovim's own) | `core` |
| `gri` | normal | Implementations (Neovim's own) | `core` |
| `gra` | normal, visual | Code action (Neovim's own) | `core` |
| `space rn` | normal | Rename | `editor.lsp` |
| `grn` | normal | Rename (Neovim's own) | `core` |
| `grt` | normal | Type definition (Neovim's own) | `core` |
| `K` | normal | Hover docs in a box under the line (again: go into it) | `core` |
| `space d` | normal | Show the diagnostic in a popup (`Esc` closes it) | `core` |
| `[d` | normal | Previous diagnostic, in its popup | `core` |
| `]d` | normal | Next diagnostic, in its popup | `core` |
| `space f` | normal, visual | Format | `editor.format` |
| `space lr` | normal | Restart the language server | `editor.lsp` |
| `gf` | normal | Go to file, or to the Laravel view, route, component or config under the cursor (set by blade-nav, in Laravel projects) | `lang.php` |
| `gi` | normal | Insert where you last stopped (Neovim's own) | `core` |
| `ga` | normal | Show the character code (Neovim's own) | `core` |
| `gJ` | normal | Join lines without spaces (Neovim's own) | `core` |

Rename asks for the new name in a small window under the cursor: `Enter` renames, `Esc` cancels. Code actions come as a numbered list: a digit applies one at once, `j` and `k` move, `Enter` applies the selected one, `Esc` cancels. Anything else that asks for text or a choice through Neovim (`vim.ui.input`, `vim.ui.select`) uses the same two windows, unless a plugin of yours replaces them.

Without an Intelephense licence, PHP has no rename, code actions, implementations or type definition: `space rn` and `grn` say "no matching language servers with rename capability", and `gra`, `gri` and `grt` that the method is not supported. Go to definition, references, hover, completion, symbols and diagnostics work without one. Use phpactor's menu instead (`space pm`, from `tools.php-refactor`, on by default). It shows what it can do for what is under the cursor, each with a letter:

- On a variable, `r` renames it. It asks whether to rename it in the whole file or only locally.
- On a class, method, property or constant, `r` (replace references) renames it in every file of the git tree that uses it, and lists the changes in the quickfix list. See below: it writes those files at once.
- On a class name, `p` adds its `use` line. Other entries extract a constant, generate a method or go to the type.

`r` (replace references) writes every file it changes to disk at once, the file you are in too, without asking first. Nimble Vim cannot ask for you: phpactor does the writing itself, in one step after you type the new name. `u` takes back only the change in the file you are in, and only in its buffer. Commit or stash your work first. Afterwards `git diff` shows what changed, and `git restore <file>` takes a file back. A changed file that is open in another buffer reloads when you go to it. If that buffer had unsaved changes, Neovim warns (W12): choose Load File (`u` then brings your changes back, with the old name), because OK keeps the old name in the buffer and saving it later writes the old name back. In the same menu, `m` (move the class) asks first, with phpactor's own warning, and `c` (copy the class) writes the new file and adds it to git.

### Rust

`lang.rust` sets these keys in Rust buffers once rust-analyzer is running, and in `Cargo.toml`. rustaceanvim starts rust-analyzer itself and checks each save with clippy when it is installed (`rustup component add clippy`); its popups and crates.nvim's use Nimble Vim's frame.

| Key | Mode | What it does | Module |
| --- | --- | --- | --- |
| `space cr` | normal | Rust runnables: pick a cargo target or test and run it | `lang.rust` |
| `space ce` | normal | Explain the error under the cursor (`rustc --explain`) | `lang.rust` |
| `space cm` | normal | Expand the macro under the cursor | `lang.rust` |
| `space co` | normal | Open the crate's `Cargo.toml` | `lang.rust` |
| `space cu` | normal | Update the crate under the cursor to its newest version (in `Cargo.toml`) | `lang.rust` |
| `space ci` | normal | The crate's versions, features and links in a popup (in `Cargo.toml`) | `lang.rust` |

In `Cargo.toml`, crates.nvim shows each dependency's newest version at the end of its line, completes crate names, versions and features, and offers code actions (`gra`) to update or upgrade crates. With `tools.test` on, `space tn` and `space tf` run cargo tests, and the test sidebar lists them.

### Git

| Key | Mode | What it does | Module |
| --- | --- | --- | --- |
| `]h` | normal | Next change | `git.signs` |
| `[h` | normal | Previous change | `git.signs` |
| `gp` | normal | Preview the change | `git.signs` |
| `gb` | normal | Blame this line | `git.signs` |

`gp` opens the change under the cursor in a window under the line, and the cursor's line then says who last changed it, after its end. While the window is open, `]h` and `[h` move it to the next or previous change, and `gp` again goes into it.

No key stages or throws away a single change. Put the cursor in the change and run `:Gitsigns stage_hunk` to stage it (run it again to unstage it), or `:Gitsigns reset_hunk` to throw it away. With `git.fugitive` on, `:Git` opens the status window at the top: `=` on a file shows its changes, `s` on one of them stages only that change, and `u` on a staged one unstages it.

### Editing

| Key | Mode | What it does | Module |
| --- | --- | --- | --- |
| `;;` | insert | Add `;` at the end of the line | `core` |
| `,,` | insert | Add `,` at the end of the line | `core` |
| `,v` | normal | Duplicate the line | `core` |
| `,v` | visual | Duplicate the selection | `core` |
| `,,a` | normal | Select all | `core` |
| `,,y` | normal | Copy the whole file | `core` |
| `,2` | normal | Indent this file with 2 spaces | `core` |
| `,4` | normal | Indent this file with 4 spaces | `core` |
| `>` | visual | Indent right, keeping the selection | `core` |
| `<` | visual | Indent left, keeping the selection | `core` |
| `p` | visual | Paste over the selection, keeping what was copied | `core` |
| `j` | normal | Down a screen line on wrapped text; with a count, real lines | `core` |
| `k` | normal | Up a screen line on wrapped text; with a count, real lines | `core` |
| `Ctrl-l` | insert | Step over the next character | `core` |
| `Ctrl-j` | normal | Push the line's text down, leaving an empty line above | `core` |
| `Ctrl-k` | normal | Pull the line's text back an indent step, or onto the line above | `core` |
| `q:` | normal | Quit, like `:q` (not the command-line window) | `core` |
| `Ctrl-/ Ctrl-/` or `Ctrl-_ Ctrl-_` | normal, visual | Comment the line | `editor.editing` |
| `Ctrl-/ s` or `Ctrl-_ s` | normal | Comment the sentence | `editor.editing` |
| `Ctrl-/ f` or `Ctrl-_ f` | normal | Comment the function | `editor.editing` |
| `gS` | normal | Split or join code | `editor.editing` |
| `space >` | normal | Swap a parameter right | `editor.syntax` |
| `space <` | normal | Swap a parameter left | `editor.syntax` |
| `Ctrl-e` | normal, visual | Wrap with an Emmet abbreviation | `lang.web` |
| `Ctrl-n` | normal, visual | Multi-cursor on the word or selection (see below) | `editor.multicursor` |
| `space M` | normal | Multi-cursor on every match of a pattern you type | `editor.multicursor` |
| `Ctrl-f` | visual | Replace the selection everywhere | `core` |
| `space y` | normal, visual | Copy through the terminal, for SSH | `editor.remote-copy` |
| `space yy` | normal | Copy the line through the terminal, for SSH | `editor.remote-copy` |
| `space cp` | normal | Copy this file's path | `core` |
| `space x` | normal | Open the file in its default app | `core` |
| `H` | normal | Toggle search highlight | `core` |
| `esc` | normal | Clear the search highlight (`Ctrl-[` is the same key) | `core` |

Some terminals send `Ctrl-/` as `Ctrl-_`, so both work.

`Ctrl-n` and `space M` start multi-cursor. While it runs, a panel at the right counts the selections and lists the main keys of the mode you are in, and the last character of each selection is drawn as a cursor. The main ones: `n` adds a cursor on the next match and `q` skips it, `N` and `Q` do the same backwards, `j` and `k` add one on the line below or above, `Ctrl-a` adds one on every match, `c` changes the text at every cursor, `i` and `a` type before or after it, `d` deletes it. `Esc` leaves multi-cursor; after typing, the first `Esc` goes back to the selections.

### Surround

nvim-surround's own keys, marked "surround's own" in the Keys tab. After the key, type the pair: `ysiw"` puts quotes round a word, `cs"'` changes them to single quotes, `ds'` deletes them. An opening bracket adds a space inside the pair (`ysiw(` gives `( word )`), a closing one does not (`ysiw)` gives `(word)`).

| Key | Mode | What it does | Module |
| --- | --- | --- | --- |
| `ys` | normal | Add a pair around a motion | `editor.editing` |
| `yss` | normal | Add a pair around the line | `editor.editing` |
| `yS` | normal | Add a pair around a motion, on new lines | `editor.editing` |
| `ySS` | normal | Add a pair around the line, on new lines | `editor.editing` |
| `ds` | normal | Delete a pair | `editor.editing` |
| `cs` | normal | Change a pair | `editor.editing` |
| `cS` | normal | Change a pair, putting it on new lines | `editor.editing` |
| `S` | visual | Add a pair around the selection | `editor.editing` |
| `gS` | visual | Add a pair around the selection, on new lines | `editor.editing` |
| `Ctrl-g s` | insert | Add a pair around the cursor | `editor.editing` |
| `Ctrl-g S` | insert | Add a pair around the cursor, on new lines | `editor.editing` |

### Completion

nvim-cmp sets these keys; Nimble Vim chooses what they do. The menu opens as you type, with the selected item's details in a box beside it. Where none of the below applies, `tab` and `Shift-tab` work as usual.

| Key | Mode | What it does | Module |
| --- | --- | --- | --- |
| `tab` | insert, select | Next item in the menu; after a word with no menu open, open it; expand a snippet whose name you typed, or go to the snippet's next field | `editor.completion` |
| `Shift-tab` | insert, select | Previous item in the menu, or the snippet's previous field | `editor.completion` |
| `enter` | insert | Accept the selected item; with none selected, a new line | `editor.completion` |

### Text objects and selection

Use these after an operator (`d`, `c`, `y`) or in visual mode: `daf` deletes a function, `vii` selects an indent level.

| Key | Mode | What it does | Module |
| --- | --- | --- | --- |
| `ii` | operator, visual | Inside indent level | `ui.indent` |
| `ai` | operator, visual | Around indent level | `ui.indent` |
| `io` | operator, visual | Inside if-block | `editor.syntax` |
| `ao` | operator, visual | Around if-block | `editor.syntax` |
| `if` | operator, visual | Inside function | `editor.syntax` |
| `af` | operator, visual | Around function | `editor.syntax` |
| `ic` | operator, visual | Inside class | `editor.syntax` |
| `ac` | operator, visual | Around class | `editor.syntax` |
| `im` | operator, visual | Inside method | `editor.syntax` |
| `am` | operator, visual | Around method | `editor.syntax` |
| `an` | operator, visual | Method name | `editor.syntax` |
| `ia` | operator, visual | Inside parameter | `editor.syntax` |
| `aa` | operator, visual | Around parameter | `editor.syntax` |
| `il` | operator, visual | Inside loop | `editor.syntax` |
| `al` | operator, visual | Around loop | `editor.syntax` |
| `a/` | operator, visual | Around comment | `editor.syntax` |
| `it` | operator, visual | Inside an HTML tag (Neovim's own) | `core` |
| `at` | operator, visual | Around an HTML tag (Neovim's own) | `core` |
| `ix` | operator, visual | Inside HTML attribute | `editor.syntax` |
| `ax` | operator, visual | Around HTML attribute | `editor.syntax` |
| `]f` | normal, visual, operator | Next function | `editor.syntax` |
| `[f` | normal, visual, operator | Previous function | `editor.syntax` |
| `]m` | normal, visual, operator | Next method | `editor.syntax` |
| `[m` | normal, visual, operator | Previous method | `editor.syntax` |
| `]]` | normal, visual, operator | Next class | `editor.syntax` |
| `[[` | normal, visual, operator | Previous class | `editor.syntax` |
| `v` | visual | Grow the selection to the next syntax node | `editor.syntax` |
| `V` | visual | Shrink the selection back | `editor.syntax` |

### Terminal and messages

| Key | Mode | What it does | Module |
| --- | --- | --- | --- |
| `space /` | normal | Open the floating terminal | `editor.terminal` |
| `Ctrl-/` or `Ctrl-_` | terminal | Hide the floating terminal, from inside it | `editor.terminal` |
| `space nl` | normal | Last message | `ui.messages` |
| `space nh` | normal | Message history | `ui.messages` |
| `space na` | normal | All messages | `ui.messages` |
| `space nd` | normal | Dismiss messages | `ui.messages` |

With `ui.messages` on, the command line is a box near the top of the screen, its kind in the border (Cmdline, Search, Lua, Help, Filter, Expression, or an `input()` prompt) and its icon before what you type. Tab lists its completions just under it, and messages show for a few seconds in a box at the top right.

### Tools

`tools.repl` and `tools.test` are off by default.

| Key | Mode | What it does | Module |
| --- | --- | --- | --- |
| `space pm` | normal | PHP refactor menu | `tools.php-refactor` |
| `space pn` | normal | PHP new class | `tools.php-refactor` |
| `space jp` | normal | Jump to the parent tag | `tools.tag-jump` |
| `space js` | normal | Jump to the previous sibling tag | `tools.tag-jump` |
| `space jS` | normal | Jump to the next sibling tag | `tools.tag-jump` |
| `space jc` | normal | Jump to the child tag | `tools.tag-jump` |
| `space rr` | normal | REPL: show or hide | `tools.repl` |
| `space rR` | normal | REPL: restart | `tools.repl` |
| `space rs` | normal | REPL: start | `tools.repl` |
| `space rl` | normal | REPL: send the line | `tools.repl` |
| `space rf` | normal | REPL: send the file | `tools.repl` |
| `space rc` | normal | REPL: send a motion | `tools.repl` |
| `space rc` | visual | REPL: send the selection | `tools.repl` |
| `space rp` | normal | REPL: send the paragraph | `tools.repl` |
| `space rb` | normal | REPL: send the block | `tools.repl` |
| `space rj` | normal | REPL: send the block and move on | `tools.repl` |
| `space rx` | normal | REPL: clear | `tools.repl` |
| `space tn` | normal | Run the nearest test | `tools.test` |
| `space tf` | normal | Run this file's tests | `tools.test` |
| `space ts` | normal | Test sidebar | `tools.test` |

### AI

All AI modules are off by default. On Linux the Copilot `Option` keys are `Alt`. While a Copilot suggestion shows, the bottom row lists the keys to accept or dismiss it.

| Key | Mode | What it does | Module |
| --- | --- | --- | --- |
| `space aa` | normal | AI assistant: show or hide | `ai.sidekick` |
| `space ac` | normal | AI assistant: Claude | `ai.sidekick` |
| `space as` | normal | AI assistant: pick a tool | `ai.sidekick` |
| `space at` | normal, visual | AI assistant: send this | `ai.sidekick` |
| `space af` | normal | AI assistant: send the file | `ai.sidekick` |
| `space av` | visual | AI assistant: send the selection | `ai.sidekick` |
| `space ap` | normal, visual | AI assistant: pick a prompt | `ai.sidekick` |
| `Ctrl-e` | insert | Copilot: accept the suggestion | `ai.copilot` |
| `Ctrl-]` | insert | Copilot: dismiss the suggestion | `ai.copilot` |
| `Option-]` | insert | Copilot: next suggestion | `ai.copilot` |
| `Option-[` | insert | Copilot: previous suggestion | `ai.copilot` |
| `Option-\` | insert | Copilot: ask for a suggestion | `ai.copilot` |
| `Option-right` | insert | Copilot: accept one word | `ai.copilot` |
| `Option-Ctrl-right` | insert | Copilot: accept one line | `ai.copilot` |

`ai.claudecode` has no keys: use `:ClaudeCode` and its other commands.

## Modules

On: on by default. Off: switch it on in the panel (`,m`, then Space) or with `:NimbleOn <id>`. The panel lists modules by name (`tools.repl` is "Python REPL"); its `/` filter finds them by id too.

| Module | Default | What it does | Main plugins |
| --- | --- | --- | --- |
| `editor.finder` | on | Find files, text, buffers, recent files, symbols, functions | telescope, live-grep-args, fzf-native |
| `editor.tree` | on | File tree; Enter asks which window when there are several, and the tree closes once the file is open; `a` adds a file, or a folder when the name ends with `/`; `A` adds a folder | neo-tree |
| `editor.syntax` | on | Highlighting, indent, text objects, jumps, grow and shrink the selection, swap parameters | nvim-treesitter, nvim-treesitter-textobjects |
| `editor.lsp` | on | Language servers; Mason installs every running module's tools | nvim-lspconfig, mason.nvim |
| `editor.format` | on | Format on `space f`, and on save when that setting is on (off by default) | conform.nvim |
| `editor.completion` | on | Completion menu and snippets | nvim-cmp, LuaSnip |
| `editor.editing` | on | Comment, surround, pairs, split and join | ts-comments, nvim-surround, nvim-autopairs, treesj |
| `editor.jump` | on | Jump anywhere on screen (`s`): some characters, then the label of the match; select syntax nodes (`S`), act elsewhere after an operator (`r`), labels on `f` and `t` | flash.nvim |
| `editor.multicursor` | on | Multi-cursor on the word, the selection or a pattern, with a panel of its keys | multicursors.nvim (Nimble Vim's fork), hydra.nvim |
| `editor.buffers` | on | Numbered files in the top bar, go to buffer N, next and previous with a short list of the open files, close buffers | mini.bufremove |
| `editor.session` | on | Saves the open files of a folder when you quit; the start screen or `:NimbleSession` brings them back | Neovim's own `:mksession` |
| `editor.terminal` | on | Floating terminal; the shell keeps running while it is hidden | Neovim's own terminal |
| `editor.outline` | on | Outline sidebar: the file's symbols from its language server (Markdown headings from the file), the one under the cursor marked | none, Nimble Vim's own |
| `editor.remote-copy` | on | Copy through the terminal, for SSH | Neovim's own OSC 52 |
| `keys.mac-option` | on | Option-key twins of the finder and buffer keys, for a US Mac layout; set on a Mac and on a Linux host reached over SSH from a Mac, nothing elsewhere | none |
| `lang.rust` | on | rust-analyzer (clippy on save), runnables, macro expansion and error explanations, rustfmt; crate versions, completion and updates in `Cargo.toml` | rustaceanvim, crates.nvim |
| `lang.php` | on | Intelephense (PHP 8.4), Pint, blade-formatter, Blade parsers, Laravel `gf` | blade-nav |
| `lang.web` | on | vtsls with Vue, vue_ls, Tailwind, CSS, HTML, Emmet wrap on `Ctrl-e`, prettier | none |
| `lang.python` | on | pyright, the ruff server, ruff format | none |
| `lang.dart` | on | Dart server and Flutter commands from the Flutter SDK; highlighting only without it | flutter-tools.nvim |
| `lang.markdown` | on | marksman, prettier, markdown-toc | none |
| `lang.data` | on | Docker, docker compose, JSON and YAML servers with schemas, prettier | SchemaStore.nvim |
| `lang.shell` | on | shfmt for sh and bash, bash highlighting | none |
| `lang.lua` | on | lua_ls set up for Neovim, stylua | none |
| `git.signs` | on | Change markers, preview, blame | gitsigns |
| `git.fugitive` | off | Git commands (`:Git`, `:G`) | vim-fugitive |
| `git.diffview` | off | Diff viewer (`:DiffviewOpen`, `:DiffviewFileHistory`) | diffview-plus.nvim |
| `ui.statusline` | on | Status line: the mode, a macro being recorded, branch, changes, errors and warnings and position in the top bar; there is no bottom status line | none |
| `ui.dashboard` | on | Start screen when Nimble Vim starts with no file: the files last opened in this folder (`1` to `5` open them), the folder's git branch and changes, plugin updates waiting | none |
| `ui.indent` | on | A guide on the block the cursor is in, `ii` and `ai` | mini.indentscope |
| `ui.messages` | on | Message popups and history | noice |
| `ui.breadcrumbs` | on | Path row at the top of each window, with an empty row under it | dropbar.nvim |
| `ui.scrollbar` | on | Scrollbar on the right of each window, with marks for search matches, changed lines and diagnostics | nvim-scrollbar |
| `ui.colorizer` | on | Colour previews, Tailwind classes too | nvim-colorizer.lua |
| `ui.rainbow` | on | Rainbow brackets | rainbow-delimiters.nvim |
| `ui.illuminate` | on | Highlights the word under the cursor where the language server finds it | vim-illuminate |
| `tools.repl` | off | Python REPL beside the file | iron.nvim |
| `tools.test` | off | Run the nearest test or the file's tests with cargo (with `lang.rust`) or Pest; a sidebar with the tests and their results (`r` run, `o` output, `i` go to test, `J` next failed, `w` watch, `enter` expand), pass and fail marks in the test file's gutter, a failed test's output in a frame | neotest, rustaceanvim, neotest-pest |
| `tools.php-refactor` | on | PHP refactor menu and new class | phpactor (built with Composer) |
| `tools.diagnostics-list` | off | Diagnostics list (`:Trouble diagnostics`) | trouble.nvim |
| `tools.markdown-render` | on | Renders Markdown in the buffer | render-markdown.nvim |
| `tools.tag-jump` | on | Jump to the parent, sibling or child tag | Neovim's own tree-sitter |
| `ai.sidekick` | off | AI tool in a terminal: Claude, Codex and others | sidekick.nvim |
| `ai.copilot` | off | Copilot suggestions while typing | copilot.vim |
| `ai.claudecode` | off | Claude Code connects to this Neovim (`:ClaudeCode` and its commands) | claudecode.nvim |

Some modules need others and keep them on: every `lang.*` module needs `editor.lsp` and `editor.syntax`, `lang.php` also `editor.format`, `tools.php-refactor` needs `lang.php`, and `editor.editing`, `tools.markdown-render`, `tools.tag-jump` and `tools.test` need `editor.syntax`.

A module switched on live shows the start screen (`ui.dashboard`) only from the next start. To write a module of your own, see `:help nimblevim-module-format`.

## Configuration

What is yours lives in the starter folder, `~/.config/nimble`:

- `nimble.json`: which modules are on, and your settings. The panel writes it. See [Settings and nimble.json](#settings-and-nimblejson).
- `lua/user/`: your own options, keys, plugins and presets. See [Your own keys, options, plugins and presets](#your-own-keys-options-plugins-and-presets).
- `lazy-lock.json`: the versions of Nimble Vim and of every plugin. See [Updating](#updating).

## Settings and nimble.json

| Setting | Choices | Default | Where it applies |
| --- | --- | --- | --- |
| Colour theme | nimble, tokyonight | nimble | at once |
| Gutter fits its icons | yes, no | yes | at once; with yes the gutter's 2 cells for a problem's icon or a test's pass or fail are there only while the file has one, so the code moves 2 cells when the first comes or the last goes |
| Indent width | 2, 4 | 2 | at once; PHP and Blade files use 4, and a file type or `.editorconfig` may set its own |
| Format on save (`editor.format`) | yes, no | no | at once |
| PHP version (`lang.php`) | 8.2, 8.3, 8.4, 8.5 | 8.4 | at once, for Intelephense |
| AI tool (`ai.sidekick`) | ask, claude, codex, gemini, copilot, opencode, cursor, aider, crush, grok, qwen, amazon_q, pi | claude | at once |

Change them in the panel's Settings tab. They are saved in `nimble.json` in the config folder, with your module choices. That file holds only what differs from the defaults, so `{}` means everything is at its default:

    {
      "modules": { "tools.repl": true, "lang.dart": false },
      "settings": {
        "core": { "theme": "tokyonight", "indent_width": 4 },
        "lang.php": { "php_version": "8.3" }
      }
    }

You can edit it by hand while Nimble Vim is closed. `:help nimblevim-nimble.json` has the full format.

## Themes

Two colour schemes, one setting:

- **nimble** (the default): Nimble Vim's own scheme on a dark navy background (#19212f), with green strings, blue functions, purple keywords, cyan types and yellow numbers. It also loads in plain Neovim with this checkout on the runtimepath: `:colorscheme nimble`.
- **tokyonight**: tokyonight (moon) with Nimble Vim's tweaks. It is downloaded the first time you choose it.

Switch in the panel (`,m`, Settings, "Colour theme", Space) or in `nimble.json` (`"core": { "theme": "tokyonight" }`). The change shows at once.

To change Nimble's colours, add groups from `lua/user/options.lua` in the starter. `add` takes a function of the palette and returns groups; a string is a link. They are set now and again on every `:colorscheme nimble`:

    require("nimblevim.theme").add(function(p)
      return {
        Comment = { fg = p.muted },
        CursorLine = { bg = p.bg_raised },
        NeoTreeNormal = "Normal",
      }
    end)

`require("nimblevim.theme.palette")` lists every colour by role; `p.mix(a, b, amount)` mixes two; `require("nimblevim.theme").color(role)` gives one role's colour under the scheme in use. Under tokyonight these groups are not set: use a `ColorScheme` autocmd in `lua/user/options.lua` instead.

## Your own keys, options, plugins and presets

Your own things go in the starter, under `lua/user/`. Nimble Vim reads these files and never writes them, so an update does not touch them.

- `lua/user/options.lua`: options and autocmds. It runs after Nimble Vim's options, so it wins. Example: `vim.opt.relativenumber = false`.
- `lua/user/keys.lua`: returns a list of keys, in the same shape as a module's keys. They are set last and replace Nimble Vim keys. The Keys tab marks a replaced key. Example: `{ "n", "<leader>xx", "<cmd>echo 'hi'<cr>", desc = "Say hi" }`. `desc` is required.
- `lua/user/plugins/`: your own plugins, as lazy.nvim specs.
- `lua/user/presets.lua`: your own presets for the Presets tab, each with `name`, `desc`, `on` and `off` lists. A preset with the name of a built-in one replaces it.

Each file has an example in a comment. `:help nimblevim-user` has the details.

## Updating

lazy.nvim installs Nimble Vim like any other plugin, and the starter's `lazy-lock.json` pins its version, so it updates along with the plugins.

The starter clone holds your changes. Nimble Vim saves your modules and settings in its `nimble.json`, and lazy.nvim writes plugin versions to its `lazy-lock.json`. A plain start leaves `lazy-lock.json` as the starter's: lazy.nvim rewrites only the pins of plugins it has installed, and keeps those of modules that are off and of plugins your machine has no use for, such as flutter-tools.nvim without Flutter. Once the starter changes a file you changed too, a plain `git pull` stops with "Your local changes to the following files would be overwritten by merge". Commit your changes first, then pull:

    cd ~/.config/nimble
    git add -A
    git commit -m "My Nimble Vim settings"
    git pull --no-rebase

If git says there is nothing to commit, go on with the pull. The first time you commit, git may ask who you are. Tell it, then commit again:

    git config --global user.name "Your Name"
    git config --global user.email "you@example.com"

If the pull reports a conflict in `lazy-lock.json`, take the starter's plugin versions and finish the merge:

    git checkout --theirs lazy-lock.json
    git commit -am "Take the starter's plugin versions"

A conflict in `nimble.json` or in `lua/user/` is between your change and the starter's: edit the file to keep what you want, then run `git commit -am "Merge the starter"`. To keep your changes in a repository of your own, see "Make it your own" in the starter's README.

Then restart Nimble Vim and run `:Lazy restore`, which moves Nimble Vim and the plugins to the versions in the starter's `lazy-lock.json`.

`:Lazy update` (or `U` in the Health tab) moves Nimble Vim and the plugins to their newest versions instead, and writes those versions to `lazy-lock.json` in your starter folder. Mason's tools update from `:Mason` (`U` updates all).

## Troubleshooting

**No network on the first start.** The starter cannot clone lazy.nvim and stops with "Failed to clone lazy.nvim". If lazy.nvim is there but the plugins cannot be downloaded, lazy.nvim's window marks each one "clone failed", and Neovim shows an error for each plugin it could not load ("Plugin neo-tree.nvim is not installed") with "Press ENTER or type command to continue". Press Enter until the errors stop (about ten times), then `q` closes lazy.nvim's window. Nimble Vim runs without those plugins; `:messages` says how many. When you are online, run `:Lazy install`, or simply start again.

**A program is missing.** Open Health (`,m` then `5`) or run `:checkhealth nimblevim`. It lists the programs the modules you have on need, and the language tools Mason could not install. Install the program, then restart. On a missing tool, `i` in the Health tab tries again; `:MasonLog` says why it failed.

**Option keys type characters instead.** The `Option` keys need the terminal to send Option as a normal key, not as Meta. In Terminal.app, turn off "Use Option as Meta key" (Settings, Profiles, Keyboard). In iTerm2, set the Option keys to "Normal" (Settings, Profiles, Keys). Copilot's `Option` keys work the other way round: they need Option sent as Meta. The twins map on a Mac, and on a Linux host reached over SSH from a Mac (Neovim sees `SSH_CONNECTION`, `SSH_CLIENT` or `SSH_TTY`); on Linux they map nothing otherwise. Over SSH the Mac terminal settings above still apply. The twins assume a US layout. On another layout some of these characters are ordinary typing (for example `£`), so switch `keys.mac-option` off.

**nimble.json is broken.** If it is not valid JSON, Nimble Vim warns, uses every default, and saves nothing until you fix it, so it never overwrites your file. The panel shows the problem in its footer. Fix the file, or delete it to go back to the defaults.

**Restart does not restart.** The panel's `R` needs Nimble Vim started with `bin/nv`. See [Add the `nv` command](#4-add-the-nv-command), or [Use it as your main config](#use-it-as-your-main-config) for `nvim`.

**Health warns about plugins that have gone quiet.** Health and `:checkhealth nimblevim` warn about a plugin with no upstream commit for a year. The warnings for nvim-cmp's sources, noice.nvim, multicursors.nvim and hydra.nvim end in "kept:" and say why Nimble Vim keeps them; there is nothing for you to do. The Flutter SDK, the Rust tools and a clipboard tool show as missing but optional until you install them.

**A module file or key is wrong.** Health lists module files that did not load and why, and keys that collide.

## Running the tests

From the nimblevim checkout:

    make test          # unit tests: offline, fast, no plugins needed
    make test-e2e      # real plugins, headless; needs the network the first time
    make test-linux    # installs and tests on a clean Debian machine in Docker

The e2e tests run in their own folder (`${XDG_CACHE_HOME:-~/.cache}/nimblevim-e2e`, or `NIMBLE_E2E_ROOT`), so your own `~/.local/share/nimble` is not touched. They expect the starter beside this checkout (`../nimblevim-starter`), or in `NIMBLEVIM_STARTER`. One test: `tests/e2e/run.sh tests/e2e/keys.lua`. See `tests/e2e/README.md`.

## Developing

To work on Nimble Vim, clone both repositories side by side (the e2e tests look for the starter there), link that starter as the config in place of `~/.config/nimble` (move yours out of the way first), and start Nimble Vim with the checkout's own `bin/nv`:

    mkdir -p ~/src && cd ~/src
    git clone https://github.com/jeromecoloma/nimblevim.git
    git clone https://github.com/jeromecoloma/nimblevim-starter.git
    ln -s ~/src/nimblevim-starter ~/.config/nimble
    ~/src/nimblevim/bin/nv

Started from a checkout, `bin/nv` sets `NIMBLEVIM_DEV` to it, and the starter loads Nimble Vim from there instead of from the copy lazy.nvim installed. lazy.nvim leaves the checkout alone on `:Lazy update`, and keeps Nimble Vim's pin in `lazy-lock.json` as it was.

- `lua/nimblevim/init.lua`: `setup()`, the commands, and loading `lua/user/`.
- `lua/nimblevim/config/`: editor options, the core settings, autocmds.
- `lua/nimblevim/keys/`: the key registry (declare, apply, clash check) and the core keys no module owns.
- `lua/nimblevim/modules/`: the loader (`init.lua`), live switch-on (`live.lua`), and one file per module at `<group>/<name>.lua`.
- `lua/nimblevim/state.lua`: reads and writes `nimble.json`.
- `lua/nimblevim/panel/`: the panel frame (`init.lua`) and one file per tab. `health.lua` beside it holds the checks the Health tab and `:checkhealth` share; `presets.lua` the built-in presets.
- `lua/nimblevim/util/`: code modules share (finder pickers, LSP setup, Mason installs, tree-sitter).
- `lua/nimblevim/theme/`: `palette.lua` (colours by role), `nimble.lua` (the scheme's groups), `plugins.lua` (each plugin's groups), `tokyonight.lua`, `leaf.lua` (the start screen's text-art leaf). `colors/nimble.lua` loads them.
- `doc/nimblevim.txt`: the help file. `tests/docs.lua` checks that this README and the help file name the same commands, modules and keys as the code (add a key to a module and `make test` fails until the key table here lists it), and that `tests/linux/Dockerfile` installs exactly the Debian packages and the Neovim version the install steps name.
- Language modules add their servers, formatters and parsers to the plugins `editor.lsp`, `editor.format` and `editor.syntax` own, through lazy.nvim's spec merging, so a language switched on live reaches them without a restart.

## Contributing

Issues and pull requests are welcome: open them at [https://github.com/jeromecoloma/nimblevim/issues](https://github.com/jeromecoloma/nimblevim/issues) and [https://github.com/jeromecoloma/nimblevim/pulls](https://github.com/jeromecoloma/nimblevim/pulls). Changes to the starter config go to [nimblevim-starter](https://github.com/jeromecoloma/nimblevim-starter).

Before you open a pull request, run the tests from your checkout (see [Running the tests](#running-the-tests)):

    make test
    make test-e2e

`make test` also checks that this README and the help file name the same keys, commands and modules as the code, so a new key needs a row in the key map too.

## Licence

MIT. See [LICENSE](LICENSE).
