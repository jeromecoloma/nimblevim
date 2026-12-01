return {
  id = "ui.scrollbar",
  name = "Scrollbar",
  group = "Look",
  default = true,
  plugins = function()
    return {
      {
        "petertriho/nvim-scrollbar",
        lazy = false,
        opts = {
          exclude = {
            filetypes = { ["neo-tree"] = true, nimblestart = true, Outline = true, trouble = true, fugitive = true },
          },
          -- The cursor mark is blank and loses to every other mark.
          marks = { Cursor = { text = " ", priority = 99 } },
          scrollbar = { thumb = { blend = 90, highlight = "Cursor" } },
        },
      },
    }
  end,
}
