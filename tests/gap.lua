-- Run with: make test
-- The empty row under a window's path row (lua/nimblevim/ui/gap.lua) under nvim --clean: it stays
-- at the top of the text through every way of scrolling, the scroll keys move by their count, the
-- cursor is never held, and a split of the same file has its own row.
local root = vim.fn.getcwd()
vim.opt.rtp:prepend(root)

local function check(name, ok, detail)
  if not ok then
    io.stderr:write("FAIL " .. name .. (detail and (": " .. tostring(detail)) or "") .. "\n")
    os.exit(1)
  end
  io.stdout:write("ok   " .. name .. "\n")
end

local gap = require("nimblevim.ui.gap")

vim.o.lines, vim.o.columns = 42, 150
vim.o.scrolloff = 8
vim.o.number, vim.o.relativenumber = true, true
local lines = {}
for i = 1, 300 do
  lines[i] = ("line %d"):format(i)
end
vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
vim.bo.modified = false
vim.wo.winbar = "app › Services › CartService.php"
gap.setup()

-- Under nvim -l there is no WinScrolled: after a redraw, pass gap.scrolled() what changed since
-- the last time, as the event does (taken before its handlers run, so it comes again after them).
local seen = {}
local function scrolled(win)
  local v = vim.api.nvim_win_call(win, vim.fn.winsaveview)
  local now = { v.topline, v.topfill, vim.api.nvim_win_get_height(win), vim.api.nvim_win_get_width(win) }
  local was = seen[win]
  seen[win] = now
  if not was then
    gap.sync(win)
  elseif not vim.deep_equal(was, now) then
    gap.scrolled({
      [tostring(win)] = {
        topline = now[1] - was[1],
        topfill = now[2] - was[2],
        height = now[3] - was[3],
        width = now[4] - was[4],
      },
    })
  end
end
local function view(win)
  win = win or vim.api.nvim_get_current_win()
  for _ = 1, 3 do
    vim.cmd("redraw")
    scrolled(win)
  end
  vim.cmd("redraw")
  return vim.api.nvim_win_call(win, vim.fn.winsaveview)
end
-- CursorMoved neither: it comes before WinScrolled, when the cursor line changed.
local function press(keys)
  local line = vim.fn.line(".")
  vim.api.nvim_feedkeys(vim.keycode(keys), "xt", false)
  if vim.fn.line(".") ~= line then
    vim.api.nvim_exec_autocmds("CursorMoved", { modeline = false })
  end
  local after = view()
  vim.wait(0)
  return after
end
-- The screen row under the window bar is blank and the next one is the top line.
local function row_ok(v)
  v = v or view()
  local first = vim.fn.screenstring(2, 1) .. vim.fn.screenstring(2, 2)
  local text = vim.fn.getline(v.topline)
  local second = {}
  for col = 1, 150 do
    second[#second + 1] = vim.fn.screenstring(3, col)
  end
  second = table.concat(second)
  return v.topfill == 1 and vim.trim(first) == "" and second:find(text, 1, true) ~= nil, second
end

local v = view()
check("the row shows above line 1", v.topline == 1 and row_ok(v))

v = press("<C-e>")
check("Ctrl-e scrolls one line and keeps the row", v.topline == 2 and row_ok(v), v.topline)
v = press("<C-e>")
check("and again: the cursor is never held", v.topline == 3 and row_ok(v), v.topline)
v = press("3<C-e>")
check("3 Ctrl-e scrolls three lines", v.topline == 6 and row_ok(v), v.topline)
v = press("<C-y>")
check("Ctrl-y scrolls back one", v.topline == 5 and row_ok(v), v.topline)

local before = view().topline
v = press("<C-d>")
local down = v.topline - before
check("Ctrl-d scrolls down with the row", down > 1 and row_ok(v), down)
v = press("<C-u>")
check("Ctrl-u comes back as far", v.topline == before and row_ok(v), v.topline)

v = press("G")
check("G shows the last line with the row on top", v.lnum == 300 and vim.fn.line("w$") == 300 and row_ok(v))
v = press("gg")
check("gg shows line 1 under the row", v.topline == 1 and row_ok(v))
v = press("150Gzt")
check("zt keeps the row", row_ok(v) and v.lnum - v.topline <= 8, v.topline)
v = press("zb")
check("zb keeps the row", row_ok(v) and vim.fn.line("w$") - v.lnum <= 8)

-- k at the top margin scrolls one line a press, not two every other press.
press("100Gzz")
local tops = {}
for _ = 1, 30 do
  tops[#tops + 1] = press("k").topline
end
local steady = true
for i = 2, #tops do
  steady = steady and tops[i - 1] - tops[i] <= 1
end
check("k at the top scrolls a line at a time", steady and row_ok(), table.concat(tops, " "))
local jumps = {}
press("150Gzz")
for _ = 1, 30 do
  jumps[#jumps + 1] = press("j").topline
end
steady = true
for i = 2, #jumps do
  steady = steady and jumps[i] - jumps[i - 1] <= 1
end
check("j at the bottom scrolls a line at a time", steady and row_ok(), table.concat(jumps, " "))

-- Ctrl-e all the way: a line a press until the last line is 'scrolloff' lines under the row, and
-- there it stays (no going back and forth).
press("gg")
local stuck
for i = 1, 300 do
  v = press("<C-e>")
  if v.topline ~= math.min(i + 1, 293) or not row_ok(v) then
    stuck = ("press %d: top %d"):format(i, v.topline)
    break
  end
end
check("Ctrl-e never gets stuck", stuck == nil, stuck)
v = press("<C-y>")
check("and Ctrl-y comes back from the end", v.topline == 292 and row_ok(v), v.topline)

-- The mouse wheel scrolls three lines.
press("100Gzz")
before = view().topline
vim.o.mouse = "a"
v = press("<ScrollWheelDown>")
check("the wheel scrolls down with the row", v.topline == before + 3 and row_ok(v), v.topline - before)
v = press("<ScrollWheelUp>")
check("and up", v.topline == before and row_ok(v), v.topline - before)

-- Relative numbers count text lines only, and the row has none.
v = press("50Gzt")
local function gutter(row)
  local out = {}
  for col = 1, vim.fn.getwininfo(vim.api.nvim_get_current_win())[1].textoff do
    out[#out + 1] = vim.fn.screenstring(row, col)
  end
  return vim.trim(table.concat(out))
end
check(
  "relative numbers skip the row",
  gutter(2) == "" and gutter(3) == tostring(v.lnum - v.topline),
  gutter(2) .. "|" .. gutter(3)
)

-- A split of the same file: each window has its own row, and the other's never shows.
local left = vim.api.nvim_get_current_win()
vim.cmd("vsplit")
local right = vim.api.nvim_get_current_win()
vim.wo[right].winbar = vim.wo[left].winbar
vim.api.nvim_win_call(right, function()
  vim.cmd("normal! 60Gzt")
end)
local lv, rv = view(left), view(right)
check("both windows have the row", lv.topfill == 1 and rv.topfill == 1)
local blank = 0
for row = 3, vim.api.nvim_win_get_height(left) + 1 do
  if vim.trim(vim.fn.screenstring(row, 1) .. vim.fn.screenstring(row, 8) .. vim.fn.screenstring(row, 9)) == "" then
    blank = blank + 1
  end
end
check("the other window's row does not show in this one", blank == 0, blank)
vim.cmd("only")

-- A window with no bar has no row; once it has one, it gets the row.
vim.wo.winbar = ""
vim.wait(10)
v = view()
check("no window bar, no row", v.topfill == 0 and #gap.windows() == 0)
vim.wo.winbar = "path"
vim.wait(10)
v = view()
check("a window bar brings it back", v.topfill == 1)
