local function buffers(fn, ...)
  local args = { ... }
  return function()
    require("nimblevim.util.buffers")[fn](unpack(args))
  end
end

local inactive_bg = {
  bg = { attribute = "bg", highlight = "BufferlineInactive" },
}
local statusline_bg = { attribute = "bg", highlight = "StatusLine" }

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
      {
        "akinsho/bufferline.nvim",
        version = "*",
        event = "VeryLazy",
        dependencies = { "nvim-tree/nvim-web-devicons" },
        opts = {
          options = {
            numbers = function(opts)
              return string.format("%s", opts.raise(opts.ordinal))
            end,
            indicator = {
              icon = " ",
            },
            show_close_icon = false,
            tab_size = 0,
            max_name_length = 25,
            offsets = {
              {
                filetype = "NvimTree",
                text = "  Files",
                highlight = "StatusLine",
                text_align = "left",
              },
              {
                filetype = "neo-tree",
                text = function()
                  return " " .. vim.fn.fnamemodify(vim.fn.getcwd(), ":~")
                end,
                highlight = "StatusLineComment",
                text_align = "left",
              },
            },
            hover = {
              enabled = true,
              delay = 0,
              reveal = { "close" },
            },
            separator_style = "slant",
            modified_icon = "Δ",
            custom_areas = {
              left = function()
                return {
                  { text = " " },
                }
              end,
              right = function()
                return {
                  { text = "    ", fg = "#8fff6d" },
                }
              end,
            },
            diagnostics_indicator = function(count, level)
              local icon = level:match("error") and " " or " "
              return icon .. count
            end,
          },
          highlights = {
            fill = {
              bg = statusline_bg,
            },
            background = inactive_bg,
            close_button = inactive_bg,
            diagnostic = inactive_bg,
            diagnostic_visible = inactive_bg,
            modified = inactive_bg,
            modified_visible = inactive_bg,
            hint = inactive_bg,
            hint_visible = inactive_bg,
            info = inactive_bg,
            info_visible = inactive_bg,
            warning = inactive_bg,
            warning_visible = inactive_bg,
            error = inactive_bg,
            error_visible = inactive_bg,
            hint_diagnostic = inactive_bg,
            hint_diagnostic_visible = inactive_bg,
            info_diagnostic = inactive_bg,
            info_diagnostic_visible = inactive_bg,
            warning_diagnostic = inactive_bg,
            warning_diagnostic_visible = inactive_bg,
            error_diagnostic = inactive_bg,
            error_diagnostic_visible = inactive_bg,
            duplicate = inactive_bg,
            duplicate_visible = inactive_bg,
            separator = {
              fg = statusline_bg,
              bg = { attribute = "bg", highlight = "BufferlineInactive" },
            },
            separator_selected = {
              fg = statusline_bg,
            },
            separator_visible = {
              fg = statusline_bg,
            },
            trunc_marker = {
              bg = statusline_bg,
            },
            tab = inactive_bg,
            tab_separator = {
              fg = statusline_bg,
              bg = { attribute = "bg", highlight = "BufferlineInactive" },
            },
            tab_separator_selected = {
              fg = statusline_bg,
            },
            tab_close = {
              bg = "yellow",
            },
          },
        },
      },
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
