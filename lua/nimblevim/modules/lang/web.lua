local PRETTIER =
  { "css", "html", "javascript", "javascriptreact", "less", "scss", "typescript", "typescriptreact", "vue" }

-- lspconfig's root files for Tailwind, without its fallback to any .git folder.
local TAILWIND_FILES = { "tailwind.config.js", "tailwind.config.cjs", "tailwind.config.mjs", "tailwind.config.ts" }

local function mason_path(...)
  return vim.fs.joinpath(vim.env.MASON or vim.fs.joinpath(vim.fn.stdpath("data"), "mason"), ...)
end

-- The Vue TypeScript plugin ships inside Mason's vue-language-server. Resolved when vtsls starts,
-- by then Mason is set up. The plugin table is changed in place, because the client already holds
-- config.settings.
local function vue_plugin(_, config)
  local plugin = vim.tbl_get(config, "settings", "vtsls", "tsserver", "globalPlugins", 1)
  if plugin then
    plugin.location = mason_path("packages", "vue-language-server", "node_modules", "@vue", "language-server")
  end
end

-- Tailwind starts only where a tailwind.config.* or a package.json that names tailwindcss is found.
local function tailwind_root(bufnr, on_dir)
  local name = vim.api.nvim_buf_get_name(bufnr)
  local files = require("lspconfig.util").insert_package_json(vim.deepcopy(TAILWIND_FILES), "tailwindcss", name)
  local found = vim.fs.find(files, { path = name, upward = true })[1]
  if found then
    on_dir(vim.fs.dirname(found))
  end
end

local function wrap()
  require("nvim-emmet").wrap_with_abbreviation()
end

local function prettier()
  local out = {}
  for _, ft in ipairs(PRETTIER) do
    out[ft] = { "prettier" }
  end
  return out
end

return {
  id = "lang.web",
  name = "JS, TS, Vue, Tailwind, CSS, HTML",
  group = "Languages",
  default = true,
  needs = { "editor.lsp", "editor.syntax" },
  tools = {
    "vtsls",
    "vue-language-server",
    "tailwindcss-language-server",
    "css-lsp",
    "html-lsp",
    "emmet-language-server",
    "prettier",
  },
  keys = {
    { { "n", "x" }, "<C-e>", wrap, desc = "Wrap with an Emmet abbreviation" },
  },
  plugins = function()
    return {
      {
        "neovim/nvim-lspconfig",
        opts = {
          servers = {
            vtsls = {
              filetypes = { "javascript", "javascriptreact", "typescript", "typescriptreact", "vue" },
              before_init = vue_plugin,
              settings = {
                vtsls = {
                  tsserver = {
                    globalPlugins = {
                      {
                        name = "@vue/typescript-plugin",
                        languages = { "vue" },
                        configNamespace = "typescript",
                        enableForWorkspaceTypeScriptVersions = true,
                      },
                    },
                  },
                },
              },
            },
            vue_ls = {},
            tailwindcss = { root_dir = tailwind_root },
            cssls = {},
            html = {},
            emmet_language_server = {
              filetypes = {
                "astro",
                "blade",
                "css",
                "eruby",
                "html",
                "htmlangular",
                "htmldjango",
                "javascript",
                "javascriptreact",
                "less",
                "pug",
                "sass",
                "scss",
                "svelte",
                "typescriptreact",
                "vue",
              },
            },
          },
        },
      },
      { "stevearc/conform.nvim", optional = true, opts = { formatters_by_ft = prettier() } },
      {
        "nvim-treesitter/nvim-treesitter",
        opts = { ensure_installed = { "css", "html", "javascript", "tsx", "typescript", "vue" } },
      },
      { "olrtg/nvim-emmet", lazy = true },
    }
  end,
}
