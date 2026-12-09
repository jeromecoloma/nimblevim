-- The path row, the empty row under it and the one indent guide, as the Edit, Split and
-- SelectVisual drawings show them. Default modules, nimble.json {}.
local t = require("e2e.helper")
local p = require("nimblevim.theme.palette")

local icons = require("nimblevim.ui.icons")
local function icon(role)
  return role.glyph .. " "
end
local FOLDER, LUA = icons.folder(), icons.file("cart.lua")

local ok, pending = t.wait_lazy(300000)
t.check("lazy.nvim has nothing left to install", ok, pending)
vim.o.swapfile = false
vim.o.columns, vim.o.lines = 150, 42

local dir = vim.fn.stdpath("cache") .. "/pathrow"
vim.fn.delete(dir, "rf")
vim.fn.mkdir(dir .. "/app/Services", "p")
vim.fn.mkdir(dir .. "/tests/Unit", "p")
vim.cmd.cd(dir)
local file = dir .. "/app/Services/cart.lua"
local lines = {
  "local M = {}",
  "",
  "function M.add(lines, product)",
  "  table.insert(lines, product)",
  "end",
  "",
  "function M.subtotal(lines)",
  "  local total = 0",
  "",
  "  for _, line in ipairs(lines) do",
  "    total = total + line.price",
  "  end",
  "",
  "  return total",
  "end",
  "",
  "return M",
}
for i = 1, 80 do
  lines[#lines + 1] = ("-- filler %d"):format(i)
end
vim.fn.writefile(lines, file)
vim.fn.writefile({ "local cart = require('cart')", "", "return cart" }, dir .. "/tests/Unit/cart_spec.lua")

local win = vim.api.nvim_get_current_win()
t.edit(file)
vim.api.nvim_win_set_cursor(win, { 10, 2 })
-- Headless Neovim never fires WinScrolled: after a redraw, pass what changed since the last time
-- to the handler, as the event does (it comes again after its handlers changed the view).
local gap = require("nimblevim.ui.gap")
local seen = {}
local function settle()
  vim.wait(100)
  for _ = 1, 3 do
    vim.cmd("redraw")
    local event = {}
    for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
      local v = vim.api.nvim_win_call(w, vim.fn.winsaveview)
      local info = vim.fn.getwininfo(w)[1]
      local now = { v.topline, v.topfill, info.height, info.width }
      local was = seen[w]
      if was and not vim.deep_equal(was, now) then
        event[tostring(w)] = {
          topline = now[1] - was[1],
          topfill = now[2] - was[2],
          height = now[3] - was[3],
          width = now[4] - was[4],
        }
      end
      seen[w] = now
    end
    if next(event) then
      gap.scrolled(event)
    end
  end
  vim.wait(200)
  vim.cmd("redraw")
end

-- The path row: lined up with the text after the gutter (10 cells, or 8 while the file has no
-- problem: ui/gutter.lua), crumbs with " › " between, 1 cell at the end.
local function lead(w)
  return require("nimblevim.ui.gutter").cells(w)
end
local bar
t.check(
  "the path row shows the file and the function",
  t.wait(5000, function()
    settle()
    bar = t.winbar(win)
    return bar.text:find("app › Services › " .. icon(LUA) .. "cart.lua › ", 1, true) ~= nil
  end),
  t.winbar(win).text
)
t.check(
  "it starts where the text does, with the folder icon",
  vim.startswith(bar.text, (" "):rep(lead(win)) .. icon(FOLDER) .. "app")
    and lead(win) == vim.fn.getwininfo(win)[1].textoff,
  bar.text
)
t.check("and ends 1 cell before the edge", bar.text:find("[^ ] $") ~= nil, bar.text)
t.check("the folder icon muted", bar.at(lead(win)) == FOLDER.hl and t.hex(FOLDER.hl) == p.muted, bar.at(lead(win)))
t.check("the other folders have none", bar.text:find(" › Services › ", 1, true) ~= nil, bar.text)
t.check("the file's icon in its type's colour", bar.at(lead(win) + 19) == LUA.hl and t.hex(LUA.hl) == p.func, bar.at(lead(win) + 19))
local fn = icons.kind("Function")
local fn_at = vim.fn.strchars(bar.text:sub(1, (bar.text:find(icon(fn), 1, true) or 0) - 1))
t.check(
  "the function's kind icon before its name",
  bar.text:find(" › " .. icon(fn) .. "[%w. ]*subtotal") ~= nil,
  bar.text
)
t.check("in the kind's colour, and a crumb with no kit icon gets none", bar.text:find(" › for", 1, true) and bar.at(fn_at) == fn.hl and t.hex(fn.hl) == p.func, bar.at(fn_at))
t.check("crumbs are muted", bar.at(lead(win) + 2) == "NimbleCrumb" and t.hex("NimbleCrumb") == p.muted, bar.at(lead(win) + 2))
t.check("so are the separators", t.hex(bar.at(lead(win) + 6)) == p.muted, bar.at(lead(win) + 6))
local width = vim.api.nvim_strwidth(vim.trim(bar.text))
local last = bar.at(lead(win) + width - 1)
t.check("the last crumb is in the text colour", last == "NimbleCrumbLast" and t.hex(last) == p.fg, last)
t.check("on the editor background", t.hex("NimbleCrumbLast", "bg") == p.bg and t.hex("WinBar", "bg") == p.bg)

-- A sidebar or a list has focus (Trouble, Tests, GitStatus): the file beside it keeps its whole
-- path row, as drawn.
local side = vim.api.nvim_open_win(vim.api.nvim_create_buf(false, true), true, { split = "right", width = 40 })
t.check(
  "with a sidebar focused, the file keeps its symbols",
  t.wait(3000, function()
    settle()
    return t.winbar(win).text:find("cart.lua › ", 1, true) ~= nil
  end),
  t.winbar(win).text
)
local sbar = t.winbar(win)
t.check("and its last crumb in the text colour", sbar.at(lead(win) + vim.api.nvim_strwidth(vim.trim(sbar.text)) - 1) == "NimbleCrumbLast")
-- mini.indentscope's own guide, or the one modules/ui/indent.lua keeps for it in its own namespace.
local guide_ns = {
  vim.api.nvim_create_namespace("MiniIndentscope"),
  vim.api.nvim_create_namespace("nimblevim.indent.kept"),
}
vim.api.nvim_exec_autocmds("CursorMoved", {})
t.check(
  "and its indent guide",
  t.wait(3000, function()
    return vim.iter(guide_ns):any(function(ns)
      local wins = vim.api.nvim__ns_get(ns).wins or {}
      local marks = vim.api.nvim_buf_get_extmarks(vim.api.nvim_win_get_buf(win), ns, 0, -1, {})
      return vim.tbl_contains(wins, win) and #marks > 0
    end)
  end),
  vim.inspect(vim.tbl_map(vim.api.nvim__ns_get, guide_ns))
)
vim.api.nvim_win_close(side, true)
vim.api.nvim_set_current_win(win)

-- The empty row under it: the first line shows on the second row of the window.
local function topfill(w)
  return vim.api.nvim_win_call(w or win, vim.fn.winsaveview).topfill
end
vim.fn.winrestview({ topline = 1 })
settle()
t.check(
  "the empty row is there",
  t.wait(2000, function()
    return topfill() == 1
  end)
)
t.check("the screen row under the path row is blank", vim.trim(t.cell(2, 20).char) == "" and t.cell(2, 20).bg == p.bg)
local textoff = vim.fn.getwininfo(win)[1].textoff
t.check("line 1 comes after it", t.cell(3, textoff).char == "l", vim.inspect(vim.fn.winsaveview()))
for _, keys in ipairs({ "G", "gg", "<C-d>", "<C-u>", "40Gzt", "zb", "zz", "<ScrollWheelDown>", "<ScrollWheelUp>", "gg" }) do
  t.keys(keys)
  settle()
  t.check("the empty row stays after " .. keys, topfill() == 1, vim.inspect(vim.fn.winsaveview()))
end
local tops = {}
for _ = 1, 5 do
  vim.cmd.normal({ vim.keycode("<C-e>"), bang = true })
  settle()
  tops[#tops + 1] = vim.fn.winsaveview().topline
end
t.check("Ctrl-e scrolls a line at a time with the row", table.concat(tops, " ") == "2 3 4 5 6" and topfill() == 1, table.concat(tops, " "))
vim.cmd.normal({ vim.keycode("<C-y>"), bang = true })
settle()
t.check("Ctrl-y scrolls back", vim.fn.winsaveview().topline == 5 and topfill() == 1)
t.keys("gg")
settle()

-- One guide: on the block the cursor is in, at the indent of its closing line, nothing else.
local ns = vim.api.nvim_create_namespace("MiniIndentscope")
local function guide()
  local rows = {}
  for _, m in ipairs(vim.api.nvim_buf_get_extmarks(0, -1, 0, -1, { details = true })) do
    local d = m[4]
    if d.virt_text and d.virt_text[1] and d.virt_text[1][1] == "│" then
      rows[#rows + 1] = ("%d:%d:%s"):format(m[2] + 1, d.virt_text_win_col or -1, d.ns_id == ns and "scope" or d.ns_id)
    end
  end
  table.sort(rows, function(a, b)
    return tonumber(a:match("^%d+")) < tonumber(b:match("^%d+"))
  end)
  return table.concat(rows, " ")
end
local want = "8:0:scope 9:0:scope 10:0:scope 11:0:scope 12:0:scope 13:0:scope 14:0:scope"
vim.api.nvim_win_set_cursor(win, { 10, 2 })
vim.api.nvim_exec_autocmds("CursorMoved", {})
t.check(
  "on the for line the guide runs down the function body",
  t.wait(2000, function()
    return guide() == want
  end),
  guide()
)
t.check("indent-blankline is gone", package.loaded["ibl"] == nil and require("lazy.core.config").plugins["indent-blankline.nvim"] == nil)
t.check("the guide colour", t.hex("MiniIndentscopeSymbol") == p.guide)
vim.api.nvim_win_set_cursor(win, { 5, 0 })
vim.api.nvim_exec_autocmds("CursorMoved", {})
t.check(
  "on a closing line it marks the block above",
  t.wait(2000, function()
    return guide() == "4:0:scope"
  end),
  guide()
)
vim.api.nvim_win_set_cursor(win, { 3, 0 })
t.keys("Vjj")
vim.api.nvim_exec_autocmds("CursorMoved", {})
t.check(
  "in a selection too",
  t.wait(2000, function()
    return guide() == "4:0:scope"
  end),
  guide()
)
t.keys("<Esc>")

-- ii and ai: as before, the level under the cursor and the lines around it.
vim.api.nvim_win_set_cursor(win, { 11, 4 })
t.keys("yii")
t.check("ii takes the level under the cursor", vim.fn.getreg('"') == "    total = total + line.price\n", vim.fn.getreg('"'))
vim.api.nvim_win_set_cursor(win, { 11, 4 })
t.keys("yai")
t.check(
  "ai adds the lines around it",
  vim.fn.getreg('"') == "  for _, line in ipairs(lines) do\n    total = total + line.price\n  end\n",
  vim.fn.getreg('"')
)

-- A language server's variables get no crumb, as drawn: the crumbs end at the function.
local symbols = require("dropbar.configs").opts.sources.lsp.valid_symbols
t.check(
  "no crumb for a variable from the language server",
  not vim.list_contains(symbols, "Variable") and vim.list_contains(symbols, "Method"),
  vim.inspect(symbols)
)

-- Split: the last crumb in the text colour in both windows, nothing bold; the other window the
-- path only, with its own empty row and no guide.
vim.api.nvim_win_set_cursor(win, { 8, 2 })
vim.cmd("vsplit tests/Unit/cart_spec.lua")
local other = vim.api.nvim_get_current_win()
vim.cmd.wincmd("p")
settle()
t.check(
  "the current window of a split has its last crumb in the text colour",
  t.wait(3000, function()
    settle()
    local b = t.winbar(win)
    local w = vim.api.nvim_strwidth(vim.trim(b.text))
    return b.at(lead(win) + w - 1) == "NimbleCrumbLast"
  end),
  t.winbar(win).text
)
t.check("not bold", not vim.api.nvim_get_hl(0, { name = "NimbleCrumbLast" }).bold)
local ob = t.winbar(other)
t.check(
  "the other window shows the path only, with its icons",
  vim.trim(ob.text) == icon(FOLDER) .. "tests › Unit › " .. icon(LUA) .. "cart_spec.lua",
  ob.text
)
t.check(
  "its file name in the text colour too",
  ob.at(lead(other) + vim.api.nvim_strwidth(vim.trim(ob.text)) - 1) == "NimbleCrumbLast",
  ob.text
)
t.check("the other window has its own empty row", topfill(other) == 1)
-- Too long for its window, as in Split: the first folder gives way to "…" with its icon, and the
-- folders after it keep their names. One blank cell at the end.
do
  local full = vim.api.nvim_strwidth(vim.trim(t.winbar(win).text))
  local wide = vim.api.nvim_win_get_width(win)
  local function narrowed(width)
    vim.api.nvim_win_set_width(win, width)
    local b
    t.wait(3000, function()
      require("dropbar.utils").bar.exec("update")
      settle()
      b = t.winbar(win)
      return vim.api.nvim_strwidth(b.text) <= width
    end)
    return b.text
  end
  local text = narrowed(lead(win) + 1 + full)
  t.check("a row that just fits ends one cell before the edge", text:find("[^ ] $") ~= nil, text)
  t.check("with every folder", text:find(icon(FOLDER) .. "app › Services › ", 1, true) ~= nil, text)
  text = narrowed(lead(win) + full)
  t.check(
    "one cell short, the first folder becomes … and the next keeps its name",
    vim.startswith(text, (" "):rep(lead(win)) .. icon(FOLDER) .. "… › Services › " .. icon(LUA) .. "cart.lua › "),
    text
  )
  vim.api.nvim_win_set_width(win, wide)
end
local scoped = vim.api.nvim__ns_get(ns).wins or {}
t.check("the guide shows in the current window only", #scoped == 1 and scoped[1] == win, vim.inspect(scoped))

-- The same file in both windows: each has its own row, and neither shows the other's.
vim.api.nvim_win_close(other, true)
vim.cmd("vsplit")
local twin = vim.api.nvim_get_current_win()
vim.cmd("normal! 30Gzt")
settle()
vim.cmd.wincmd("p")
settle()
t.check("both windows of one file have the row", topfill(win) == 1 and topfill(twin) == 1)
local rows = vim.fn.getwininfo(win)[1].height
local view = vim.api.nvim_win_call(win, vim.fn.winsaveview)
local ws = vim.api.nvim_win_call(win, function()
  return vim.fn.line("w$")
end)
t.check(
  "the other window's row takes no room here",
  ws - view.topline + 1 == rows - 1,
  ("top %d, last %d, height %d"):format(view.topline, ws, rows)
)
