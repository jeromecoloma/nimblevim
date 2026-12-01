-- Run with: make test
-- The test runner's sidebar (lua/nimblevim/ui/tests.lua) under nvim --clean, with a client that
-- stands in for neotest's: the rows, status words and counts, the window as drawn (rows and
-- cells from its left edge: without a UI the screen stays 80 wide), the last run, and its keys.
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
  vim.deep_equal(texts(rows), { "▾ tests", "  ▾ Unit", "    ▸ CartServiceTest.php" }),
  vim.inspect(texts(rows))
)
check("no status before a run", rows[3].status == nil)
rows = tests.rows(snap, { open = {}, focused = file })
check(
  "the file in the editor is open",
  #rows == 5 and rows[5].text == "      adds up the subtotal",
  vim.inspect(texts(rows))
)
local function name_cell(r)
  return vim.fn.strdisplaywidth(r.text:sub(1, r.name_col))
end
check("tests line up with their file's name", name_cell(rows[4]) == name_cell(rows[3]) and name_cell(rows[4]) == 6)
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
rows = tests.rows(snap, { open = { [file] = false } })
check("enter's choice wins", #rows == 3 and rows[3].text == "    ▸ CartServiceTest.php")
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
check("54 wide at the right", vim.api.nvim_win_get_width(win) == 54 and left + 54 == vim.o.columns)
check("the file's window keeps its band", vim.wo[editor].cursorline)
check(
  "the selected row is the test under the cursor",
  vim.api.nvim_get_current_line() == "      adds up the subtotal",
  vim.api.nvim_get_current_line()
)
check("row 0 is the window bar, blank", blank(0))
check("the title on row 1, 3 cells in", at(1, "Tests", left + 3))
check("the counts end 3 cells from the edge", at(1, "1 passed  1 failed   ", left + 33))
check("a blank row under it", blank(2))
check("folders, arrows muted", at(3, "▾ tests", left + 3) and at(4, "▾ Unit", left + 5))
check("the file and its status", at(5, "▾ CartServiceTest.php", left + 7) and at(5, "failed   ", left + 45))
check("the tests and theirs", at(6, "counts every item in the cart", left + 9) and at(6, "passed   ", left + 45))
check("the selected test's bar", at(7, "▎", left) and at(7, "adds up the subtotal", left + 9))
check("a blank row, then the last run", blank(8) and at(9, "Last run", left + 3))
check("its size and time, 3 cells from the edge", screen(9):match("2 tests in %d+%.%d%ds   $") ~= nil, screen(9))

local buf = vim.api.nvim_win_get_buf(win)
local function hl_at(lnum, col)
  for _, item in ipairs(vim.inspect_pos(buf, lnum, col).extmarks) do
    if item.opts.hl_group then
      return item.opts.hl_group
    end
  end
end
check("folder names in their colour", hl_at(1, 4) == "NeotestDir" and hl_at(1, 0) == "NimbleListMeta")
check("the file name in its colour", hl_at(3, 8) == "NeotestFile")
check("the selected test bright", hl_at(5, 8) == "NimbleSelect")
check("the title", hl_at(0, 0) == "NimbleListTitle")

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
check("its arrow turns", vim.api.nvim_buf_get_lines(buf, 3, 4, false)[1] == "    ▸ CartServiceTest.php")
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
