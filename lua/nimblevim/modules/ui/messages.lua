-- Blank cells between the last message's border and its text, as in every window over the editor.
local PAD = require("nimblevim.ui.frame").pad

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
    local n = require("noice")
    local last = name == "last" and vim.tbl_get(require("noice.config").options, "commands", "last", "opts", "size")
    if last then
      -- The widest text that keeps the box, its padding and border, two cells inside each screen edge.
      last.max_width = math.max(20, vim.o.columns - 2 * (2 + 1 + PAD))
    end
    n.cmd(name)
  end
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
    -- A kit icon's glyph; its colour is the command line kind's (NoiceCmdlineIcon, theme/plugins.lua).
    local function icon(name)
      return require("nimblevim.ui.icons").get(name).glyph
    end
    local status = require("nimblevim.ui.icons").diagnostic
    return {
      now_if_live({
        "folke/noice.nvim",
        event = "VeryLazy",
        dependencies = { "MunifTanjim/nui.nvim" },
        opts = {
          lsp = {
            message = { view = "nimble_message" },
            -- Plain text: noice's own formats add a spinner and a tick glyph.
            progress = {
              format = {
                { "{progress} ", key = "progress.percentage", contents = { { "{data.progress.message} " } } },
                "({data.progress.percentage}%) ",
                { "{data.progress.title} ", hl_group = "NoiceLspProgressTitle" },
                { "{data.progress.client}", hl_group = "NoiceLspProgressClient" },
              },
              format_done = {
                { "{data.progress.title} ", hl_group = "NoiceLspProgressTitle" },
                { "{data.progress.client} ", hl_group = "NoiceLspProgressClient" },
                { "done", hl_group = "NoiceLspProgressSpinner" },
              },
            },
            override = {
              ["vim.lsp.util.convert_input_to_markdown_lines"] = true,
              ["vim.lsp.util.stylize_markdown"] = true,
              ["cmp.entry.get_documentation"] = true,
            },
          },
          -- The command line in a box near the top, centred (views.cmdline_popup): a rounded border
          -- with the kind's title in it, the kind's icon, then the command without its ":", "/" or
          -- "?". ui/cmdline.lua puts the completion list under it.
          cmdline = {
            view = "cmdline_popup",
            format = {
              cmdline = { icon = icon("chevron.closed"), lang = false },
              search_down = { icon = icon("ui.search"), lang = false },
              search_up = { icon = icon("ui.search"), title = " Search up ", lang = false },
              filter = { icon = icon("ui.terminal") },
              lua = { icon = icon("file.lua") },
              help = { icon = icon("ui.help") },
              calculator = { icon = icon("chevron.closed"), title = " Expression " },
              input = { icon = icon("chevron.closed") },
            },
          },
          -- Notifications and messages pop up in a box at the top right (ui/cmdline.lua titles them).
          messages = { view = "nimble_message", view_error = "nimble_message", view_warn = "nimble_message" },
          notify = { view = "nimble_message" },
          views = {
            -- Its border level with the message box's, 60 cells wide or as wide as the command.
            cmdline_popup = {
              position = { row = 3, col = "50%" },
              size = { min_width = 60, width = "auto", height = "auto" },
              border = { style = "rounded", padding = { 0, 1 } },
            },
            nimble_message = {
              backend = "mini",
              relative = "editor",
              align = "message-left",
              timeout = 3000,
              reverse = false,
              focusable = false,
              -- The text's place: the border then sits under the top bar and the path row, two
              -- cells from the right edge, 36 cells wide at least.
              position = { row = 3, col = -4 },
              size = { width = "auto", height = "auto", min_width = 32, max_height = 12 },
              border = { style = require("nimblevim.ui.frame").border, padding = { 0, 1 } },
              zindex = 60,
              format = { "{nimble_message}" },
              win_options = {
                winbar = "",
                foldenable = false,
                winhighlight = {
                  Normal = "NimbleFrame",
                  FloatBorder = "NimbleFrameBorder",
                  IncSearch = "",
                  CurSearch = "",
                  Search = "",
                },
              },
            },
            -- Confirm prompts keep noice's groups, whose border is already on the window's fill;
            -- only the corners change.
            popup = { border = { style = require("nimblevim.ui.frame").border } },
            confirm = { border = { style = require("nimblevim.ui.frame").border } },
          },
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
          -- The last message (<leader>nl) in a box as wide as its text, inside the screen: the level
          -- icon, a title if it has one, and the text, with no event name or time.
          commands = {
            last = {
              view = "popup",
              opts = {
                enter = true,
                format = { "{level} ", "{title} ", "{message}" },
                position = "50%",
                size = { width = "auto", height = "auto", min_width = 32, max_height = 16 },
                border = { style = require("nimblevim.ui.frame").border, padding = { 1, PAD } },
                close = { keys = { "q", "<Esc>" } },
                win_options = {
                  wrap = true,
                  linebreak = true,
                  winhighlight = { Normal = "NimbleFrame", FloatBorder = "NimbleFrameBorder" },
                },
              },
            },
          },
          presets = { bottom_search = false, command_palette = false },
          -- The level in the last message and the history: the kit's status icons.
          format = {
            level = {
              icons = { error = status("error").glyph, warn = status("warn").glyph, info = status("info").glyph },
            },
          },
        },
        config = function(_, opts)
          require("noice").setup(opts)
          require("nimblevim.ui.cmdline").setup()
        end,
      }),
    }
  end,
}
