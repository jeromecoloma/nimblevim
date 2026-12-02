-- editor.session: switched on mid-session, then a round trip through fresh starts (second nvims on
-- the same root): open two files and quit, start with no file and the start screen offers them back.
-- A start with a file and a restart from the panel restore nothing. session.json starts it off.

local function start_lines()
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    local buf = vim.api.nvim_win_get_buf(win)
    if vim.bo[buf].filetype == "nimblestart" then
      return table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n")
    end
  end
end

-- The second nvim: report what it shows, press SESSION_PROBE_KEYS on the start screen, report
-- again, quit.
if vim.env.SESSION_PROBE_OUT then
  vim.api.nvim_exec_autocmds("UIEnter", { modeline = false })
  vim.wait(10000, function()
    return vim.g.did_very_lazy
  end)
  local restart = require("nimblevim.panel.restart")
  if vim.g.nimblevim_resuming then
    vim.wait(10000, function()
      return vim.fn.filereadable(restart.session_path()) == 0
    end)
  end
  local function report()
    local bufs = {}
    for _, b in ipairs(vim.api.nvim_list_bufs()) do
      if vim.bo[b].buflisted and vim.api.nvim_buf_get_name(b) ~= "" then
        bufs[vim.fn.fnamemodify(vim.api.nvim_buf_get_name(b), ":t")] = vim.bo[b].filetype
      end
    end
    return {
      start = start_lines() or vim.NIL,
      bufs = bufs,
      current = vim.fn.expand("%:t"),
      panel = require("nimblevim.panel").is_open(),
    }
  end
  local session = require("nimblevim.modules").get("editor.session")
  local out = {
    before = report(),
    resuming = vim.g.nimblevim_resuming or false,
    command = vim.fn.exists(":NimbleSession") == 2,
    file = session.file(),
  }
  if vim.env.SESSION_PROBE_KEYS then
    vim.api.nvim_feedkeys(vim.env.SESSION_PROBE_KEYS, "x", false)
    vim.wait(200)
    out.after = report()
  end
  out.errmsg = vim.v.errmsg
  out.messages = vim.fn.execute("messages")
  vim.fn.writefile({ vim.json.encode(out) }, vim.env.SESSION_PROBE_OUT)
  vim.cmd("qall")
  return
end

local t = require("e2e.helper")
local modules = require("nimblevim.modules")

vim.o.swapfile = false
local messages = {}
local notify = vim.notify
vim.notify = function(msg, ...)
  messages[#messages + 1] = msg
  return notify(msg, ...)
end

t.check("lazy.nvim has nothing left to install", t.wait_lazy(300000))
t.check("editor.session is off at start", not modules.running("editor.session"))
t.check("no :NimbleSession while it is off", vim.fn.exists(":NimbleSession") == 0)

vim.cmd("NimbleOn editor.session")
t.check(
  ":NimbleOn editor.session finishes live",
  vim.list_contains(messages, "Nimble Vim: editor.session is on"),
  vim.inspect(messages)
)
t.check(":NimbleSession exists", vim.fn.exists(":NimbleSession") == 2)
t.check("it saves on quit", #vim.api.nvim_get_autocmds({ group = "nimblevim.session", event = "VimLeavePre" }) == 1)

local root = vim.fs.joinpath(vim.fn.stdpath("cache"), "session")
vim.fn.delete(root, "rf")
local project = root .. "/project"
local empty = root .. "/empty"
vim.fn.mkdir(project, "p")
vim.fn.mkdir(empty, "p")
vim.fn.writefile({ "alpha" }, project .. "/a.txt")
vim.fn.writefile({ "return 1" }, project .. "/b.lua")
vim.fn.writefile({ "gamma" }, project .. "/c.txt")

local function start(name, args, opts)
  opts = opts or {}
  local out = root .. "/" .. name .. ".json"
  local env = { SESSION_PROBE_OUT = out, SESSION_PROBE_KEYS = opts.keys }
  for k, v in pairs(opts.env or {}) do
    env[k] = v
  end
  local cmd = {
    "nvim",
    "--headless",
    "--cmd",
    "autocmd VimEnter * ++once lua vim.schedule(function() dofile(" .. vim.inspect(t.test) .. ") end)",
  }
  vim.list_extend(cmd, args)
  local res = vim.system(cmd, { cwd = opts.cwd or project, env = env, stdin = false }):wait(60000)
  local ok, got = pcall(function()
    return vim.json.decode(table.concat(vim.fn.readfile(out), "\n"))
  end)
  t.check(name .. ": nvim reports", res.code == 0 and ok, res.code .. " " .. tostring(got) .. (res.stderr or ""))
  t.check(name .. ": no errors", got.errmsg == "", got.errmsg)
  return got
end

local first = start("two files", { "a.txt", "b.lua" })
t.check("with files there is no start screen", first.before.start == vim.NIL, vim.inspect(first))
local saved = first.file
t.check("quitting saves the session", vim.fn.filereadable(saved) == 1, saved)
t.check("in the state folder", vim.startswith(saved, vim.fn.stdpath("state")), saved)

local back = start("no file", {}, { keys = "s" })
t.check("with no file the start screen shows", back.before.start ~= vim.NIL, vim.inspect(back))
t.check("it offers the session", back.before.start:find("Last session", 1, true), back.before.start)
local text_icon = require("nimblevim.ui.icons").get("file.text").glyph
t.check("and the file last opened here", back.before.start:find("1  " .. text_icon .. " a.txt", 1, true), back.before.start)
t.check("nothing is restored before asked", vim.tbl_isempty(back.before.bufs), vim.inspect(back.before))
t.check("s brings both files back", back.after.bufs["a.txt"] and back.after.bufs["b.lua"], vim.inspect(back.after))
t.check(
  "a.txt is current, with its file type",
  back.after.current == "a.txt" and back.after.bufs["a.txt"] == "text",
  vim.inspect(back.after)
)
t.check("the start screen is gone", back.after.start == vim.NIL, vim.inspect(back.after))

local other = start("one file", { "c.txt" })
t.check(
  "a file argument restores nothing",
  vim.deep_equal(vim.tbl_keys(other.before.bufs), { "c.txt" }),
  vim.inspect(other)
)
t.check("and shows no start screen", other.before.start == vim.NIL, vim.inspect(other))

-- A folder with nothing saved does not offer it: s does nothing there.
local none = start("empty folder", {}, { cwd = empty, keys = "s" })
t.check(
  "no session, Last session is not offered",
  none.before.start ~= vim.NIL and not none.before.start:find("session", 1, true),
  vim.inspect(none)
)
t.check("nothing opened there yet", none.before.start:find("Nothing opened in this folder yet.", 1, true), none.before.start)
t.check("s restores nothing there", vim.tbl_isempty(none.after.bufs), vim.inspect(none.after))
t.check("and says nothing", not none.messages:find("session", 1, true), none.messages)
t.check("and leaves the start screen up", none.after.start ~= vim.NIL, vim.inspect(none.after))

local panel = start("modules", {}, { cwd = empty, keys = "m" })
t.check("the start screen offers Modules", panel.before.start:find("Modules", 1, true), panel.before.start)
t.check("the panel is closed before m", panel.before.panel == false, vim.inspect(panel.before))
t.check("m opens the panel", panel.after.panel == true, vim.inspect(panel.after))

-- A restart from the panel: its own session reopens, and neither the start screen nor this module
-- gets in the way.
local restart = require("nimblevim.panel.restart")
vim.cmd.edit(vim.fn.fnameescape(project .. "/a.txt"))
vim.cmd("mksession! " .. vim.fn.fnameescape(restart.session_path()))
local resumed = start("restart", {}, { env = { NIMBLEVIM_RESUME = "1" } })
t.check("a restart is resuming", resumed.resuming == true, vim.inspect(resumed))
t.check("a restart shows no start screen", resumed.before.start == vim.NIL, vim.inspect(resumed))
t.check(
  "a restart reopens its own files",
  vim.deep_equal(vim.tbl_keys(resumed.before.bufs), { "a.txt" }),
  vim.inspect(resumed)
)

-- Off after a restart: the start screen no longer offers the session.
vim.cmd("NimbleOff editor.session")
local off = start("session off", {})
t.check("off, no :NimbleSession", off.command == false, vim.inspect(off))
t.check(
  "off, the start screen offers no session",
  off.before.start ~= vim.NIL and not off.before.start:find("Last session", 1, true),
  vim.inspect(off)
)
