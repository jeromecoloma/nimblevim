-- Pyright answers hover, so Ruff does not.
local function no_hover(client)
  client.server_capabilities.hoverProvider = false
end

return {
  id = "lang.python",
  name = "Python",
  group = "Languages",
  default = true,
  needs = { "editor.lsp", "editor.syntax" },
  tools = { "pyright", "ruff" },
  plugins = function()
    return {
      {
        "neovim/nvim-lspconfig",
        opts = {
          servers = {
            pyright = {},
            ruff = {
              cmd_env = { RUFF_TRACE = "messages" },
              init_options = { settings = { logLevel = "error" } },
              on_attach = no_hover,
            },
          },
        },
      },
      { "stevearc/conform.nvim", optional = true, opts = { formatters_by_ft = { python = { "ruff_format" } } } },
      { "nvim-treesitter/nvim-treesitter", opts = { ensure_installed = { "python" } } },
    }
  end,
}
