return {
  id = "editor.multicursor",
  name = "Multi-cursor",
  group = "Editor",
  default = true,
  keys = {
    {
      { "n", "x" },
      "<C-n>",
      function()
        require("multicursor-nvim").matchAddCursor(1)
      end,
      desc = "Multi-cursor on the word or selection",
    },
  },
  plugins = function()
    return {
      {
        "jake-stewart/multicursor.nvim",
        branch = "1.0",
        lazy = true,
        config = function()
          local mc = require("multicursor-nvim")
          mc.setup()
          -- Only while there are several cursors: Esc goes back to one.
          mc.addKeymapLayer(function(set)
            set("n", "<esc>", function()
              if mc.cursorsEnabled() then
                mc.clearCursors()
              else
                mc.enableCursors()
              end
            end)
          end)
        end,
      },
    }
  end,
}
