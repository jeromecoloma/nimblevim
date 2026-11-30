local function mason_bin(name)
  return vim.fs.joinpath(vim.env.MASON or vim.fs.joinpath(vim.fn.stdpath("data"), "mason"), "bin", name)
end

-- Mason's Pint first, then the project's vendor/bin/pint, then pint on PATH.
local function pint(self, ctx)
  local mason = mason_bin("pint")
  if vim.fn.executable(mason) == 1 then
    return mason
  end
  return require("conform.util").find_executable({ "vendor/bin/pint" }, "pint")(self, ctx)
end

-- Pint formats PHP, so Intelephense does not.
local function no_formatting(client)
  client.server_capabilities.documentFormattingProvider = false
  client.server_capabilities.documentRangeFormattingProvider = false
end

-- A plugin first listed after startup (this module switched on live) loads at once, because the
-- FileType event that would load it has already fired for the open buffers.
local function now_if_live(spec)
  if vim.v.vim_did_enter == 1 then
    spec.lazy = false
  end
  return spec
end

-- The plugin spec keeps the php_version it was built with, so each Intelephense that starts reads
-- the saved one, and a change tells the running ones to read their settings again.
local function put_version(settings, version)
  settings.intelephense = settings.intelephense or {}
  settings.intelephense.environment = settings.intelephense.environment or {}
  settings.intelephense.environment.phpVersion = version
end

local function set_php_version(version)
  for _, client in ipairs(vim.lsp.get_clients({ name = "intelephense" })) do
    client.settings = client.settings or {}
    put_version(client.settings, version)
    client:notify("workspace/didChangeConfiguration", { settings = client.settings })
  end
end

return {
  id = "lang.php",
  name = "PHP / Laravel / Blade",
  group = "Languages",
  default = true,
  needs = { "editor.lsp", "editor.syntax", "editor.format" },
  settings = {
    php_version = {
      label = "PHP version",
      desc = "The PHP version Intelephense checks your code against",
      choices = { "8.2", "8.3", "8.4", "8.5" },
      default = "8.4",
      apply = set_php_version,
    },
  },
  tools = { "intelephense", "pint", "blade-formatter" },
  keys = {
    -- Set by blade-nav itself, buffer-local, in PHP, Blade and Vue files of a Laravel project.
    { "n", "gf", desc = "Go to file, or the Laravel view, route, component or config", builtin = "blade-nav" },
  },
  plugins = function(settings)
    return {
      {
        "neovim/nvim-lspconfig",
        opts = {
          servers = {
            -- No licenceKey: Intelephense reads its licence file by itself. See lua/user/plugins in the starter.
            intelephense = {
              root_markers = { "composer.json", ".git" },
              on_attach = no_formatting,
              before_init = function(_, config)
                config.settings = config.settings or {}
                put_version(config.settings, require("nimblevim.modules").settings("lang.php").php_version)
              end,
              settings = {
                intelephense = {
                  environment = { phpVersion = settings.php_version },
                  diagnostics = { enable = true },
                },
              },
            },
          },
        },
      },
      {
        "stevearc/conform.nvim",
        opts = {
          formatters_by_ft = { php = { "pint" }, blade = { "blade-formatter" } },
          formatters = { pint = { command = pint } },
        },
      },
      { "nvim-treesitter/nvim-treesitter", opts = { ensure_installed = { "php", "php_only", "phpdoc", "blade" } } },
      now_if_live({
        "ricardoramirezr/blade-nav.nvim",
        ft = { "blade", "php" },
        opts = { close_tag_on_complete = true, annotations = { create_keymaps = false } },
      }),
    }
  end,
}
