-- tools.repl switched on mid-session: iron.nvim installs and loads on the first key, each key reaches
-- it, and a real python3 (ipython when installed) runs the code sent to it. The REPL is a split on
-- the right as the Repl drawing shows it: title row, padding, transcript colours, key row.
-- repl.json starts with the module off.
local t = require("e2e.helper")
local p = require("nimblevim.theme.palette")

vim.o.swapfile = false
vim.o.columns, vim.o.lines = 150, 42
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

-- The look: a split right of the file, 74 cells with its separator, the title row above it.
local side = require("nimblevim.ui.termside")
local sidebar = require("nimblevim.ui.sidebar")
local replwin = vim.fn.bufwinid(first.bufnr)
t.check("the REPL is a split, not a float", vim.api.nvim_win_get_config(replwin).relative == "")
t.check(
  "on the right half",
  vim.api.nvim_win_get_position(replwin)[2] == 77 and vim.api.nvim_win_get_width(replwin) == 72,
  vim.inspect({ vim.api.nvim_win_get_position(replwin), vim.api.nvim_win_get_width(replwin) })
)
t.check("the file keeps 76 cells", vim.api.nvim_win_get_width(0) == 76, vim.api.nvim_win_get_width(0))
local parts = side.parts(replwin) or {}
-- As drawn, the last column stays blank: Python wraps its lines a cell before the screen's edge.
t.check(
  "a blank deep column on its right",
  parts.margin
    and vim.api.nvim_win_get_width(parts.margin) == 0
    and vim.wo[replwin].fillchars:find("vert: ", 1, true) ~= nil
    and vim.wo[replwin].winhighlight:find("WinSeparator:NimbleList", 1, true) ~= nil,
  vim.inspect(parts)
)
t.check("with a title row above it and a blank row below it", parts.header and parts.footer)
local header = parts.header and vim.api.nvim_win_get_buf(parts.header)
local icons = require("nimblevim.ui.icons")
t.check(
  "the title row: blank, then Python REPL after its icon",
  header
    and vim.deep_equal(
      vim.api.nvim_buf_get_lines(header, 0, -1, false),
      { "", icons.get("ui.repl").glyph .. " Python REPL" }
    ),
  header and vim.inspect(vim.api.nvim_buf_get_lines(header, 0, -1, false))
)
local right = header
  and vim.api.nvim_buf_get_extmarks(header, -1, 0, -1, { details = true, type = "virt_text" })[1]
local shown_meta = right and right[4].virt_text[2][1]
local python = vim.fn.executable("ipython") == 1 and "ipython" or "python3"
t.check("and the program on its right", shown_meta == python, shown_meta)
t.check(
  "after the python icon",
  right and vim.deep_equal(right[4].virt_text[1], icons.chunk("file.python")),
  right and vim.inspect(right[4].virt_text)
)
-- Cells as drawn: the panel starts at column 76 (its separator), the title's icon 3 cells in.
local cells = {
  { 79, icons.get("ui.repl").glyph, "NimbleIconMuted" },
  { 81, "P", "NimbleListTitle" },
}
for _, c in ipairs(cells) do
  local cell = t.cell(2, c[1])
  t.check(
    ("the title row's cell %d is %s in its colour"):format(c[1], c[3]),
    cell.char == c[2] and cell.fg == t.hex(c[3]) and cell.bg == t.hex("NimbleList", "bg"),
    vim.inspect(cell)
  )
end
t.check(
  "the title row is 3 rows with its band",
  parts.header and vim.api.nvim_win_get_position(replwin)[1] == 4,
  parts.header and vim.api.nvim_win_get_position(replwin)[1]
)
t.check(
  "the REPL stops a row above the key row",
  vim.api.nvim_win_get_position(replwin)[1] + vim.api.nvim_win_get_height(replwin) == vim.o.lines - 2,
  vim.api.nvim_win_get_height(replwin)
)
t.check("2 cells of padding inside the separator", vim.wo[replwin].foldcolumn == "2", vim.wo[replwin].foldcolumn)
t.check("no number or band", not vim.wo[replwin].number and not vim.wo[replwin].cursorline)
t.check("on the deep background", vim.wo[replwin].winhighlight:find("Normal:NimbleList", 1, true) ~= nil)
t.check("NimbleList is deep", t.hex("NimbleList", "bg") == p.bg_deep, t.hex("NimbleList", "bg"))
local groups = {}
vim.api.nvim_win_call(replwin, function()
  for _, m in ipairs(vim.fn.getmatches()) do
    groups[m.group] = true
  end
end)
t.check(
  "the transcript is coloured: prompts, continuations, tracebacks, errors, results",
  groups.NimbleReplPrompt and groups.NimbleReplMuted and groups.NimbleReplError and groups.NimbleReplOutput,
  vim.inspect(groups)
)
t.check("prompts in leaf bold", t.hex("NimbleReplPrompt") == p.leaf and vim.api.nvim_get_hl(0, { name = "NimbleReplPrompt" }).bold)
t.check("errors in the error colour", t.hex("NimbleReplError") == p.error)
t.check("results bright", t.hex("NimbleReplOutput") == p.fg_bright)
t.check(
  "the key row shows while the REPL is visible, the file focused",
  t.wait(1000, function()
    return sidebar.current() == "repl"
  end),
  sidebar.current()
)
local row = sidebar.text() or ""
t.check(
  "with the REPL keys",
  row:find("^   Python REPL    space rl send line    space rp send paragraph    space rc send selection    space rf send file")
    and row:find("space rr hide   $"),
  row
)
-- Focus that lands on the title row goes on to the REPL.
vim.api.nvim_set_current_win(parts.header)
t.check("the title row hands focus to the REPL", vim.api.nvim_get_current_win() == replwin)
vim.cmd.wincmd("p")
vim.api.nvim_set_current_buf(src)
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
local last_sent = vim.iter(vim.api.nvim_buf_get_extmarks(src, -1, 0, -1, { details = true })):find(function(m)
  return m[4].hl_group == "IronLastSent"
end)
t.check("the lines sent keep their look", last_sent == nil, vim.inspect(last_sent))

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
t.check("its rows go with it", not vim.api.nvim_win_is_valid(parts.header) and not vim.api.nvim_win_is_valid(parts.footer))
t.check(
  "and the key row",
  t.wait(1000, function()
    return sidebar.current() ~= "repl"
  end)
)
t.check("the file has the screen back", vim.api.nvim_win_get_width(0) == vim.o.columns, vim.api.nvim_win_get_width(0))
t.keys("<leader>rr")
t.check("<leader>rr shows it again", t.wait(2000, shown))
replwin = vim.fn.bufwinid(first.bufnr)
t.check("beside the file again, with its title row", side.parts(replwin) and side.parts(replwin).header ~= nil)
t.check("and its padding", vim.wo[replwin].foldcolumn == "2", vim.wo[replwin].foldcolumn)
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
replwin = vim.fn.bufwinid(meta().bufnr)
t.check(
  "in the same window, with its padding and no band",
  vim.wo[replwin].foldcolumn == "2" and not vim.wo[replwin].number and not vim.wo[replwin].cursorline,
  vim.inspect({ vim.wo[replwin].foldcolumn, vim.wo[replwin].number, vim.wo[replwin].cursorline })
)
-- A restart puts a new terminal in the same window; it starts with the window's own values, so
-- it starts as wide as the padding leaves, not with the file window's number column.
local function window_value(name)
  return vim.api.nvim_get_option_value(name, { win = replwin, scope = "global" })
end
t.check(
  "which a new terminal in that window starts with",
  window_value("foldcolumn") == "2" and not window_value("number") and not window_value("cursorline"),
  vim.inspect({ window_value("foldcolumn"), window_value("number"), window_value("cursorline") })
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
