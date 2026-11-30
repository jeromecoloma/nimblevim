return {
  id = "editor.format",
  name = "Formatting",
  group = "Editor",
  default = true,
  settings = {
    format_on_save = {
      label = "Format on save",
      desc = "Format a file each time it is saved, as space f does",
      default = false,
      -- Read at each save, so a change works at once.
      live = true,
    },
  },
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
        event = { "BufWritePre" },
        opts = {
          default_format_opts = { lsp_format = "fallback" },
          format_on_save = function()
            if require("nimblevim.modules").settings("editor.format").format_on_save == true then
              return { timeout_ms = 3000 }
            end
          end,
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
