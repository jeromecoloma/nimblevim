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
        dependencies = { "MunifTanjim/nui.nvim" },
        opts = {
          lsp = {
            message = { view = "mini" },
            override = {
              ["vim.lsp.util.convert_input_to_markdown_lines"] = true,
              ["vim.lsp.util.stylize_markdown"] = true,
              ["cmp.entry.get_documentation"] = true,
            },
          },
          cmdline = { view = "cmdline" },
          -- Notifications and messages pop up in noice's own small view, bottom right.
          messages = { view = "mini", view_error = "mini", view_warn = "mini" },
          notify = { view = "mini" },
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
            { view = "mini", filter = { event = "msg_showmode" } },
            { filter = { event = "notify", find = "No information available" } },
          },
          presets = { bottom_search = true, command_palette = false },
        },
      }),
    }
  end,
}
