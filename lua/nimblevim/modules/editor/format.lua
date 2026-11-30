return {
  id = "editor.format",
  name = "Formatting",
  group = "Editor",
  default = true,
  keys = {
    {
      { "n", "x" },
      "<leader>f",
      function()
        require("conform").format({ async = true })
      end,
      desc = "Format",
    },
  },
  plugins = function()
    return {
      {
        "stevearc/conform.nvim",
        cmd = { "ConformInfo" },
        opts = {
          default_format_opts = { lsp_format = "fallback" },
          formatters_by_ft = {},
          formatters = {
            injected = { options = { ignore_errors = true } },
          },
        },
        config = function(_, opts)
          require("conform").setup(opts)
          require("nimblevim.util.lsp").on_spec_change("conform.nvim", require("conform").setup)
        end,
      },
    }
  end,
}
