return {
  id = "lang.shell",
  name = "Shell",
  group = "Languages",
  default = true,
  needs = { "editor.lsp", "editor.syntax" },
  tools = { "shfmt" },
  plugins = function()
    return {
      {
        "stevearc/conform.nvim",
        optional = true,
        opts = { formatters_by_ft = { sh = { "shfmt" }, bash = { "shfmt" } } },
      },
      { "nvim-treesitter/nvim-treesitter", opts = { ensure_installed = { "bash" } } },
    }
  end,
}
