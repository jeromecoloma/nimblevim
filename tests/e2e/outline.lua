-- The outline sidebar (editor.outline) with the default modules: Markdown headings from the file,
-- Lua symbols from lua_ls. The drawn look: 40 columns on the right, a header with the file name,
-- an icon for each symbol's kind and its kind as a word on the right, the leaf bar on the symbol
-- under the cursor.
local t = require("e2e.helper")
local p = require("nimblevim.theme.palette")
local icons = require("nimblevim.ui.icons")
local function glyph(name)
  return icons.get(name).glyph
end

t.check("lazy.nvim installed everything", t.wait_lazy(300000))
vim.o.swapfile = false

local dir = vim.fn.stdpath("cache") .. "/outline-test"
vim.fn.delete(dir, "rf")
vim.fn.mkdir(dir, "p")
vim.cmd.cd(dir)

local function outline_win()
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if vim.bo[vim.api.nvim_win_get_buf(win)].filetype == "Outline" then
      return win
    end
  end
end
local function outline_lines()
  local win = outline_win()
  return win and vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(win), 0, -1, false) or {}
end
local function row_of(name)
  for i, line in ipairs(outline_lines()) do
    if vim.endswith(line, " " .. name) then
      return i
    end
  end
end
-- The kind word drawn at the right end of line lnum.
local function kind_at(lnum)
  local buf = vim.api.nvim_win_get_buf(outline_win())
  for _, m in ipairs(vim.api.nvim_buf_get_extmarks(buf, -1, { lnum - 1, 0 }, { lnum - 1, -1 }, { details = true })) do
    local d = m[4]
    if d.virt_text_pos == "right_align" then
      return d.virt_text[1][1]
    end
  end
end

vim.fn.writefile({
  "# Guide",
  "",
  "## Install",
  "",
  "```sh",
  "# not a heading",
  "```",
  "",
  "### From source",
  "",
  "## Use",
  "",
  "Text.",
}, dir .. "/guide.md")
local md = t.edit(dir .. "/guide.md")
local source = vim.api.nvim_get_current_win()
vim.api.nvim_win_set_cursor(source, { 10, 0 })

t.keys("<leader>o")
t.check(
  "<leader>o opens the outline",
  t.wait(5000, function()
    return outline_win() ~= nil and row_of("From source") ~= nil
  end),
  vim.inspect(outline_lines())
)
local win = outline_win()
local buf = vim.api.nvim_win_get_buf(win)
t.check("focus moves into it", vim.api.nvim_get_current_win() == win)
t.check(
  "its cursor starts on the symbol under the editor's cursor, not on the title",
  vim.api.nvim_win_get_cursor(win)[1] == row_of("From source"),
  vim.inspect(vim.api.nvim_win_get_cursor(win))
)
local focused_bar = t.text_cell(win, row_of("From source"), 0)
t.check(
  "with the leaf bar on the selection",
  focused_bar.char == "▎" and focused_bar.fg == p.leaf and focused_bar.bg == p.selection,
  vim.inspect(focused_bar)
)
t.check("it is 40 columns wide", vim.api.nvim_win_get_width(win) == 40, vim.api.nvim_win_get_width(win))
t.check(
  "on the right",
  vim.api.nvim_win_get_position(win)[2] + 40 == vim.o.columns,
  vim.inspect(vim.api.nvim_win_get_position(win))
)
t.check(
  "the column left of it is in the editor colour",
  t.wait(2000, function()
    return vim.wo[source].winhighlight:find("WinSeparator:NimbleOpenEdge", 1, true) ~= nil
  end) and t.hex("NimbleOpenEdge", "bg") == p.bg,
  vim.wo[source].winhighlight
)
t.check("a blank row above the header", vim.wo[win].winbar == " ")
t.check("no number, sign or status column", not vim.wo[win].number and vim.wo[win].statuscolumn == "")

local lines = outline_lines()
t.check(
  "the header names the outline, after its icon",
  lines[1] == "   " .. glyph("ui.outline") .. " Outline",
  lines[1]
)
local header = vim.api.nvim_buf_get_extmarks(buf, -1, 0, 0, { details = true })
local meta = vim.iter(header):find(function(m)
  return m[4].virt_text_pos == "right_align"
end)
t.check(
  "and the file on the right, 3 cells from the edge",
  meta and meta[4].virt_text[1][1] == "guide.md" and meta[4].virt_text[2][1] == "   ",
  vim.inspect(meta)
)
t.check("a blank row under the header", meta and meta[4].virt_lines and #meta[4].virt_lines == 1, vim.inspect(meta))
t.check(
  "headings nest by level, with chevrons on parents and an icon for each level",
  vim.deep_equal(lines, {
    "   " .. glyph("ui.outline") .. " Outline",
    "   " .. glyph("chevron.open") .. " " .. glyph("markdown.heading_1") .. " Guide",
    "     " .. glyph("chevron.open") .. " " .. glyph("markdown.heading_2") .. " Install",
    "         " .. glyph("markdown.heading_3") .. " From source",
    "       " .. glyph("markdown.heading_2") .. " Use",
  }),
  vim.inspect(lines)
)
t.check("a code block's # line is no heading", not table.concat(lines, "\n"):find("not a heading"))
t.check("the kind is a word on the right", kind_at(row_of("Install")) == "h2", kind_at(row_of("Install")))
local function icon_at(lnum, col, name, what)
  local c = t.text_cell(win, lnum, col)
  local role = icons.get(name)
  t.check(what, c.char == role.glyph and c.fg == t.hex(role.hl), vim.inspect(c))
end
icon_at(1, 3, "ui.outline", "the header icon is muted")
local title = t.text_cell(win, 1, 5)
t.check("the title bright and bold", title.char == "O" and title.fg == p.fg_bright and title.bold, vim.inspect(title))
icon_at(row_of("Guide"), 3, "chevron.open", "the chevron is muted")
icon_at(row_of("Guide"), 5, "markdown.heading_1", "a level 1 heading's icon in its colour")
icon_at(row_of("From source"), 9, "markdown.heading_3", "a level 3 heading's icon in its colour")

local sidebar = require("nimblevim.ui.sidebar")
t.check(
  "the key row shows while it has focus",
  t.wait(2000, function()
    return sidebar.current() == "outline"
  end),
  sidebar.current()
)
local keyrow = sidebar.text() or ""
t.check(
  "with its keys",
  keyrow:find("Outline", 1, true) and keyrow:find("enter go to", 1, true) and keyrow:find("? all keys", 1, true),
  keyrow
)
t.check(
  "the terminal cursor is hidden while it has focus",
  vim.o.guicursor:find("n-v:block-NimbleCursorHidden", 1, true) ~= nil,
  vim.o.guicursor
)
t.check(
  "the editor's separator beside it is on the editor's background, as drawn",
  t.wait(2000, function()
    return vim.wo[source].winhighlight:find("WinSeparator:NimbleOpenEdge", 1, true) ~= nil
  end) and t.hex("NimbleOpenEdge", "bg") == p.bg,
  vim.wo[source].winhighlight
)

-- The symbol under the editor's cursor: the leaf bar in the first cell, the row on the selection
-- and the name bright and bold.
vim.api.nvim_set_current_win(source)
t.check(
  "with the editor focused, the row keeps the outline's main keys, as drawn",
  t.wait(2000, function()
    return sidebar.current() == "outline-open"
  end),
  sidebar.current()
)
keyrow = sidebar.text() or ""
t.check(
  "Outline, enter jump, tab fold and all keys",
  keyrow:match("^   Outline    enter jump    tab fold +%? all keys   $") ~= nil,
  keyrow
)
local here = row_of("From source")
local bar = t.text_cell(win, here, 0)
t.check("the symbol under the cursor has the leaf bar", bar.char == "▎" and bar.fg == p.leaf, vim.inspect(bar))
t.check("on the selection", bar.bg == p.selection, vim.inspect(bar))
local name = t.text_cell(win, here, 11)
t.check("its name bright and bold", name.char == "F" and name.fg == p.fg_bright and name.bold, vim.inspect(name))
local other = t.text_cell(win, row_of("Install"), 9)
t.check("another row is plain", other.char == "I" and other.bg == p.bg_deep and not other.bold, vim.inspect(other))
t.check("the editor keeps the cursor", vim.api.nvim_get_current_win() == source)
t.check("the cursor shows again in the editor", vim.o.guicursor:find("NimbleCursorHidden", 1, true) == nil, vim.o.guicursor)

vim.api.nvim_win_set_cursor(source, { 12, 0 })
vim.api.nvim_exec_autocmds("CursorMoved", { buffer = md })
t.check("the bar follows the cursor", t.text_cell(win, row_of("Use"), 0).char == "▎")

-- Keys inside.
vim.api.nvim_set_current_win(win)
vim.api.nvim_win_set_cursor(win, { row_of("Install"), 0 })
t.keys("<Tab>")
t.check(
  "Tab folds a heading",
  row_of("From source") == nil and outline_lines()[row_of("Install")]:find(glyph("chevron.closed"), 1, true),
  vim.inspect(outline_lines())
)
t.keys("<Tab>")
t.check("and unfolds it", row_of("From source") ~= nil, vim.inspect(outline_lines()))
vim.api.nvim_win_set_cursor(win, { row_of("Install"), 0 })
t.keys("o")
t.check(
  "o shows the symbol in the editor and stays",
  vim.api.nvim_win_get_cursor(source)[1] == 3 and vim.api.nvim_get_current_win() == win,
  vim.inspect(vim.api.nvim_win_get_cursor(source))
)
vim.api.nvim_win_set_cursor(win, { row_of("Use"), 0 })
t.keys("<CR>")
t.check(
  "Enter goes to the symbol",
  vim.api.nvim_win_get_cursor(source)[1] == 11 and vim.api.nvim_get_current_win() == source,
  vim.inspect(vim.api.nvim_win_get_cursor(source))
)

t.keys("<leader>o")
t.check("<leader>o again closes it", outline_win() == nil)
vim.cmd("Outline")
t.check(":Outline opens it", outline_win() ~= nil)
t.keys("q")
t.check("q closes it", outline_win() == nil)
t.check(
  "and its key row goes",
  t.wait(2000, function()
    return sidebar.current() == nil
  end),
  sidebar.current()
)

-- Symbols from the language server: lua_ls. Local variables of functions are left out.
vim.fn.writefile({
  "local M = {}",
  "",
  "function M.add(a, b)",
  "  local sum = a + b",
  "  return sum",
  "end",
  "",
  "return M",
}, dir .. "/sample.lua")
local lua = t.edit(dir .. "/sample.lua")
t.check(
  "lua_ls attaches",
  t.wait(120000, function()
    local c = vim.lsp.get_clients({ bufnr = lua, name = "lua_ls" })[1]
    return c and c.initialized
  end)
)
local lua_win = vim.api.nvim_get_current_win()
vim.api.nvim_win_set_cursor(lua_win, { 8, 0 })
vim.cmd("Outline")
t.check(
  "the server's symbols are listed",
  t.wait(20000, function()
    return row_of("M.add") ~= nil or row_of("add") ~= nil
  end),
  vim.inspect(outline_lines())
)
t.check(
  "the cursor past every symbol: its cursor starts on the first symbol, not the title",
  vim.api.nvim_win_get_cursor(outline_win())[1] == 2,
  vim.inspect(vim.api.nvim_win_get_cursor(outline_win()))
)
vim.cmd("OutlineClose")
vim.api.nvim_set_current_win(lua_win)
vim.api.nvim_win_set_cursor(lua_win, { 2, 0 })
vim.cmd("Outline")
t.wait(20000, function()
  return row_of("M.add") ~= nil or row_of("add") ~= nil
end)
t.check(
  "the cursor between symbols: on the nearest one after it",
  vim.api.nvim_win_get_cursor(outline_win())[1] == (row_of("M.add") or row_of("add")),
  vim.inspect(vim.api.nvim_win_get_cursor(outline_win())) .. vim.inspect(outline_lines())
)
local add = row_of("M.add") or row_of("add")
t.check("a function is a function", kind_at(add) == "function", kind_at(add))
local width = vim.fn.strdisplaywidth(outline_lines()[add])
local last = t.text_cell(outline_win(), add, width - 1)
t.check("named in the text colour", last.fg == p.fg, vim.inspect(last))
local name_width = vim.fn.strdisplaywidth(row_of("M.add") and "M.add" or "add")
local icon = t.text_cell(outline_win(), add, width - name_width - 2)
t.check(
  "after the function icon in its colour",
  icon.char == glyph("kind.function") and icon.fg == t.hex(icons.get("kind.function").hl),
  vim.inspect(icon)
)
t.check("its local variables are left out", row_of("sum") == nil, vim.inspect(outline_lines()))
t.keys("<C-w>p")
vim.api.nvim_win_set_cursor(lua_win, { 5, 2 })
vim.api.nvim_exec_autocmds("CursorMoved", { buffer = lua })
t.check(
  "the function holding the cursor has the bar",
  t.wait(2000, function()
    return t.text_cell(outline_win(), add, 0).char == "▎"
  end),
  vim.inspect(outline_lines())
)
vim.cmd("OutlineClose")
t.check(":OutlineClose closes it", outline_win() == nil)
t.check(
  "and the editor's separator is back",
  t.wait(2000, function()
    return vim.wo[lua_win].winhighlight:find("NimbleOpenEdge", 1, true) == nil
  end),
  vim.wo[lua_win].winhighlight
)
