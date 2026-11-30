return {
  id = "editor.jump",
  name = "Jump on screen",
  group = "Editor",
  default = true,
  keys = {
    {
      "n",
      "s",
      function()
        require("leap").leap({ inclusive = true })
      end,
      desc = "Jump anywhere on screen, forward",
    },
    {
      "n",
      "S",
      function()
        require("leap").leap({ backward = true })
      end,
      desc = "Jump anywhere on screen, back",
    },
  },
  plugins = function()
    return {
      { url = "https://codeberg.org/andyg/leap.nvim", name = "leap.nvim", lazy = true },
    }
  end,
}
