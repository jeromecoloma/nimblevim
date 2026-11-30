return {
  id = "editor.tree",
  name = "File tree",
  group = "Editor",
  default = true,
  keys = {
    { "n", "<leader>e", "<cmd>Neotree reveal toggle<cr>", desc = "File tree" },
    { "n", ",e", "<cmd>Neotree reveal toggle<cr>", desc = "File tree" },
  },
  plugins = function()
    return {
      {
        "nvim-neo-tree/neo-tree.nvim",
        branch = "v3.x",
        lazy = false,
        dependencies = {
          "nvim-lua/plenary.nvim",
          "nvim-tree/nvim-web-devicons",
          "MunifTanjim/nui.nvim",
          {
            "s1n7ax/nvim-window-picker",
            opts = {
              filter_rules = {
                autoselect_one = true,
                include_current_win = false,
                bo = {
                  filetype = { "neo-tree", "neo-tree-popup", "notify" },
                  buftype = { "terminal", "quickfix" },
                },
              },
              highlights = {
                statusline = {
                  focused = { bg = "#9d7cd8" },
                  unfocused = { bg = "#9d7cd8" },
                },
              },
            },
          },
        },
        opts = {
          close_if_last_window = true,
          hide_root_node = true,
          sources = { "filesystem", "buffers", "git_status", "document_symbols" },
          default_component_configs = {
            indent = { padding = 0 },
            name = { use_git_status_colors = false, highlight_opened_files = true },
          },
          window = {
            mappings = {
              ["<cr>"] = "open_with_window_picker",
            },
          },
          filesystem = {
            filtered_items = {
              hide_dotfiles = false,
              hide_by_name = { ".git" },
            },
            window = {
              mappings = {
                ["u"] = "navigate_up",
                ["c"] = { "copy", config = { show_path = "absolute" } },
                ["o"] = { "open", nowait = false },
                ["w"] = false,
                ["x"] = { "show_help", nowait = false, config = { title = "Order by", prefix_key = "o" } },
              },
            },
          },
        },
      },
    }
  end,
}
