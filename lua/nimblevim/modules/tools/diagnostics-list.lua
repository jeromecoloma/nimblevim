-- trouble.nvim v3. The old config's options, in v3's names: the list sits at the bottom, 10 lines
-- high, grouped by file, with a preview of the item under the cursor (all v3 defaults), and the
-- old list keys j k Tab Ctrl-x m on top of v3's own.
return {
  id = "tools.diagnostics-list",
  name = "Diagnostics list",
  group = "Tools",
  default = false,
  plugins = function()
    return {
      {
        "folke/trouble.nvim",
        cmd = "Trouble",
        dependencies = { "nvim-tree/nvim-web-devicons" },
        opts = {
          win = { position = "bottom", size = 10 },
          keys = {
            j = "next",
            k = "prev",
            ["<tab>"] = "jump",
            ["<c-x>"] = "jump_split",
            m = {
              action = function(view)
                view:filter({ buf = 0 }, { toggle = true })
              end,
              desc = "Toggle this buffer / all buffers",
            },
          },
          modes = {
            lsp_definitions = { auto_jump = true },
          },
        },
      },
    }
  end,
}
