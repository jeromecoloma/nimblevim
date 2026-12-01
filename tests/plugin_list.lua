-- Run with: make test
-- The decorator for lists in plugin-owned buffers (lua/nimblevim/ui/plugin_list.lua), under
-- nvim --clean: the window look, right-aligned details, gaps, the title row, hidden text and
-- decorating again after the plugin rewrites its buffer.
local root = vim.fn.getcwd()
vim.opt.rtp:prepend(root)

local function check(name, ok, detail)
  if not ok then
    io.stderr:write("FAIL " .. name .. (detail and (": " .. tostring(detail)) or "") .. "\n")
    os.exit(1)
  end
  io.stdout:write("ok   " .. name .. "\n")
end

local list = require("nimblevim.ui.plugin_list")
local mark = require("nimblevim.ui.mark")
vim.cmd.colorscheme("nimble")

-- Screen row (1-based) as text, and the column (1-based) where a text starts on it.
local function screen_row(row)
  vim.cmd.redraw()
  local out = {}
  for col = 1, vim.o.columns do
    out[#out + 1] = vim.fn.screenstring(row, col)
  end
  return table.concat(out)
end
local function wait(fn)
  return vim.wait(1000, fn, 10)
end

-- A plugin's window, as trouble opens it: its own groups and options.
local buf = vim.api.nvim_create_buf(false, true)
vim.api.nvim_set_current_buf(buf)
local win = vim.api.nvim_get_current_win()
vim.wo[win].winhighlight = "Normal:TroubleNormal,Search:TroubleSearch"
vim.wo[win].fillchars = "eob:~,diff:x"
vim.wo[win].number = true
local undo = list.window(win)
undo()
check(
  "undo puts the plugin's options back",
  vim.wo[win].winhighlight == "Normal:TroubleNormal,Search:TroubleSearch" and vim.wo[win].number
    and vim.wo[win].statuscolumn == ""
)
list.window(win)
local wo = vim.wo[win]
local hl = wo.winhighlight
check("the deep background", hl:find("Normal:NimbleList", 1, true) and hl:find("EndOfBuffer:NimbleList", 1, true))
check("replaces the plugin's Normal", not hl:find("TroubleNormal", 1, true), hl)
check("keeps the plugin's other groups", hl:find("Search:TroubleSearch", 1, true), hl)
check("the cursor row has the selected-row colour", hl:find("CursorLine:NimbleSelectLine", 1, true) and wo.cursorline)
check("separators and the bar row are deep too", hl:find("WinSeparator:NimbleList", 1, true) and hl:find("WinBar:", 1, true))
check("blank end of buffer and separators", wo.fillchars == "diff:x,eob: ,vert: ,horiz: ", wo.fillchars)
check("no number column", not wo.number and wo.signcolumn == "no" and wo.foldcolumn == "0")
check("hidden text stays hidden on the cursor row", wo.conceallevel == 2 and wo.concealcursor == "nc")
check("NimbleList is fg on bg_deep", vim.api.nvim_get_hl(0, { name = "NimbleList" }).bg ~= nil)

-- The plugin renders: a blank first line, a group and its items.
local function render(lines)
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
end
render({ "", "CartController.php", "  error Undefined type", "  warning Missing type", "Money.php", "  warning Cast" })
vim.api.nvim_win_set_cursor(win, { 3, 0 })

local calls, seen = 0, nil
local stop = list.attach(buf, function(d)
  calls = calls + 1
  seen = d
  d:title(0, "Diagnostics", { { "1 error", "DiagnosticError" }, { "  " }, { "all files" } })
  local lines = vim.api.nvim_buf_get_lines(d.buf, 0, -1, false)
  for row, line in ipairs(lines) do
    if line:find("^  ") then
      d:right(row - 1, ("%d:1"):format(row))
      d:hide(row - 1, 0, 2)
    elseif line ~= "" and row > 1 and lines[row - 1]:find("^  ") then
      d:gap(row - 2)
    end
  end
end)
check("decorates at once", calls == 1)
check("d.win and d.width, the text width", seen.win == win and seen.width == vim.api.nvim_win_get_width(win) - list.pad, seen.width)

local rows = {}
for r = 1, 11 do
  rows[r] = screen_row(r)
end
check("line 1 stays blank", vim.trim(rows[1]) == "", rows[1])
check("the title after the left padding", rows[2]:sub(1, 14) == "   Diagnostics", rows[2])
check("its meta ends 3 cells from the right edge", rows[2]:find("1 error  all files   $"), rows[2])
check("a blank row under the title", vim.trim(rows[3]) == "", rows[3])
check("the group row", rows[4]:find("^   CartController.php"), rows[4])
check("the bar on the cursor row, text after the padding", vim.startswith(rows[5], mark.bar .. "  error"), rows[5])
check("hidden text does not show", not rows[5]:find("^" .. mark.bar .. "    "), rows[5])
check("details at the right, 3 cells from the edge", rows[5]:find("3:1   $"), rows[5])
check("on every item", rows[6]:find("^   warning") and rows[6]:find("4:1   $"), rows[6])
check("a blank row between groups", vim.trim(rows[7]) == "" and rows[8]:find("^   Money.php"), rows[7] .. "|" .. rows[8])
check("the last group", rows[9]:find("^   warning Cast") and rows[9]:find("6:1   $"), rows[9])

local column = vim.api.nvim_eval_statusline(wo.statuscolumn, { winid = win, use_statuscol_lnum = 3, highlights = true })
check("the bar is NimbleSelectBar", column.highlights[1].group == "NimbleSelectBar", vim.inspect(column))
check("then the selected-row colour", column.highlights[2].group == "NimbleSelectLine", vim.inspect(column))
column = vim.api.nvim_eval_statusline(wo.statuscolumn, { winid = win, use_statuscol_lnum = 4, highlights = true })
check("other rows: deep padding", column.str == "   " and column.highlights[1].group == "NimbleList", vim.inspect(column))

local details = vim.api.nvim_buf_get_extmarks(buf, list.ns, 0, -1, { details = true })
local right = vim.tbl_filter(function(m)
  return m[4].virt_text_pos == "right_align"
end, details)
check("right-aligned details keep the row's colour under them", right[1][4].hl_mode == "combine")
check("and end in the padding", right[1][4].virt_text[#right[1][4].virt_text][1] == "   ")

-- The plugin renders again: the old marks go, the new rows get theirs once.
render({ "", "Money.php", "  warning Cast" })
check("decorates again after the plugin's render", wait(function()
  return calls == 2
end), calls)
local count = #vim.api.nvim_buf_get_extmarks(buf, list.ns, 0, -1, {})
check("only the new marks", count == 3, count)
check("on the new rows", screen_row(5):find("  warning Cast.*3:1   $"), screen_row(5))

-- Several changes in one go decorate once.
vim.api.nvim_buf_set_lines(buf, 1, 2, false, { "Cart.php" })
vim.api.nvim_buf_set_lines(buf, 2, 3, false, { "  error Bad" })
wait(function()
  return calls > 2
end)
check("one decoration for one render", calls == 3, calls)

-- A narrower window: the title's meta moves with the right edge. WinResized does not fire under
-- -l, so redecorate() stands in for it here (checked on the real editor).
vim.cmd("vsplit")
vim.cmd("wincmd l")
list.redecorate(buf)
local width = vim.api.nvim_win_get_width(win)
local col = vim.api.nvim_win_get_position(win)[2]
local title = screen_row(2):sub(col + 1, col + width)
check("the meta ends at the new right edge", title:find("all files   $"), title)
vim.cmd("only")

-- The plugin closes and opens the buffer in a window again.
vim.cmd("enew")
local before = calls
vim.api.nvim_win_set_buf(win, buf)
check("decorates when a window shows it again", wait(function()
  return calls > before
end))

-- A failing decorator is reported once and leaves no marks.
local notes = {}
local notify = vim.notify
vim.notify = function(msg)
  notes[#notes + 1] = msg
end
list.attach(buf, function(d)
  d:right(1, "x")
  error("broken decorator")
end)
render({ "", "a" })
wait(function()
  return #notes > 0
end)
render({ "", "b" })
vim.wait(50)
vim.notify = notify
check("a failing decorator is reported once", #notes == 1 and notes[1]:find("broken decorator", 1, true), vim.inspect(notes))
check("and leaves no marks", #vim.api.nvim_buf_get_extmarks(buf, list.ns, 0, -1, {}) == 0)

-- Stopping clears the marks and decorates no more.
calls = 0
list.attach(buf, function(d)
  calls = calls + 1
  d:right(1, "x")
end)
stop() -- from the first attach: replaced already, so it does nothing
check("an old stop leaves the new decorator", vim.tbl_contains(list.buffers(), buf))
list.detach(buf)
check("detach clears the marks", #vim.api.nvim_buf_get_extmarks(buf, list.ns, 0, -1, {}) == 0)
render({ "", "c" })
vim.wait(50)
check("and decorates no more", calls == 1, calls)
vim.api.nvim_buf_delete(buf, { force = true })
check("a wiped buffer is forgotten", #list.buffers() == 0)

-- The window bar form of the title, for lists with no blank first line.
local bar = list.winbar("Git status", "shop")
check("a winbar title", bar == "%#NimbleList#   %#NimbleListTitle#Git status%#NimbleList#%=%#NimbleListMeta#shop%#NimbleList#   ", bar)
check("escapes %", list.winbar("100%"):find("100%%", 1, true))

io.stdout:write("PASS plugin_list\n")
