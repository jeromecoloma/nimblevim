-- claudecode.nvim, with the defaults the LazyVim extra used. The plan gives it no keys: its commands
-- (:ClaudeCode, :ClaudeCodeSend, :ClaudeCodeAdd, :ClaudeCodeDiffAccept ...) load it, and the first
-- one starts the server Claude Code connects to.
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
        opts = {},
      },
    }
  end,
}
