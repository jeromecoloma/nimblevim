-- The user's fork of multicursors.nvim, set up as in their LazyVim config. Ctrl-n starts on the word
-- or selection; while it runs, a panel at the right lists its main keys (ui/multicursor.lua, in
-- place of the plugin's own hint), and Esc leaves.
return {
  id = "editor.multicursor",
  name = "Multi-cursor",
  group = "Editor",
  default = true,
  keys = {
    { { "n", "x" }, "<C-n>", "<cmd>MCstart<cr>", desc = "Multi-cursor on the word or selection" },
    { "n", "<leader>M", "<cmd>MCpattern<cr>", desc = "Multi-cursor on every match of a pattern" },
  },
  plugins = function()
    return {
      {
        "jeromecoloma/multicursors.nvim",
        dependencies = { "nvimtools/hydra.nvim" },
        cmd = { "MCstart", "MCvisual", "MCclear", "MCpattern", "MCvisualPattern", "MCunderCursor" },
        opts = {
          hint_config = false,
          generate_hints = { normal = false, insert = false, extend = false },
        },
        config = function(_, opts)
          require("multicursors").setup(opts)
          require("nimblevim.ui.multicursor").setup()
        end,
      },
    }
  end,
}
