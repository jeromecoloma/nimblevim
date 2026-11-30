-- A plugin first listed after startup (this module switched on live) loads at once, because
-- VeryLazy has already fired.
local function now_if_live(spec)
  if vim.v.vim_did_enter == 1 then
    spec.lazy = false
  end
  return spec
end

local function noice(name)
  return function()
    require("noice").cmd(name)
  end
end

return {
  id = "ui.messages",
  name = "Message popups (noice, notify)",
  group = "Look",
  default = true,
  keys = {
    { "n", "<leader>nl", noice("last"), desc = "Last message" },
    { "n", "<leader>nh", noice("history"), desc = "Message history" },
    { "n", "<leader>na", noice("all"), desc = "All messages" },
    { "n", "<leader>nd", noice("dismiss"), desc = "Dismiss messages" },
  },
  plugins = function()
    return {
      now_if_live({
        "folke/noice.nvim",
        event = "VeryLazy",
        dependencies = { "MunifTanjim/nui.nvim", "rcarriga/nvim-notify" },
        opts = {
          lsp = {
            override = {
              ["vim.lsp.util.convert_input_to_markdown_lines"] = true,
              ["vim.lsp.util.stylize_markdown"] = true,
              ["cmp.entry.get_documentation"] = true,
            },
          },
          cmdline = { view = "cmdline" },
          routes = {
            {
              filter = {
                event = "msg_show",
                any = {
                  { find = "written" },
                  { find = "fewer lines" },
                  { find = "%d+L, %d+B" },
                  { find = "; after #%d+" },
                  { find = "; before #%d+" },
                },
              },
              opts = { skip = true },
            },
            { view = "notify", filter = { event = "msg_showmode" } },
            { filter = { event = "notify", find = "No information available" } },
          },
          presets = { bottom_search = true, command_palette = false },
        },
      }),
      {
        "rcarriga/nvim-notify",
        lazy = true,
        opts = {
          timeout = 500,
          max_height = function()
            return math.floor(vim.o.lines * 0.75)
          end,
          max_width = function()
            return math.floor(vim.o.columns * 0.75)
          end,
          on_open = function(win)
            vim.api.nvim_win_set_config(win, { zindex = 100 })
          end,
        },
      },
    }
  end,
}
