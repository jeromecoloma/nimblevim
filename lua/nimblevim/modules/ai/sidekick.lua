-- sidekick.nvim's AI CLI terminal, as the old config set it up. Its Copilot next-edit suggestions
-- are off: they need the Copilot language server and a <Tab> key the plan does not have.

-- The AI tools sidekick knows, from its sk/cli folder.
local TOOLS = { "claude", "codex", "gemini", "copilot", "opencode", "cursor", "aider" }
vim.list_extend(TOOLS, { "crush", "grok", "qwen", "amazon_q", "pi" })

-- The tool the setting names, unless a session is already attached: that one is used then.
local function target(opts)
  opts = opts or {}
  local tool = require("nimblevim.modules").settings("ai.sidekick").tool
  if tool == "ask" or opts.name then
    return opts
  end
  local ok, attached = pcall(function()
    return require("sidekick.cli.state").get({ attached = true })
  end)
  if not (ok and #attached > 0) then
    opts.name = tool
  end
  return opts
end

local function cli(fn, opts)
  return function()
    local mod = require("sidekick.cli")
    mod[fn](opts and opts() or nil)
  end
end

local function send(msg)
  return function()
    return target({ msg = msg })
  end
end

local function claude()
  return { name = "claude", focus = true }
end

local function prompt()
  return {
    cb = function(_, text)
      if text then
        require("sidekick.cli").send(target({ text = text }))
      end
    end,
  }
end

return {
  id = "ai.sidekick",
  name = "Sidekick",
  group = "AI",
  default = false,
  settings = {
    tool = {
      label = "AI tool",
      desc = "What space aa opens and sends go to when none runs; ask lists them",
      choices = vim.list_extend({ "ask" }, TOOLS),
      default = "claude",
      live = true,
    },
  },
  keys = {
    { "n", "<leader>aa", cli("toggle", target), desc = "AI assistant: show or hide" },
    { "n", "<leader>ac", cli("toggle", claude), desc = "AI assistant: Claude" },
    { "n", "<leader>as", cli("select"), desc = "AI assistant: pick a tool" },
    { { "n", "x" }, "<leader>at", cli("send", send("{this}")), desc = "AI assistant: send this" },
    { "n", "<leader>af", cli("send", send("{file}")), desc = "AI assistant: send the file" },
    { "x", "<leader>av", cli("send", send("{selection}")), desc = "AI assistant: send the selection" },
    { { "n", "x" }, "<leader>ap", cli("prompt", prompt), desc = "AI assistant: pick a prompt" },
  },
  plugins = function()
    return {
      {
        "folke/sidekick.nvim",
        cmd = "Sidekick",
        opts = {
          nes = { enabled = false },
          cli = {
            mux = { backend = "tmux", enabled = vim.fn.executable("tmux") == 1 },
          },
          -- Its Copilot status handler would replace copilot.vim's own on the same client.
          copilot = { status = { enabled = false } },
        },
      },
    }
  end,
}
