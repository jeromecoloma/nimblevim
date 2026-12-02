-- claudecode.nvim, with the defaults the LazyVim extra used. The plan gives it no keys: its commands
-- (:ClaudeCode, :ClaudeCodeSend, :ClaudeCodeAdd, :ClaudeCodeDiffAccept ...) load it, and the first
-- one starts the server Claude Code connects to. Its terminal is on the right in the sidebar look,
-- the same as sidekick's, with a key row while it shows.

-- Drawn 64 cells wide at 150 columns, separator included.
local PANEL = 64

local function sidebar()
  local side = require("nimblevim.ui.termside")
  local function dress(buf)
    local win = vim.fn.bufwinid(buf)
    if win ~= -1 and vim.api.nvim_win_get_config(win).relative == "" then
      side.dress(win, { title = "AI assistant", icon = "ui.ai", meta = "claude", panel = PANEL })
    end
  end
  local group = vim.api.nvim_create_augroup("nimblevim.claudecode", { clear = true })
  vim.api.nvim_create_autocmd("FileType", {
    group = group,
    pattern = "claudecode",
    callback = function(ev)
      dress(ev.buf)
    end,
  })
  vim.api.nvim_create_autocmd("BufWinEnter", {
    group = group,
    callback = function(ev)
      if vim.bo[ev.buf].filetype == "claudecode" then
        dress(ev.buf)
      end
    end,
  })
  require("nimblevim.ui.sidebar").watch("claudecode", {
    filetype = "claudecode",
    when = "visible",
    title = "AI assistant",
    keys = {
      { ":ClaudeCode", "hide" },
      { ":ClaudeCodeAdd", "add a file" },
      { ":ClaudeCodeSend", "send the selection" },
      { ":ClaudeCodeSelectModel", "pick a model", right = true },
    },
  })
end

return {
  id = "ai.claudecode",
  name = "Claude Code integration",
  group = "AI",
  default = false,
  plugins = function()
    return {
      {
        "coder/claudecode.nvim",
        cmd = {
          "ClaudeCode",
          "ClaudeCodeFocus",
          "ClaudeCodeSelectModel",
          "ClaudeCodeAdd",
          "ClaudeCodeSend",
          "ClaudeCodeSendText",
          "ClaudeCodeTreeAdd",
          "ClaudeCodeStatus",
          "ClaudeCodeStart",
          "ClaudeCodeStop",
          "ClaudeCodeOpen",
          "ClaudeCodeClose",
          "ClaudeCodeDiffAccept",
          "ClaudeCodeDiffDeny",
          "ClaudeCodeCloseAllDiffs",
        },
        opts = function()
          -- The split is the share of the screen that gives the drawn width at 150 columns.
          local width = require("nimblevim.ui.termside").width(PANEL, 150)
          return {
            terminal = {
              split_side = "right",
              split_width_percentage = (width + 0.5) / 150,
              provider = "native",
            },
          }
        end,
        config = function(_, opts)
          require("claudecode").setup(opts)
          sidebar()
        end,
      },
    }
  end,
}
