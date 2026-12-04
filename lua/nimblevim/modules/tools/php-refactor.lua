-- phpactor's Vim plugin, built with Composer in its own folder. The keys load it and call its
-- functions, so they also work in PHP buffers opened before it loaded.
local BUILD = "composer install --no-dev --optimize-autoloader"

local function phpactor(fn)
  return function()
    require("lazy").load({ plugins = { "phpactor" } })
    local plugin = require("lazy.core.config").plugins.phpactor
    local php = vim.g.phpactorPhpBin or "php"
    if vim.fn.executable(php) == 0 then
      return vim.notify("PHP refactor: " .. php .. " is not on your PATH", vim.log.levels.WARN)
    end
    if not (plugin and vim.uv.fs_stat(vim.fs.joinpath(plugin.dir, "vendor", "autoload.php"))) then
      return vim.notify(
        "PHP refactor: phpactor is not built. Run :Lazy build phpactor (it runs " .. BUILD .. ", which needs Composer)",
        vim.log.levels.WARN
      )
    end
    require("nimblevim.util.phpactor").install()
    vim.fn[fn]()
  end
end

return {
  id = "tools.php-refactor",
  name = "PHP refactor menu",
  group = "Tools",
  default = true,
  needs = { "lang.php" },
  keys = {
    { "n", "<leader>pm", phpactor("phpactor#ContextMenu"), desc = "PHP refactor menu" },
    { "n", "<leader>pn", phpactor("phpactor#ClassNew"), desc = "PHP new class" },
  },
  plugins = function()
    return {
      { "phpactor/phpactor", build = BUILD, ft = "php" },
    }
  end,
}
