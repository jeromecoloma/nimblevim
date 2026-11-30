# Nimble Vim

A Neovim distribution built on lazy.nvim: flat shortcuts, lean defaults, and a panel to switch modules on and off.

Status: step 1, core. Options, autocmds, the key registry with its clash test, the module list and `nimble.json` are in place, and a module switches on without a restart. Modules declare their keys but load no plugins yet.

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

## Switching modules

`:NimbleOn <id>` switches a module on now: it is saved to `nimble.json`, lazy.nvim installs and loads its plugins (and those of the modules it needs), and its keys are set, all without a restart. If that cannot be done live, the module is still saved as on and the message says to restart.

`:NimbleOff <id>` only marks the module "off after restart". Nothing is unloaded; the next start turns it off for good. A module another on module needs stays on, and the message names what needs it.

Your own options and keys go in `lua/user/options.lua` and `lua/user/keys.lua` in the starter. They run last, so they win. `:NimbleKeys` lists every key.

## Test

    make test
