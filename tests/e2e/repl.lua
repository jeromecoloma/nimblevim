-- tools.repl switched on mid-session: iron.nvim installs and loads on the first key, each key reaches
-- it, and a real python3 (ipython when installed) runs the code sent to it. repl.json starts with
-- the module off.
local t = require("e2e.helper")

vim.o.swapfile = false
local Config = require("lazy.core.config")
local modules = require("nimblevim.modules")

t.check("lazy.nvim has nothing left to install", t.wait_lazy(300000))
t.check("tools.repl is off at start", not modules.is_on("tools.repl"))
t.check("iron.nvim is not known to lazy at start", Config.plugins["iron.nvim"] == nil)
t.check("<leader>rl does nothing while off", vim.fn.maparg("<leader>rl", "n") == "")

local res = modules.enable("tools.repl")
t.check("switching tools.repl on works live", res.ok and res.live, res.message)
local iron = Config.plugins["iron.nvim"]
t.check("iron.nvim is installed", iron and iron._.installed)
t.check("from its new home", iron and iron.url:find("Vigemus/iron.nvim", 1, true), iron and iron.url)
t.check("and waits for the first key", iron and not iron._.loaded)

local KEYS = {
  { "n", "<leader>rr" },
  { "n", "<leader>rR" },
  { "n", "<leader>rs" },
  { "n", "<leader>rl" },
  { "n", "<leader>rf" },
  { "n", "<leader>rc" },
  { "x", "<leader>rc" },
  { "n", "<leader>rp" },
  { "n", "<leader>rb" },
  { "n", "<leader>rj" },
  { "n", "<leader>rx" },
}
for _, k in ipairs(KEYS) do
  local map = vim.fn.maparg(k[2], k[1], false, true)
  t.check(("%s %s is mapped"):format(k[1], k[2]), map.desc and map.desc:find("^REPL: "), vim.inspect(map))
end

local clashes = vim.tbl_filter(function(c)
  return vim.tbl_contains(c.owners, "tools.repl")
end, require("nimblevim.keys").clashes())
t.check("no REPL key clashes with another key", #clashes == 0, vim.inspect(clashes))

local dir = vim.fs.joinpath(vim.fn.stdpath("cache"), "repl")
vim.fn.delete(dir, "rf")
vim.fn.mkdir(dir, "p")
local path = dir .. "/sample.py"
vim.fn.writefile({
  'print("line", 6 * 7)',
  "",
  'print("para", 1 + 1)',
  'print("para", 1 + 2)',
  "",
  'print("sel", 2 * 2)',
  "",
  'print("motion", 3 * 3)',
  "",
  "# %%",
  'print("block", 10 * 10)',
  "# %%",
  'print("last", 7 * 3)',
}, path)
local src = t.edit(path)
t.check("the file is Python", vim.bo.filetype == "python", vim.bo.filetype)
local function at(row)
  vim.api.nvim_set_current_buf(src)
  vim.api.nvim_win_set_cursor(0, { row, 0 })
end

local function meta()
  return require("iron.state").get_repl("python")
end
local function text()
  local m = meta()
  return m
      and vim.api.nvim_buf_is_loaded(m.bufnr)
      and table.concat(vim.api.nvim_buf_get_lines(m.bufnr, 0, -1, false), "\n")
    or ""
end
local function count(line)
  local n = 0
  for l in (text() .. "\n"):gmatch("([^\n]*)\n") do
    if vim.trim(l) == line then
      n = n + 1
    end
  end
  return n
end
local function shown()
  local m = meta()
  return m and vim.fn.bufwinid(m.bufnr) ~= -1
end
local function program(m)
  local pid = vim.fn.jobpid(m.job)
  return vim.trim(vim.fn.system({ "ps", "-o", "command=", "-p", tostring(pid) }))
end

-- <leader>rs starts the REPL beside the file and keeps the cursor in the file.
at(1)
t.keys("<leader>rs")
t.check("<leader>rs loads iron.nvim", iron._.loaded ~= nil)
t.check(
  "and starts a REPL",
  t.wait(10000, function()
    return meta() ~= nil
  end)
)
local first = meta()
t.check("the REPL runs Python", program(first):find("python"), program(first))
t.check(
  "it shows a prompt",
  t.wait(15000, function()
    return text():find(">>>") or text():find("In %[")
  end),
  text()
)
t.check("the REPL is shown", shown())
t.check("the cursor stays in the file", vim.api.nvim_get_current_buf() == src)
t.keys("<leader>rs")
t.check("<leader>rs again keeps the same REPL shown", meta() == first and shown())

local function sent(name, line, n)
  t.check(
    name,
    t.wait(10000, function()
      return count(line) >= n
    end),
    text()
  )
end

at(1)
t.keys("<leader>rl")
sent("<leader>rl sends the line and its output appears", "line 42", 1)

at(3)
t.keys("<leader>rp")
sent("<leader>rp sends the paragraph", "para 3", 1)
t.check("both of its lines", count("para 2") == 1, text())

at(6)
t.keys("V<leader>rc")
sent("<leader>rc sends the selection", "sel 4", 1)
t.keys("<Esc>")

at(8)
t.keys("<leader>rc_")
sent("<leader>rc sends a motion", "motion 9", 1)

at(11)
t.keys("<leader>rb")
sent("<leader>rb sends the # %% block", "block 100", 1)
t.check("and stays on the line", vim.api.nvim_win_get_cursor(0)[1] == 11)
t.keys("<leader>rj")
sent("<leader>rj sends the block", "block 100", 2)
t.check(
  "and moves to the next block",
  vim.api.nvim_win_get_cursor(0)[1] == 12,
  vim.inspect(vim.api.nvim_win_get_cursor(0))
)

at(1)
t.keys("<leader>rf")
sent("<leader>rf sends the file", "last 21", 1)
t.check("all of it", count("line 42") == 2, text())

t.keys("<leader>rr")
t.check(
  "<leader>rr hides the REPL",
  t.wait(2000, function()
    return not shown()
  end)
)
t.check("which keeps running", vim.fn.jobwait({ first.job }, 0)[1] == -1)
t.keys("<leader>rr")
t.check("<leader>rr shows it again", t.wait(2000, shown))
at(1)

-- Ctrl-L reaches the REPL: Python redraws its prompt at the top of the window.
local before = #vim.api.nvim_buf_get_lines(first.bufnr, 0, -1, false)
local sends = {}
local ll = require("iron.lowlevel")
local send_to_repl = ll.send_to_repl
ll.send_to_repl = function(m, data)
  sends[#sends + 1] = data
  return send_to_repl(m, data)
end
t.keys("<leader>rx")
ll.send_to_repl = send_to_repl
t.check("<leader>rx sends Ctrl-L to the REPL", sends[1] == string.char(12), vim.inspect(sends))
t.check("the REPL is still there", meta() == first and before > 0)

t.keys("<leader>rR")
t.check(
  "<leader>rR starts a new REPL",
  t.wait(10000, function()
    return meta() and meta() ~= first
  end)
)
t.check("the old one is gone", not vim.api.nvim_buf_is_loaded(first.bufnr))
t.check(
  "the new one runs Python too",
  t.wait(15000, function()
    return text():find(">>>") or text():find("In %[")
  end),
  text()
)
at(1)
t.keys("<leader>rl")
sent("and takes code", "line 42", 1)

-- In a file iron has no REPL for, a key says so in one line.
local messages = {}
local notify = vim.notify
vim.notify = function(msg, ...)
  messages[#messages + 1] = msg
  return notify(msg, ...)
end
t.edit(dir .. "/notes.txt")
t.keys("<leader>rs")
vim.notify = notify
t.check(
  "a key in a file with no filetype says why",
  messages[1] and messages[1]:find("^REPL: ") and not messages[1]:find("\n"),
  vim.inspect(messages)
)

vim.fn.jobstop(meta().job)
