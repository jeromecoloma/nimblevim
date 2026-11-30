local function buffers(fn, ...)
  local args = { ... }
  return function()
    require("nimblevim.util.buffers")[fn](unpack(args))
  end
end

-- A plugin first listed after startup (this module switched on live) loads at once, because
-- VeryLazy has already fired.
local function now_if_live(spec)
  if vim.v.vim_did_enter == 1 then
    spec.lazy = false
  end
  return spec
end

return {
  id = "editor.buffers",
  name = "Buffer tabs and switching",
  group = "Editor",
  default = true,
  keys = {
    { "n", "<leader>1", buffers("go_to", 1), desc = "Go to buffer 1" },
    { "n", "<leader>2", buffers("go_to", 2), desc = "Go to buffer 2" },
    { "n", "<leader>3", buffers("go_to", 3), desc = "Go to buffer 3" },
    { "n", "<leader>4", buffers("go_to", 4), desc = "Go to buffer 4" },
    { "n", "<leader>5", buffers("go_to", 5), desc = "Go to buffer 5" },
    { "n", "<leader>6", buffers("go_to", 6), desc = "Go to buffer 6" },
    { "n", "<leader>7", buffers("go_to", 7), desc = "Go to buffer 7" },
    { "n", "<leader>8", buffers("go_to", 8), desc = "Go to buffer 8" },
    { "n", "<leader>9", buffers("go_to", 9), desc = "Go to buffer 9" },
    { "n", "<leader>0", buffers("last"), desc = "Go to the last buffer" },
    { "n", "[b", buffers("prev"), desc = "Previous buffer" },
    { "n", "]b", buffers("next"), desc = "Next buffer" },
    { "n", "<leader>q", buffers("close"), desc = "Close this buffer" },
    { "n", "<leader>Q", buffers("close_all"), desc = "Close all buffers" },
  },
  plugins = function()
    return {
      now_if_live({
        "nvim-mini/mini.tabline",
        event = "VeryLazy",
        dependencies = { "nvim-tree/nvim-web-devicons" },
        opts = {
          format = function(buf, name)
            return require("nimblevim.util.buffers").label(buf, name)
          end,
        },
      }),
      {
        "nvim-tree/nvim-web-devicons",
        lazy = true,
        opts = {
          override_by_extension = {
            ["blade.php"] = {
              icon = "󰫐",
              color = "#F9332B",
              name = "LaravelBlade",
            },
          },
        },
      },
      {
        "ghillb/cybu.nvim",
        lazy = true,
        dependencies = { "nvim-lua/plenary.nvim", "nvim-tree/nvim-web-devicons" },
        opts = {
          position = {
            relative_to = "win",
            anchor = "bottomleft",
            vertical_offset = 0,
            horizontal_offset = 0,
            max_win_height = 3,
            max_win_width = 0.5,
          },
        },
      },
      { "nvim-mini/mini.bufremove", lazy = true, opts = {} },
    }
  end,
}
