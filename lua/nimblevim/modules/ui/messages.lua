-- A plugin first listed after startup (this module switched on live) loads at once, because
-- VeryLazy has already fired.
local function now_if_live(spec)
  if vim.v.vim_did_enter == 1 then
    spec.lazy = false
  end
  return spec
end

-- From inside the popup that <leader>nl opens, leave it first, as q does: noice opens its split
-- from the current window, and the popup's own close then takes the new split with it
-- ("Invalid window id").
local function noice(name)
  return function()
    if vim.bo.filetype == "noice" and vim.api.nvim_win_get_config(0).relative ~= "" then
      vim.cmd.wincmd("p")
    end
    require("noice").cmd(name)
  end
end

-- noice takes the search count ("[8/15]" beside the line) away after :nohlsearch, but only while
-- 'hlsearch' is on, and it stops checking once the option is off. So H (highlight off) clears the
-- count here, and H (on again) starts noice's check again for a count that is still showing.
local function search_count_follows_highlight()
  if not package.loaded["noice"] then
    return
  end
  pcall(function()
    if vim.o.hlsearch then
      require("noice.util.hacks").fix_nohlsearch()
    else
      require("noice.message.manager").remove(require("noice.ui.msg").get("msg_show", "search_count"))
    end
  end)
end

return {
  id = "ui.messages",
  name = "Message popups",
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
        init = function()
          vim.api.nvim_create_autocmd("OptionSet", {
            group = vim.api.nvim_create_augroup("nimblevim_search_count", { clear = true }),
            pattern = "hlsearch",
            callback = search_count_follows_highlight,
          })
        end,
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
            -- "recording @q" shows in the top bar while ui.statusline is on.
            {
              filter = {
                event = "msg_showmode",
                cond = function()
                  return require("nimblevim.ui.bar").show.status
                end,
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
