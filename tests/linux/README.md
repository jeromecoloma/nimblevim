# Linux test

A clean Debian 13 machine in Docker, with only what the README asks for, installs Nimble Vim and runs it.

    make test-linux
    NIMBLEVIM_LINUX_E2E=all make test-linux        # every e2e test

Needs Docker and the network (Debian packages, Neovim's release, plugins, Mason tools). Run on arm64 hosts so far. The Dockerfile also names the amd64 Neovim build and its checksum, and `NIMBLEVIM_LINUX_PLATFORM=linux/amd64` selects it, but an amd64 build and run has not been done yet.

- `Dockerfile` - Debian 13 (trixie) slim with exactly the packages of the README's Debian and Ubuntu install line, recommended packages included, as `apt install` gives a user (`make test` checks that the two lists match): git, a C compiler and make, curl, unzip, ripgrep, fd, Node.js and npm, PHP (with php-xml, which Pint needs) and Composer, Python 3 (with python3-venv, which Mason needs for Python tools). tmux on top, for the test's real start. Neovim 0.11.6 from its release tarball for the machine's architecture, checked against its SHA-256. A user `dev`, `C.UTF-8`.
- `run.sh` - builds the image, starts a container with this checkout and the starter (`../nimblevim-starter`, or `$NIMBLEVIM_STARTER`) mounted read-only, and runs `inside.sh` in it. The container is removed when it ends.
- `inside.sh` - clones both checkouts, as a new user would, and copies their uncommitted work over the clones (`NIMBLEVIM_LINUX_COMMITTED=1` tests the commits only). Links the starter as `~/.config/nimble`. Runs `make test`, then the e2e tests (`$NIMBLEVIM_LINUX_E2E`: test names, or `all`; by default smoke, syntax, lsp, format, completion, php, keys, panel, panel_restart, theme, all_modules), each on its own so one failure does not hide the rest. `lang_dart`, `lang_rust` and `langs` need the Flutter SDK and the Rust toolchain, which the image leaves out as optional: they fail in `all`. Then starts `bin/nv` in tmux: the first start installs everything (a start that stops at a "Press ENTER" prompt fails at once, with the screen saved as `blocked.txt`), Health must have no warnings, and the second start shows the start screen; a PHP file in the fixture Laravel project must get highlighting and Intelephense.
- `probe.lua` - what `inside.sh` asks the running Nimble Vim through `nvim --server`.

Output: every step's log, then `FAIL step: <name>` for each failed step and `FAILED steps: ...` at the end; exit status 1 on any failure. Screens (`.txt`, and `.ansi` with colours), Health and messages go to `$NIMBLEVIM_LINUX_OUT`, else a new folder under `$TMPDIR`; the last line names it.
