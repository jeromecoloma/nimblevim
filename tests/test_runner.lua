-- Run with: make test
-- The test runner's sidebar (lua/nimblevim/ui/tests.lua) under nvim --clean, with a client that
-- stands in for neotest's: the rows with their icons, status words and counts, the window as drawn
-- (rows and cells from its left edge: without a UI the screen stays 80 wide), the last run, the
-- pass and fail icons in the file's gutter, and its keys.
local root = vim.fn.getcwd()
vim.opt.rtp:prepend(root)

local function check(name, ok, detail)
  if not ok then
    io.stderr:write("FAIL " .. name .. (detail and (": " .. tostring(detail)) or "") .. "\n")
    os.exit(1)
  end
  io.stdout:write("ok   " .. name .. "\n")
end

vim.cmd.colorscheme("nimble")
vim.o.laststatus, vim.o.cmdheight = 0, 0
-- The band shows in the current file window only (ui/band.lua); the sidebar leaves it.
vim.o.cursorline = true
require("nimblevim.ui.band").setup()

-- A position tree as neotest's: data(), children(), iter_nodes() and iter() over itself first.
local function node(data, children)
  local n = { _data = data, _children = children or {} }
  function n:data()
    return self._data
  end
  function n:children()
    return self._children
  end
  function n:iter_nodes()
    local out = {}
    local function walk(x)
      out[#out + 1] = x
      for _, c in ipairs(x._children) do
        walk(c)
      end
    end
    walk(self)
    local i = 0
    return function()
      i = i + 1
      if out[i] then
        return i, out[i]
      end
    end
  end
  function n:iter()
    local nodes = self:iter_nodes()
    return function()
      local i, x = nodes()
      if x then
        return i, x:data()
      end
    end
  end
  return n
end

-- neotest's paths are real ones.
local dir = vim.fn.tempname()
vim.fn.mkdir(dir .. "/tests/Unit", "p")
dir = vim.uv.fs_realpath(dir)
local file = dir .. "/tests/Unit/CartServiceTest.php"
local counts_id = file .. "::counts every item in the cart"
local subtotal_id = file .. "::adds up the subtotal"
local tree = node({ id = dir, type = "dir", name = "shop", path = dir }, {
  node({ id = dir .. "/tests", type = "dir", name = "tests", path = dir .. "/tests" }, {
    node({ id = dir .. "/tests/Unit", type = "dir", name = "Unit", path = dir .. "/tests/Unit" }, {
      node({ id = file, type = "file", name = "CartServiceTest.php", path = file, range = { 0, 0, 20, 0 } }, {
        node({
          id = counts_id,
          type = "test",
          name = "counts every item in the cart",
          path = file,
          range = { 5, 0, 11, 2 },
        }),
        node({ id = subtotal_id, type = "test", name = "adds up the subtotal", path = file, range = { 13, 0, 19, 2 } }),
      }),
    }),
  }),
})
local by_id = {}
for _, n in tree:iter_nodes() do
  by_id[n:data().id] = n
end

local results = {}
local client = { listeners = {} }
function client:get_adapters()
  return { "pest" }
end
function client:get_position(id)
  return id and by_id[id] or tree
end
function client:get_results()
  return results
end
function client:is_running()
  return false
end

local icons = require("nimblevim.ui.icons")
local function g(name)
  return icons.get(name).glyph
end
local OPEN, CLOSED, FOLDER = g("chevron.open"), g("chevron.closed"), g("folder.open")
local PHP, PASS, FAIL, WAIT = g("file.php"), g("diagnostic.ok"), g("diagnostic.error"), g("mark.pending")

local tests = require("nimblevim.ui.tests")
check("the consumer returns the module", tests.consumer(client) == tests)
check(
  "it listens to neotest's events",
  client.listeners.run and client.listeners.results and client.listeners.discover_positions and client.listeners.started
)

-- Rows -----------------------------------------------------------------------------------------

local snap = { { adapter = "pest", tree = tree, results = results } }
local function texts(rows)
  return vim.tbl_map(function(r)
    return r.text
  end, rows)
end
local rows = tests.rows(snap, { open = {} })
check(
  "folders open, a file without results closed",
  vim.deep_equal(texts(rows), {
    OPEN .. " " .. FOLDER .. " tests",
    "  " .. OPEN .. " " .. FOLDER .. " Unit",
    "    " .. CLOSED .. " " .. PHP .. " CartServiceTest.php",
  }),
  vim.inspect(texts(rows))
)
check("no status before a run", rows[3].status == nil)
check(
  "icon colours: chevron muted, open folder bright, file by type",
  rows[1].icon.hl == "NimbleIconBright" and rows[3].icon.hl == "NimbleIconPurple" and rows[1].arrow == 0,
  vim.inspect(rows[1].icon)
)
rows = tests.rows(snap, { open = {}, focused = file })
check(
  "the file in the editor is open",
  #rows == 5 and rows[5].text == "        " .. WAIT .. " adds up the subtotal" and rows[5].icon.hl == "NimbleIconMuted",
  vim.inspect(texts(rows))
)
local function name_cell(r)
  return vim.fn.strdisplaywidth(r.text:sub(1, r.name_col))
end
check(
  "a test's icon lines up with its file's name",
  vim.fn.strdisplaywidth(rows[4].text:sub(1, rows[4].icon.col)) == name_cell(rows[3]) and name_cell(rows[3]) == 8
)
local c = tests.counts(snap)
check("counts before a run", c.tests == 2 and c.passed == 0 and c.failed == 0)
check("the title says how many tests", vim.deep_equal(tests.meta(c), { { "2 tests", "NimbleListMeta" } }))
check("the last run before one", tests.last_run(nil) == "not run yet")

results[counts_id] = { status = "passed" }
results[subtotal_id] = { status = "failed" }
rows = tests.rows(snap, { open = {} })
check("a file with results is open", #rows == 5)
check(
  "status words: none on folders, the file failed, each test",
  rows[1].status == nil
    and rows[2].status == nil
    and rows[3].status == "failed"
    and rows[4].status == "passed"
    and rows[5].status == "failed",
  vim.inspect(vim.tbl_map(function(r)
    return r.status or "-"
  end, rows))
)
check(
  "pass and fail icons in their colours",
  rows[4].text == "        " .. PASS .. " counts every item in the cart"
    and rows[4].icon.hl == "NimbleIconLeaf"
    and rows[5].text == "        " .. FAIL .. " adds up the subtotal"
    and rows[5].icon.hl == "NimbleIconRed",
  vim.inspect(texts(rows))
)
rows = tests.rows(snap, { open = { [file] = false } })
local busy = tests.rows({
  {
    adapter = "pest",
    tree = tree,
    results = results,
    running = function(id)
      return id == counts_id
    end,
  },
}, { open = {} })
check(
  "a running test's icon in blue",
  busy[4].status == "running"
    and busy[4].text == "        " .. g("mark.running") .. " counts every item in the cart"
    and busy[4].icon.hl == "NimbleIconBlue",
  vim.inspect(texts(busy))
)
results[subtotal_id] = { status = "skipped" }
check(
  "a skipped test's icon, the none mark muted",
  tests.rows(snap, { open = {} })[5].text == "        " .. g("mark.none") .. " adds up the subtotal"
    and tests.rows(snap, { open = {} })[5].icon.hl == "NimbleIconMuted",
  vim.inspect(texts(tests.rows(snap, { open = {} })))
)
results[subtotal_id] = { status = "failed" }
check("enter's choice wins", #rows == 3 and rows[3].text == "    " .. CLOSED .. " " .. PHP .. " CartServiceTest.php")
c = tests.counts(snap)
check(
  "the counts, coloured",
  vim.deep_equal(tests.meta(c), {
    { "1 passed", "NeotestPassed" },
    { "  " },
    { "1 failed", "NeotestFailed" },
  }),
  vim.inspect(tests.meta(c))
)
check("a run going", tests.last_run({ tests = 2 }) == "running 2 tests")
check("a run done", tests.last_run({ tests = 2, seconds = 0.08 }) == "2 tests in 0.08s")
check("one test", tests.last_run({ tests = 1, seconds = 1.5 }) == "1 test in 1.50s")

-- The window ----------------------------------------------------------------------------------

local function screen(row, from)
  vim.cmd.redraw()
  local out = {}
  for col = (from or 0) + 1, vim.o.columns do
    out[#out + 1] = vim.fn.screenstring(row + 1, col)
  end
  return table.concat(out)
end
-- Whether text starts at the 0-based screen cell.
local function at(row, text, col)
  local s = screen(row)
  local i = s:find(text, 1, true)
  return i ~= nil and vim.fn.strdisplaywidth(s:sub(1, i - 1)) == col, s
end
local left -- the sidebar's first cell
local function blank(row)
  return vim.trim(screen(row, left)) == "", screen(row, left)
end

vim.fn.writefile(vim.fn["repeat"]({ "" }, 20), file)
vim.cmd.edit(file)
vim.api.nvim_win_set_cursor(0, { 17, 0 })
local editor = vim.api.nvim_get_current_win()
-- A run of the file, as neotest reports it: the results hold the run's root.
results[file] = { status = "failed" }
client.listeners.run("pest", file)
client.listeners.results("pest", results, false)
tests.open()
local win = tests.win()
vim.wait(200, function()
  return vim.api.nvim_buf_line_count(vim.api.nvim_win_get_buf(win)) == 6
end)
check("the sidebar opens with focus", win and vim.api.nvim_get_current_win() == win)
left = vim.fn.win_screenpos(win)[2] - 1
check("55 wide at the right", vim.api.nvim_win_get_width(win) == 55 and left + 55 == vim.o.columns)
check("the file's window keeps its band", vim.wo[editor].cursorline)
check(
  "the selected row is the test under the cursor",
  vim.api.nvim_get_current_line() == "        " .. FAIL .. " adds up the subtotal",
  vim.api.nvim_get_current_line()
)
check("row 0 is the window bar, blank", blank(0))
check("the title and its icon on row 1, 3 cells in", at(1, g("ui.test") .. " Tests", left + 3))
check("the counts end 3 cells from the edge", at(1, "1 passed  1 failed   ", left + 34))
check("a blank row under it", blank(2))
check(
  "folders with their arrows and icons",
  at(3, OPEN .. " " .. FOLDER .. " tests", left + 3) and at(4, OPEN .. " " .. FOLDER .. " Unit", left + 5)
)
check(
  "the file, its icon and its status",
  at(5, OPEN .. " " .. PHP .. " CartServiceTest.php", left + 7) and at(5, "failed   ", left + 46)
)
check(
  "the tests and theirs",
  at(6, PASS .. " counts every item in the cart", left + 11) and at(6, "passed   ", left + 46)
)
check("the selected test's bar", at(7, "▎", left) and at(7, FAIL .. " adds up the subtotal", left + 11))
check("a blank row, then the last run", blank(8) and at(9, g("ui.recent") .. " Last run", left + 3))
check("its size and time, 3 cells from the edge", screen(9):match("2 tests in %d+%.%d%ds   $") ~= nil, screen(9))

local buf = vim.api.nvim_win_get_buf(win)
local function hl_at(lnum, col)
  for _, item in ipairs(vim.inspect_pos(buf, lnum, col).extmarks) do
    if item.opts.hl_group then
      return item.opts.hl_group
    end
  end
end
check(
  "folder names in their colour, arrows muted, open folders bright",
  hl_at(1, 8) == "NeotestDir" and hl_at(1, 0) == "NimbleIconMuted" and hl_at(1, 4) == "NimbleIconBright"
)
check("the file's icon by type, its name in text colour", hl_at(3, 8) == "NimbleIconPurple" and hl_at(3, 12) == nil)
check("the selected test bright, its icon red", hl_at(5, 12) == "NimbleSelect" and hl_at(5, 8) == "NimbleIconRed")
check("the title's icon muted", hl_at(0, 0) == "NimbleIconMuted" and hl_at(0, 4) == "NimbleListTitle")
local function last_run()
  for _, m in ipairs(vim.api.nvim_buf_get_extmarks(buf, -1, 0, -1, { details = true })) do
    local lines = m[4].virt_lines
    if lines and lines[2] then
      return lines[2]
    end
  end
end
check(
  "the last run heading: muted icon, bright title",
  vim.deep_equal(last_run()[1], { g("ui.recent") .. " ", "NimbleIconMuted" })
    and vim.deep_equal(last_run()[2], { "Last run", "NimbleListTitle" }),
  vim.inspect(last_run())
)

-- The gutter of the test file: pass and fail on each test's first line.
local file_buf = vim.api.nvim_win_get_buf(editor)
local signs = vim.api.nvim_buf_get_extmarks(file_buf, tests.sign_ns, 0, -1, { details = true })
check(
  "a sign on each test's first line",
  #signs == 2
    and signs[1][2] == 5
    and vim.trim(signs[1][4].sign_text) == PASS
    and signs[1][4].sign_hl_group == "NimbleIconLeaf"
    and signs[2][2] == 13
    and vim.trim(signs[2][4].sign_text) == FAIL
    and signs[2][4].sign_hl_group == "NimbleIconRed",
  vim.inspect(signs)
)
vim.wo[editor].number = true
vim.wo[editor].statuscolumn = "%!v:lua.require'nimblevim.config.options'.statuscolumn()"
vim.api.nvim_win_call(editor, function()
  vim.cmd("normal! gg")
end)
local function gutter(row)
  vim.cmd.redraw()
  local out = {}
  for col = 1, 10 do
    out[#out + 1] = vim.fn.screenstring(row + 1, col)
  end
  return table.concat(out)
end
check("the gutter's first cell shows pass", gutter(5) == PASS .. "    6    ", gutter(5))
check("and fail, the number after it", gutter(13) == FAIL .. "   14    ", gutter(13))
check("a line without a test keeps the plain number", gutter(4) == "     5    ", gutter(4))
local problems = vim.api.nvim_create_namespace("nimblevim.tests.problems")
local editor_buf = vim.api.nvim_win_get_buf(editor)
local severity = vim.diagnostic.severity.ERROR
vim.diagnostic.set(problems, editor_buf, { { lnum = 13, col = 0, message = "e", severity = severity } })
local error_glyph = require("nimblevim.ui.icons").diagnostic(severity).glyph
check("a problem on the line shows before the test's mark", gutter(13) == error_glyph .. "   14    ", gutter(13))
vim.diagnostic.reset(problems, editor_buf)

local sidebar = require("nimblevim.ui.sidebar")
vim.wait(100, function()
  return sidebar.current() == "tests"
end)
check(
  "the key row while it has focus, the last keys dropped on an 80-cell screen",
  (sidebar.text() or ""):find("   Tests    r run    o output    i go to test", 1, true) == 1
    and (sidebar.text() or ""):find("? all keys   $") ~= nil,
  sidebar.text()
)

vim.api.nvim_win_set_cursor(win, { 1, 0 })
vim.api.nvim_feedkeys("J", "x", false)
check("J goes to the next failed row", vim.api.nvim_win_get_cursor(win)[1] == 4)
vim.api.nvim_feedkeys("J", "x", false)
check("and on", vim.api.nvim_win_get_cursor(win)[1] == 6)
vim.api.nvim_feedkeys("K", "x", false)
check("K goes back", vim.api.nvim_win_get_cursor(win)[1] == 4)
vim.api.nvim_feedkeys(vim.keycode("<CR>"), "x", false)
check("enter closes the file", vim.api.nvim_buf_line_count(buf) == 4)
check(
  "its arrow turns",
  vim.api.nvim_buf_get_lines(buf, 3, 4, false)[1] == "    " .. CLOSED .. " " .. PHP .. " CartServiceTest.php"
)
vim.api.nvim_feedkeys(vim.keycode("<CR>"), "x", false)
check("and opens it", vim.api.nvim_buf_line_count(buf) == 6)
vim.api.nvim_win_set_cursor(win, { 6, 0 })
vim.api.nvim_feedkeys("i", "x", false)
check(
  "i goes to the test in its file",
  vim.api.nvim_get_current_win() == editor and vim.api.nvim_win_get_cursor(editor)[1] == 14,
  vim.inspect(vim.api.nvim_win_get_cursor(editor))
)
vim.api.nvim_set_current_win(win)
vim.api.nvim_feedkeys("q", "x", false)
check("q closes it", tests.win() == nil and vim.api.nvim_win_is_valid(editor))
tests.toggle()
check("toggle opens it", tests.win() ~= nil)
tests.toggle()
check("and closes it", tests.win() == nil)
vim.fn.delete(dir, "rf")
io.stdout:write("PASS test_runner\n")
