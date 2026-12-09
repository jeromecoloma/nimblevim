local t = require("e2e.helper")

local ok, pending = t.wait_lazy()
t.check("lazy.nvim has nothing left to install", ok, pending)

local dir = vim.fn.stdpath("cache") .. "/buffers"
vim.fn.delete(dir, "rf")
vim.fn.mkdir(dir, "p")
local files = {}
for _, name in ipairs({ "one", "two", "three" }) do
  files[#files + 1] = dir .. "/" .. name .. ".txt"
  vim.fn.writefile({ name }, files[#files])
  t.edit(files[#files])
end
vim.cmd.redrawtabline()

local function current()
  return vim.fn.fnamemodify(vim.api.nvim_buf_get_name(0), ":t:r")
end
local function listed()
  return #vim.tbl_filter(function(b)
    return vim.bo[b].buflisted
  end, vim.api.nvim_list_bufs())
end

local function tabline()
  return t.bar().text
end
local icons = require("nimblevim.ui.icons")
local TXT = icons.file("a.txt").glyph .. " "
local DOT = icons.get("mark.modified").glyph
t.check("the top bar is always shown", vim.o.showtabline == 2, vim.o.showtabline)
local shown = tabline()
local a, b, c =
  shown:find("   1  " .. TXT .. "one.txt   ", 1, true),
  shown:find("   2  " .. TXT .. "two.txt   ", 1, true),
  shown:find("   3  " .. TXT .. "three.txt   ", 1, true)
t.check("the top bar numbers the buffers in order", a and b and c and a < b and b < c, shown)
local cc = vim.fn.strchars(shown:sub(1, c - 1))
t.check("the current one is drawn as current", t.bar().at(cc + 3) == "NimbleBarTabNumberCurrent", t.bar().at(cc + 3))
t.check("with its file's icon", t.bar().at(cc + 6) == "NimbleIconMutedOnNimbleBarTabCurrent", t.bar().at(cc + 6))
vim.api.nvim_buf_set_lines(0, 0, -1, false, { "changed" })
t.check("a changed buffer is marked", tabline():find("three.txt " .. DOT, 1, true) ~= nil, tabline())
vim.cmd("silent write")
t.check("and unmarked once written", tabline():find(DOT, 1, true) == nil, tabline())
t.check("three buffers are open", listed() == 3, listed())

t.keys("<leader>2")
t.check("<leader>2 shows the second buffer", current() == "two", current())
t.keys("<leader>1")
t.check("<leader>1 shows the first buffer", current() == "one", current())
t.keys("<leader>0")
t.check("<leader>0 shows the last buffer", current() == "three", current())
t.keys("<leader>9")
t.check("<leader>9 past the end shows the last buffer", current() == "three", current())

t.keys("<leader>1")
t.keys("]b")
t.check("]b shows the next buffer", current() == "two", current())
t.keys("[b")
t.check("[b shows the previous buffer", current() == "one", current())
t.keys("[b")
t.check("[b wraps to the last buffer", current() == "three", current())

-- The switcher: after ]b or [b a small window at the bottom right of the editor window names the
-- open files in the top bar's order, the current one selected: each file's type icon, its name in
-- text colour, its folder muted and lined up, and the dot of a file not saved. Its title and count are in the top edge.
local p = require("nimblevim.theme.palette")
local icons = require("nimblevim.ui.icons")
local switcher = require("nimblevim.util.buffers")
vim.cmd.cd(vim.fn.fnameescape(vim.fs.dirname(dir)))
t.keys("<leader>1")
local first_buf = vim.api.nvim_get_current_buf()
vim.bo[first_buf].modified = true
t.keys("]b")
local sw = switcher.switcher_frame()
t.check("]b shows the switcher", sw ~= nil)
local rows = vim.api.nvim_buf_get_lines(sw.buf, 0, -1, false)
local txt, dot = icons.file("one.txt").glyph, icons.get("mark.modified").glyph
t.check(
  "it names the files after their icon, the folders lined up after the names",
  vim.deep_equal(rows, {
    "  " .. txt .. " one.txt    buffers" .. (" "):rep(9) .. dot,
    "  " .. txt .. " two.txt    buffers",
    "  " .. txt .. " three.txt  buffers",
  }),
  vim.inspect(rows)
)
local title = vim.api.nvim_win_get_config(sw.win).title or {}
local edge = table.concat(vim.tbl_map(function(c)
  return c[1]
end, title))
t.check(
  "the title and the count in the top edge",
  edge == "─ " .. icons.get("ui.buffers").glyph .. " Buffers " .. ("─"):rep(13) .. " 2 of 3 ─"
    and vim.api.nvim_strwidth(edge) == vim.api.nvim_win_get_width(sw.win),
  vim.inspect(title)
)
t.check(
  "the title icon muted, the title bright, the count muted",
  title[2][2] == "NimbleIconMuted" and title[3][2] == "NimbleFrameTitle" and title[#title - 1][2] == "NimbleFrameCount",
  vim.inspect(title)
)
t.check(
  "not focusable, and the file keeps the cursor",
  not vim.api.nvim_win_get_config(sw.win).focusable and vim.api.nvim_get_current_win() ~= sw.win
)
local info = vim.fn.getwininfo(vim.api.nvim_get_current_win())[1]
local last = info.winrow - 1 + info.winbar + info.height - 1
-- The frame's outer top left, its border included.
local top, left = unpack(vim.api.nvim_win_get_position(sw.win))
local outer = vim.api.nvim_win_get_width(sw.win) + 2
t.check(
  "at the window's bottom right, 3 cells in, its last row free",
  left + outer + 3 == info.wincol - 1 + info.width and top + #rows + 1 == last - 1,
  vim.inspect({ top = top, left = left, last = last })
)
t.check("36 cells wide with its border", outer == 36, outer)
local corner = t.cell(top, left)
t.check("a square border on its fill", t.border(t.outer(sw.win), p.border, p.bg), vim.inspect(corner))
local bar = t.cell(top + 2, left + 1)
t.check(
  "the current file has the leaf bar",
  bar.char == "▎" and bar.fg == p.leaf and bar.bg == p.selection,
  vim.inspect(bar)
)
local icon_cur = t.cell(top + 2, left + 3)
t.check(
  "its type icon in the type colour",
  icon_cur.char == txt and icon_cur.fg == t.hex(icons.file("two.txt").hl) and icon_cur.bg == p.selection,
  vim.inspect(icon_cur)
)
local dir_cur, name_cur = t.cell(top + 2, left + 16), t.cell(top + 2, left + 5)
t.check(
  "its folder bright, not bold, on the selection",
  dir_cur.char == "b"
    and dir_cur.fg == p.fg_bright
    and dir_cur.bg == p.selection
    -- nocombine drops the row's bold (the helper does not model it)
    and dir_cur.groups[#dir_cur.groups] == "NimbleSwitcherDirCurrent"
    and vim.api.nvim_get_hl(0, { name = "NimbleSwitcherDirCurrent" }).nocombine
    and not vim.api.nvim_get_hl(0, { name = "NimbleSwitcherDirCurrent" }).bold,
  vim.inspect(dir_cur)
)
t.check(
  "its name bright and bold",
  name_cur.char == "t" and name_cur.fg == p.fg_bright and name_cur.bold,
  vim.inspect(name_cur)
)
local dir_other, name_other = t.cell(top + 1, left + 16), t.cell(top + 1, left + 5)
t.check("other folders muted", dir_other.fg == p.muted and dir_other.bg == p.bg, vim.inspect(dir_other))
t.check(
  "other names in text colour",
  name_other.char == "o" and name_other.fg == p.fg and not name_other.bold,
  vim.inspect(name_other)
)
local mark = t.cell(top + 1, left + 32)
t.check("a file not saved has the modified dot", mark.char == dot and mark.fg == p.number, vim.inspect(mark))
vim.bo[first_buf].modified = false
t.keys("]b")
t.check("]b again moves the selection", t.cell(top + 3, left + 1).char == "▎" and current() == "three", current())
local count = #vim.tbl_filter(function(w)
  return vim.bo[vim.api.nvim_win_get_buf(w)].filetype == "nimbleswitcher"
end, vim.api.nvim_tabpage_list_wins(0))
t.check("in the same one switcher", count == 1, count)
t.check(
  "it goes after a moment",
  t.wait(3000, function()
    return switcher.switcher_frame() == nil
  end)
)
t.keys("[b")
t.check(
  "[b shows it too",
  switcher.switcher_frame() ~= nil and t.cell(top + 2, left + 1).char == "▎" and current() == "two",
  current()
)
switcher.hide()

-- The file windows (floats such as the scrollbar come and go).
local function splits()
  return #vim.tbl_filter(function(w)
    return vim.api.nvim_win_get_config(w).relative == ""
  end, vim.api.nvim_tabpage_list_wins(0))
end
vim.cmd.vsplit()
local wins = splits()
t.keys("<leader>2")
local two = vim.api.nvim_get_current_buf()
t.keys("<leader>q")
t.check("<leader>q closes the buffer", not vim.api.nvim_buf_is_valid(two) or not vim.bo[two].buflisted)
t.check("<leader>q keeps the windows", splits() == wins, splits())
t.check("two buffers are left", listed() == 2, listed())
shown = tabline()
t.check("the top bar numbers them again", shown:find("   2  " .. TXT .. "three.txt   ", 1, true) ~= nil, shown)
t.keys("<leader>2")
t.check("<leader>2 follows the new numbers", current() == "three", current())

-- The quickfix and location lists (grr, Ctrl-q in the finder) are not files: not in the top bar.
local file_win = vim.api.nvim_get_current_win()
tabline() -- drawn with the file current, as a screen would before the lists open
vim.fn.setqflist({ { filename = files[1], lnum = 1, text = "one" } })
vim.cmd("copen")
vim.fn.setloclist(file_win, { { filename = files[3], lnum = 1, text = "three" } })
vim.api.nvim_set_current_win(file_win)
vim.cmd("lopen")
t.check("the lists are open", vim.bo.buftype == "quickfix" and #vim.fn.getwininfo() >= 3)
shown = tabline()
t.check("not in the top bar", not shown:find("No Name", 1, true) and not shown:find("   3  ", 1, true), shown)
t.check("still two buffers, for the numbers and space b", listed() == 2 and #require("nimblevim.util.buffers").list() == 2, listed())
local res = vim.api.nvim_eval_statusline(vim.o.tabline, { use_tabline = true, highlights = true })
local cur = vim.iter(res.highlights):find(function(h)
  return h.group == "NimbleBarTabNumberCurrent"
end)
t.check("the file beside them stays the current tab", cur and res.str:sub(cur.start + 1, cur.start + 1) == "2", shown)
vim.cmd("lclose | cclose")
vim.api.nvim_set_current_win(file_win)

t.keys("<leader>Q")
t.check(
  "<leader>Q closes every file buffer",
  vim.iter(vim.api.nvim_list_bufs()):all(function(b)
    return not vim.bo[b].buflisted or vim.api.nvim_buf_get_name(b) == ""
  end)
)
t.check("<leader>Q keeps the windows", splits() == wins, splits())

local util = require("nimblevim.util.buffers")
for _, name in ipairs({ "go_to", "last", "prev", "next", "close", "close_all" }) do
  t.check("util.buffers." .. name .. " exists for the Option keys", type(util[name]) == "function")
end
