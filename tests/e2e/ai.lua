-- The AI modules. ai.json starts with ai.sidekick and ai.copilot on; ai.claudecode is switched on
-- mid-session. No account is used: the AI tools sidekick would start are stubbed or replaced by
-- cat, copilot.vim gets a Node.js that does not exist, and Claude Code itself is never started.
local t = require("e2e.helper")

vim.o.swapfile = false
local Config = require("lazy.core.config")
local modules = require("nimblevim.modules")
local keys = require("nimblevim.keys")
local state = require("nimblevim.state")

local dir = vim.fs.joinpath(vim.fn.stdpath("cache"), "ai")
vim.fn.delete(dir, "rf")
vim.fn.mkdir(dir, "p")
-- sidekick looks for AI tools running in tmux; give it an empty tmux of its own.
vim.env.TMUX = nil
vim.env.TMUX_TMPDIR = dir
-- claudecode.nvim writes its lock file for Claude Code under here.
vim.env.CLAUDE_CONFIG_DIR = dir .. "/claude"

t.check("lazy.nvim has nothing left to install", t.wait_lazy(300000))

local function plugin(name, repo)
  local p = Config.plugins[name]
  t.check(name .. " is installed", p and p._.installed)
  t.check(name .. " comes from " .. repo, p and p.url:find(repo, 1, true), p and p.url)
  t.check(name .. " waits until it is used", p and not p._.loaded)
  return p
end
local sidekick = plugin("sidekick.nvim", "folke/sidekick.nvim")
local copilot = plugin("copilot.vim", "github/copilot.vim")
t.check("claudecode.nvim is not known while its module is off", Config.plugins["claudecode.nvim"] == nil)

local function mapped(mode, lhs, owner)
  local map = vim.fn.maparg(lhs, mode, false, true)
  t.check(("%s %s is mapped"):format(mode, lhs), map.lhs ~= nil, owner)
  return map
end
for _, k in ipairs({
  { "n", "<leader>aa" },
  { "n", "<leader>ac" },
  { "n", "<leader>as" },
  { "n", "<leader>at" },
  { "x", "<leader>at" },
  { "n", "<leader>af" },
  { "x", "<leader>av" },
  { "n", "<leader>ap" },
  { "x", "<leader>ap" },
}) do
  t.check(k[1] .. " " .. k[2] .. " is sidekick's", mapped(k[1], k[2]).desc:find("^AI assistant"))
end
local accept = mapped("i", "<C-e>")
t.check(
  "Copilot accepts with insert-mode <C-e>",
  accept.expr == 1 and accept.desc:find("^Copilot"),
  vim.inspect(accept)
)
t.check("<Tab> is not Copilot's", not vim.fn.maparg("<Tab>", "i"):find("copilot"), vim.fn.maparg("<Tab>", "i"))

-- The AI modules do not share a key with each other or with any other module, on or off.
local clashes = vim.tbl_filter(function(c)
  return c.owners[1]:find("^ai%.") or c.owners[2]:find("^ai%.")
end, keys.clashes())
t.check("no AI key clashes with another key", #clashes == 0, vim.inspect(clashes))

-- sidekick: the first key loads it. A real tool list comes up; nothing is picked.
local sample = dir .. "/sample.lua"
vim.fn.writefile({ "local one = 1", "local two = 2", "return one + two" }, sample)
local buf = t.edit(sample)
local select = vim.ui.select
local offered
vim.ui.select = function(items, _, cb)
  offered = items
  cb(nil)
end
t.keys("<leader>as")
t.check("<leader>as loads sidekick", sidekick._.loaded ~= nil)
t.check(
  "and lists the AI tools",
  t.wait(2000, function()
    return offered and #offered > 5
  end),
  offered and #offered
)
local names = vim.tbl_map(function(s)
  return s.tool.name
end, offered or {})
t.check("Claude is one", vim.tbl_contains(names, "claude"), vim.inspect(names))
vim.ui.select = select
t.check("next-edit suggestions are off", require("sidekick.config").nes.enabled == false)
t.check(":Sidekick exists", vim.fn.exists(":Sidekick") == 2)

-- Each key reaches its sidekick call, with the tool the setting names.
local cli = require("sidekick.cli")
local calls = {}
local real = {}
for _, fn in ipairs({ "toggle", "select", "send", "prompt" }) do
  real[fn] = cli[fn]
  cli[fn] = function(opts)
    calls[#calls + 1] = { fn = fn, opts = opts, mode = vim.api.nvim_get_mode().mode }
  end
end
local function press(lhs, fn, want, name)
  calls = {}
  t.keys(lhs)
  local c = calls[1]
  local ok = c and c.fn == fn
  for k, v in pairs(want or {}) do
    ok = ok and c.opts and vim.deep_equal(c.opts[k], v)
  end
  t.check(name, ok, vim.inspect(calls))
  return c
end
press("<leader>aa", "toggle", { name = "claude" }, "<leader>aa shows or hides Claude, the default tool")
press("<leader>ac", "toggle", { name = "claude", focus = true }, "<leader>ac opens Claude")
press("<leader>as", "select", nil, "<leader>as picks a tool")
press("<leader>at", "send", { msg = "{this}", name = "claude" }, "<leader>at sends this")
local c = press("V<leader>at", "send", { msg = "{this}" }, "<leader>at sends this, from a selection")
t.check("while the selection is still there", c and c.mode == "V", c and c.mode)
t.keys("<Esc>")
press("<leader>af", "send", { msg = "{file}", name = "claude" }, "<leader>af sends the file")
c = press("V<leader>av", "send", { msg = "{selection}", name = "claude" }, "<leader>av sends the selection")
t.check("while the selection is still there", c and c.mode == "V", c and c.mode)
t.keys("<Esc>")
c = press("<leader>ap", "prompt", nil, "<leader>ap picks a prompt")
calls = {}
c.opts.cb("explain", { { { "Explain this" } } })
t.check("and sends the picked one to Claude", calls[1] and calls[1].fn == "send" and calls[1].opts.name == "claude")
press("V<leader>ap", "prompt", nil, "<leader>ap picks a prompt, from a selection")
t.keys("<Esc>")

local def = modules.get("ai.sidekick").settings.tool
t.check(
  "the AI tool setting offers ask and Claude",
  vim.tbl_contains(def.choices, "ask") and def.choices[2] == "claude"
)
t.check("and reads it each time", def.live == true)
state.set_setting("ai.sidekick", "tool", "codex", def.default)
press("<leader>aa", "toggle", { name = "codex" }, "with the setting on codex, <leader>aa opens codex")
state.set_setting("ai.sidekick", "tool", "ask", def.default)
c = press("<leader>aa", "toggle", nil, "with ask, <leader>aa lets sidekick ask")
t.check("naming no tool", c and c.opts.name == nil, c and vim.inspect(c.opts))
state.set_setting("ai.sidekick", "tool", def.default, def.default)
for fn, f in pairs(real) do
  cli[fn] = f
end

-- A real session, with cat standing in for an AI tool: the file reference reaches its terminal.
-- The setting is ask here, and nothing is picked, so no real tool can start.
local sk = require("sidekick.config")
sk.cli.mux.enabled = false
sk.cli.tools.fake = { cmd = { "cat" } }
state.set_setting("ai.sidekick", "tool", "ask", def.default)
vim.ui.select = function(_, _, cb)
  cb(nil)
end
vim.api.nvim_set_current_buf(buf)
cli.toggle({ name = "fake", focus = false })
local function term()
  for _, b in ipairs(vim.api.nvim_list_bufs()) do
    if vim.bo[b].buftype == "terminal" and vim.api.nvim_buf_get_name(b):find("cat") then
      return b
    end
  end
end
t.check("sidekick starts the tool in a terminal", t.wait(5000, term))
t.check(
  "and attaches to it",
  t.wait(5000, function()
    return #require("sidekick.cli.state").get({ attached = true }) == 1
  end)
)
t.keys("<leader>af")
-- cat prints no prompt, so sidekick sends after its 5 second wait for one. The sidebar is narrow:
-- the terminal wraps the path, so its rows are joined as they are.
t.check(
  "<leader>af goes to the running session",
  t.wait(10000, function()
    return table.concat(vim.api.nvim_buf_get_lines(term(), 0, -1, false), ""):find("sample.lua", 1, true)
  end),
  table.concat(vim.api.nvim_buf_get_lines(term(), 0, -1, false), "\n")
)
cli.close({ name = "fake" })
vim.ui.select = select
state.set_setting("ai.sidekick", "tool", def.default, def.default)

-- sidekick leaves the Copilot client's status handler alone, which copilot.vim needs.
local mine = function() end
local client_id = vim.lsp.start({
  name = "GitHub Copilot",
  cmd = function()
    return {
      request = function(method, _, callback)
        if method == "initialize" then
          callback(nil, { capabilities = {} })
        end
        return true, 1
      end,
      notify = function()
        return true
      end,
      is_closing = function()
        return false
      end,
      terminate = function() end,
    }
  end,
  handlers = { didChangeStatus = mine },
}, { bufnr = buf })
t.check(
  "a client named like copilot.vim's attaches",
  t.wait(2000, function()
    return #vim.lsp.get_clients({ bufnr = buf, name = "GitHub Copilot" }) == 1
  end)
)
vim.wait(200)
t.check("its status handler is still its own", vim.lsp.get_client_by_id(client_id).handlers.didChangeStatus == mine)
vim.lsp.stop_client(client_id, true)

-- copilot.vim loads on insert and starts its server. Here it finds neither npx nor Node.js and
-- says so, and <C-e> with no suggestion is Enter.
vim.g.copilot_npx_command = "nimble-no-such-npx"
vim.g.copilot_node_command = "nimble-no-such-node"
vim.api.nvim_set_current_buf(buf)
vim.api.nvim_win_set_cursor(0, { 1, 0 })
t.keys("i<Esc>")
t.check("insert mode loads copilot.vim", copilot._.loaded ~= nil)
t.check(":Copilot exists", vim.fn.exists(":Copilot") == 2)
for _, k in ipairs({
  { "<M-]>", "copilot-next" },
  { "<M-[>", "copilot-previous" },
  { "<M-\\>", "copilot-suggest" },
  { "<M-Right>", "copilot-accept-word" },
  { "<M-C-Right>", "copilot-accept-line" },
}) do
  local plug = "<Plug>(" .. k[2] .. ")"
  t.check(k[1] .. " goes to " .. plug, vim.fn.maparg(k[1], "i") == plug, vim.fn.maparg(k[1], "i"))
  t.check("which copilot.vim has set", vim.fn.maparg(plug, "i") ~= "")
end
t.check("it does not take <Tab>", not vim.fn.maparg("<Tab>", "i"):find("copilot"), vim.fn.maparg("<Tab>", "i"))
local status = ""
t.check(
  "it tried to start and says Node.js is missing",
  t.wait(5000, function()
    status = vim.api.nvim_exec2("Copilot status", { output = true }).output
    return status:find("nimble%-no%-such%-node")
  end),
  status
)
local before = vim.api.nvim_buf_line_count(buf)
t.keys("A<C-e><Esc>")
t.check("<C-e> with no suggestion is Enter", vim.api.nvim_buf_line_count(buf) == before + 1)
vim.cmd([[
  function! copilot#Accept(...) abort
    return "ACCEPTED"
  endfunction
]])
t.keys("A<C-e><Esc>")
t.check(
  "<C-e> takes what copilot#Accept gives",
  vim.api.nvim_get_current_line():find("ACCEPTED$"),
  vim.api.nvim_get_current_line()
)
vim.g.dismissed = 0
vim.cmd([[
  function! copilot#Dismiss() abort
    let g:dismissed += 1
    return ''
  endfunction
]])
t.keys("A<C-]><Esc>")
t.check("<C-]> dismisses through copilot.vim", vim.g.dismissed == 1, vim.g.dismissed)

-- While a suggestion shows (copilot.vim's extmark, faked here), the last screen row lists its keys.
local sidebar = require("nimblevim.ui.sidebar")
local suggestion = vim.api.nvim_create_namespace("github-copilot")
local own = require("nimblevim.theme.plugins").by_plugin(require("nimblevim.theme.palette"))["copilot.vim"]
t.check("the suggestion text is muted and italic", own.CopilotSuggestion.italic, vim.inspect(own))
t.check("no key row before a suggestion", sidebar.current() ~= "copilot")
local columns = vim.o.columns
vim.o.columns = 150
vim.api.nvim_buf_set_extmark(buf, suggestion, 0, 0, {
  id = 1,
  virt_text = { { "pty(): bool", "CopilotSuggestion" } },
  virt_text_pos = "overlay",
})
vim.cmd.redraw()
t.check(
  "a suggestion brings up its key row",
  t.wait(2000, function()
    return sidebar.current() == "copilot"
  end)
)
local row = sidebar.text() or ""
local alt = vim.fn.has("mac") == 1 and "Option" or "Alt"
t.check(
  "with the copilot icon, the title and the four keys",
  row:find(
    "^  "
      .. require("nimblevim.ui.icons").get("ui.copilot").glyph
      .. " Copilot suggestion    Ctrl%-e accept    Ctrl%-%] dismiss    "
      .. alt
      .. "%-right accept one word    "
      .. alt
      .. "%-%] next suggestion"
  ),
  row
)
t.check(
  "on the editor's background",
  vim.wo[sidebar.win()].winhighlight:find("Normal:Normal", 1, true),
  vim.wo[sidebar.win()].winhighlight
)
vim.api.nvim_buf_del_extmark(buf, suggestion, 1)
vim.cmd.redraw()
t.check(
  "and it goes with the suggestion",
  t.wait(2000, function()
    return sidebar.current() ~= "copilot"
  end)
)
vim.o.columns = columns

-- ai.claudecode on mid-session: its commands load it, the first starts the server, no keys.
local res = modules.enable("ai.claudecode")
t.check("switching ai.claudecode on works live", res.ok and res.live, res.message)
local cc = Config.plugins["claudecode.nvim"]
t.check("claudecode.nvim is installed", cc and cc._.installed)
t.check("from coder/claudecode.nvim", cc and cc.url:find("coder/claudecode.nvim", 1, true))
t.check("and waits for a command", cc and not cc._.loaded)
for _, cmd in ipairs({ "ClaudeCode", "ClaudeCodeSend", "ClaudeCodeAdd", "ClaudeCodeDiffAccept", "ClaudeCodeStatus" }) do
  t.check(":" .. cmd .. " exists", vim.fn.exists(":" .. cmd) == 2)
end
t.check("ai.claudecode has no keys", #keys.list("ai.claudecode") == 0)
vim.cmd("ClaudeCodeStatus")
t.check(":ClaudeCodeStatus loads claudecode.nvim", cc._.loaded ~= nil)
t.check(
  "which starts its server",
  t.wait(5000, function()
    return require("claudecode").state.server ~= nil and require("claudecode").state.port ~= nil
  end)
)
t.check(
  "and writes its lock file where Claude Code looks",
  t.wait(5000, function()
    return #vim.fn.glob(dir .. "/claude/ide/*.lock", true, true) == 1
  end)
)

-- With no claude program, :ClaudeCode says so.
local messages = {}
local notify = vim.notify
vim.notify = function(msg, level, ...)
  messages[#messages + 1] = { msg = msg, level = level }
  return notify(msg, level, ...)
end
require("claudecode.terminal").setup(nil, "nimble-no-such-claude", {})
pcall(vim.cmd, "ClaudeCode")
t.wait(3000, function()
  return #messages > 0
end)
vim.notify = notify
local said = table.concat(
  vim.tbl_map(function(m)
    return m.msg
  end, messages),
  "\n"
)
t.check("a missing claude program gives an error", said:find("nimble%-no%-such%-claude"), said)
vim.cmd("ClaudeCodeStop")
