return {
  id = "editor.outline",
  name = "Outline sidebar",
  group = "Editor",
  default = true,
  keys = {
    { "n", "<leader>o", "<cmd>Outline<cr>", desc = "Outline sidebar" },
  },
  plugins = function()
    return {
      { "hedyhli/outline.nvim", cmd = { "Outline", "OutlineOpen" }, opts = {} },
    }
  end,
}
