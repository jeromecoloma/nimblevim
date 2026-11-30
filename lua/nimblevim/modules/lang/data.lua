-- Schemas for package.json, tsconfig.json, GitHub workflows and the rest, from SchemaStore.nvim,
-- read when a server starts.
local function json_schemas(_, config)
  config.settings.json.schemas =
    vim.list_extend(config.settings.json.schemas or {}, require("schemastore").json.schemas())
end

local function yaml_schemas(_, config)
  config.settings.yaml.schemas =
    vim.tbl_deep_extend("force", config.settings.yaml.schemas or {}, require("schemastore").yaml.schemas())
end

-- Neovim gives compose files the yaml filetype, so the compose server goes by the file name.
local function compose_root(bufnr, on_dir)
  local name = vim.api.nvim_buf_get_name(bufnr)
  local base = vim.fs.basename(name)
  if base:match("^docker%-compose.*%.ya?ml$") or base:match("^compose.*%.ya?ml$") then
    on_dir(vim.fs.dirname(name))
  end
end

return {
  id = "lang.data",
  name = "Docker, JSON, YAML",
  group = "Languages",
  default = true,
  needs = { "editor.lsp", "editor.syntax" },
  tools = {
    "dockerfile-language-server",
    "docker-compose-language-service",
    "json-lsp",
    "yaml-language-server",
    "prettier",
  },
  plugins = function()
    return {
      {
        "neovim/nvim-lspconfig",
        opts = {
          servers = {
            dockerls = {},
            docker_compose_language_service = { filetypes = { "yaml" }, root_dir = compose_root },
            jsonls = {
              before_init = json_schemas,
              settings = { json = { format = { enable = true }, validate = { enable = true } } },
            },
            yamlls = {
              before_init = yaml_schemas,
              capabilities = {
                textDocument = { foldingRange = { dynamicRegistration = false, lineFoldingOnly = true } },
              },
              settings = {
                redhat = { telemetry = { enabled = false } },
                yaml = {
                  keyOrdering = false,
                  format = { enable = true },
                  validate = true,
                  -- Off, so the schemas come from SchemaStore.nvim (url = "" as LazyVim's yaml extra has it).
                  schemaStore = { enable = false, url = "" },
                },
              },
            },
          },
        },
      },
      { "b0o/SchemaStore.nvim", lazy = true, version = false },
      {
        "stevearc/conform.nvim",
        optional = true,
        opts = {
          formatters_by_ft = { json = { "prettier" }, jsonc = { "prettier" }, yaml = { "prettier" } },
        },
      },
      {
        "nvim-treesitter/nvim-treesitter",
        opts = { ensure_installed = { "dockerfile", "json", "json5", "yaml" } },
      },
    }
  end,
}
