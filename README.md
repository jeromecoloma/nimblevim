# Nimble Vim

A Neovim distribution built on lazy.nvim: flat shortcuts, lean defaults, and a panel to switch modules on and off.

Status: skeleton. It boots and does nothing else yet.

## Run it from this checkout

Nimble Vim runs beside your normal Neovim config. It uses its own config and data folders (`~/.config/nimble`, `~/.local/share/nimble`).

1. Link the starter as the `nimble` config: `ln -s /path/to/nimblevim-starter ~/.config/nimble`
2. Start it: `bin/nv`

`bin/nv` sets `NVIM_APPNAME=nimble` and points `NIMBLEVIM_DEV` at this checkout.

## Test

    make test
