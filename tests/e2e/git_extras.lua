-- The checks of tools.lua, with git_extras.json: the git modules on at start, the tools switched on
-- live (tools.php-refactor brings lang.php with it).
dofile(vim.fs.joinpath(require("e2e.helper").repo, "tests/e2e/tools.lua"))
