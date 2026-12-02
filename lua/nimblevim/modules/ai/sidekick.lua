-- sidekick.nvim's AI CLI terminal, as the old config set it up, in the sidebar look on the right
-- with a key row while it shows. Its Copilot next-edit suggestions are off: they need the Copilot
-- language server and a <Tab> key the plan does not have.

-- Drawn 64 cells wide at 150 columns, separator included.
local PANEL = 64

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

-- The title row and the key row. The space a keys work from the file or Normal mode: in the
-- terminal's own mode, space goes to the tool.
local function sidebar()
  local side = require("nimblevim.ui.termside")
  vim.api.nvim_create_autocmd("BufWinEnter", {
    group = vim.api.nvim_create_augroup("nimblevim.sidekick", { clear = true }),
    callback = function(ev)
      if vim.bo[ev.buf].filetype ~= "sidekick_terminal" then
        return
      end
      local win = vim.fn.bufwinid(ev.buf)
      if win ~= -1 and vim.api.nvim_win_get_config(win).relative == "" then
        local tool = vim.b[ev.buf].sidekick_cli
        side.dress(win, { title = "AI assistant", icon = "ui.ai", meta = tool and tool.name, panel = PANEL })
      end
    end,
  })
  require("nimblevim.ui.sidebar").watch("ai", {
    filetype = "sidekick_terminal",
    when = "visible",
    title = "AI assistant",
    keys = {
      { "<leader>aa", "hide" },
      { "<leader>af", "send the file" },
      { "<leader>av", "send the selection" },
      { "<leader>ap", "pick a prompt" },
      { "<leader>as", "pick a tool", right = true },
    },
  })
end

-- sidekick marks each tool's state in its tool list (space as) with Nerd Font glyphs: none, and
-- "not installed" after a tool that is missing.
local ICONS = {
  nes = "",
  attached = "",
  started = "",
  installed = "",
  missing = "",
  external_attached = "",
  external_started = "",
  terminal_attached = "",
  terminal_started = "",
}

local function plain_tools()
  local select = require("sidekick.cli.ui.select")
  local format = select.format
  select.format = function(state, picker)
    local out, after_icon = {}, false
    for _, part in ipairs(format(state, picker)) do
      if part[1] ~= "" and not (after_icon and part[1] == " ") then
        out[#out + 1] = part
      end
      after_icon = part[1] == ""
    end
    if not state.installed then
      out[#out + 1] = { "  not installed", "NimbleListMeta" }
    end
    return out
  end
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
        opts = function()
          local side = require("nimblevim.ui.termside")
          return {
            nes = { enabled = false },
            cli = {
              mux = { backend = "tmux", enabled = vim.fn.executable("tmux") == 1 },
              win = {
                layout = "right",
                config = function(terminal)
                  terminal.opts.split.width = side.width(PANEL)
                end,
                wo = {
                  winhighlight = side.winhighlight,
                  foldcolumn = side.wo.foldcolumn,
                  fillchars = side.wo.fillchars,
                },
              },
            },
            -- Its Copilot status handler would replace copilot.vim's own on the same client.
            copilot = { status = { enabled = false } },
            ui = { icons = ICONS },
          }
        end,
        config = function(_, opts)
          require("sidekick").setup(opts)
          plain_tools()
          sidebar()
        end,
      },
    }
  end,
}
