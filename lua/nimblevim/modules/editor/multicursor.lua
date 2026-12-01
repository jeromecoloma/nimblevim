-- The user's fork of multicursors.nvim, set up as in their LazyVim config. Ctrl-n starts on the word
-- or selection; while it runs, a hydra menu docked at the right lists its keys, and Esc leaves.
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
          hint_config = { position = "middle-right", float_opts = { border = "rounded" } },
          generate_hints = {
            normal = true,
            insert = true,
            extend = true,
            config = { column_count = 1, max_hint_length = 25 },
          },
        },
      },
    }
  end,
}
