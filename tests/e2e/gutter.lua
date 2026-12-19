-- The gutter, the current line band, splits, Visual mode and search matches in a real Nimble Vim at
-- 150 x 42, as the Edit, Split, SelectVisual and Search drawings show them.
local t = require("e2e.helper")

local ok, pending = t.wait_lazy()
t.check("lazy.nvim has nothing left to install", ok, pending)

vim.o.columns, vim.o.lines = 150, 42
local p = require("nimblevim.theme.palette")
local dir = vim.fn.stdpath("cache") .. "/gutter"
vim.fn.delete(dir, "rf")
vim.fn.mkdir(dir, "p")
local lines = {}
for i = 1, 40 do
  lines[i] = i % 10 == 4 and ("    $this->lines[] = " .. i .. ";") or ("    line " .. i)
end
local file = dir .. "/sample.php"
vim.fn.writefile(lines, file)
local other = dir .. "/other.txt"
vim.fn.writefile({ "one", "two", "three", "four", "five" }, other)
local buf = t.edit(file)
vim.api.nvim_win_set_cursor(0, { 26, 4 })
vim.cmd.redraw()

-- A file with no problem or test mark: the gutter has no icon cells (the gutter_fit setting, on by
-- default), 8 cells: the number right-aligned in 4, a space, the change mark, a rule, a space. Off
-- the band it is on a shade of its own, the bar colour (ui/gutter.lua).
local gutter = require("nimblevim.ui.gutter")
local options = require("nimblevim.config.options")
local main = vim.api.nvim_get_current_win()
t.check("no sign column", vim.wo.signcolumn == "no", vim.wo.signcolumn)
local function textoff(win)
  vim.cmd.redraw()
  return vim.fn.getwininfo(win)[1].textoff
end
t.check("no problem: the code starts at cell 9", textoff(main) == 8, textoff(main))
local narrow = t.gutter(26)
t.check("the number in 4, the rule in the 7th cell", narrow.text == "  26  ▕ ", ("%q"):format(narrow.text))
do
  local i = vim.fn.getwininfo(main)[1]
  local r = i.winrow - 1 + i.winbar + vim.fn.winsaveview().topfill + 26 - i.topline
  for _, col in ipairs({ 0, 3, 6, 7, 8, 40 }) do
    local c = t.cell(r, col)
    t.check("the band over cell " .. (col + 1) .. " of the narrow gutter's cursor row", c.bg == p.band, vim.inspect(c))
  end
  local rule = t.cell(r + 1, 6)
  t.check("the rule off the band", rule.char == "▕" and rule.bg == p.gutter_bg, vim.inspect(rule))
  local gap = t.cell(r + 1, 7)
  t.check("the cell after it in the editor colour", gap.bg == p.bg, vim.inspect(gap))
  t.check("and the code after that", t.cell(r + 1, 8).bg == p.bg)
end
t.check("the path row lined up with the code", t.wait(2000, function()
  return t.winbar(main).text:match("^( *)") == (" "):rep(8)
end), t.winbar(main).text)

-- With the setting off, the gutter keeps its icon cells as before it: 10 cells, the number
-- right-aligned in 6.
options.settings.gutter_fit.apply(false)
t.check("gutter_fit off: 10 cells", t.wait(2000, function()
  return textoff(main) == 10
end), textoff(main))
t.check("the path row follows", t.wait(2000, function()
  return t.winbar(main).text:match("^( *)") == (" "):rep(10)
end), t.winbar(main).text)
t.check("the code starts at cell 11", vim.fn.getwininfo(main)[1].textoff == 10, vim.fn.getwininfo(main)[1].textoff)
local above, cur, below = t.gutter(1), t.gutter(26), t.gutter(27)
t.check("relative numbers above", above.text == "    25  ▕ ", ("%q"):format(above.text))
t.check("and below", below.text == "     1  ▕ ", ("%q"):format(below.text))
t.check("the cursor line shows its own number", cur.text == "    26  ▕ ", ("%q"):format(cur.text))
t.check("numbers in the gutter colour", t.hex(above.at(5)) == p.gutter, above.at(5))

vim.cmd.redraw()
local info = vim.fn.getwininfo(main)[1]
local row = info.winrow - 1 + info.winbar + vim.fn.winsaveview().topfill + 26 - info.topline
local leaf = t.cell(row, 5)
t.check("leaf number on the band", leaf.char == "6" and leaf.fg == p.leaf and leaf.bg == p.band and leaf.bold, vim.inspect(leaf))
for _, col in ipairs({ 0, 6, 7, 8, 9, 10, 40 }) do
  local c = t.cell(row, col)
  t.check("the band over cell " .. (col + 1) .. " of the cursor row", c.bg == p.band, vim.inspect(c))
end
local edge = t.cell(row, 8)
t.check("the rule on the band, faint", edge.char == "▕" and edge.fg == p.gutter_edge, vim.inspect(edge))
t.check("the shade is the bar colour", p.gutter_bg == p.bg_deep, p.gutter_bg)
t.check("the rule one shade over the editor colour", p.gutter_edge == "#1c2433", p.gutter_edge)
t.check(
  "no band on the next row: the gutter's shade",
  t.cell(row + 1, 0).bg == p.gutter_bg,
  vim.inspect(t.cell(row + 1, 0))
)
local next_edge = t.cell(row + 1, 8)
t.check(
  "the rule in its 9th cell, on the shade",
  next_edge.char == "▕" and next_edge.fg == p.gutter_edge and next_edge.bg == p.gutter_bg,
  vim.inspect(next_edge)
)
t.check("its last cell in the editor colour", t.cell(row + 1, 9).bg == p.bg, vim.inspect(t.cell(row + 1, 9)))
t.check("and the code after it", t.cell(row + 1, 10).bg == p.bg, vim.inspect(t.cell(row + 1, 10)))

-- Splits: a blank band of the bar colour, 74 + 1 + 75 cells; in the other window no band and a
-- plain number on its cursor line.
vim.cmd("vsplit " .. vim.fn.fnameescape(other))
local right = vim.api.nvim_get_current_win()
vim.api.nvim_win_set_cursor(right, { 3, 0 })
vim.cmd("wincmd h")
vim.cmd.redraw()
t.check("back in the first window", vim.api.nvim_get_current_win() == main)
t.check(
  "widths as drawn",
  vim.api.nvim_win_get_width(main) == 74 and vim.api.nvim_win_get_width(right) == 75,
  vim.api.nvim_win_get_width(main) .. " " .. vim.api.nvim_win_get_width(right)
)
t.check("a blank separator", vim.opt.fillchars:get().vert == " ")
t.check("in the bar colour", t.hex("WinSeparator", "bg") == p.bg_deep and t.hex("WinSeparator") == p.bg_deep)
t.check("band in the current window", vim.wo[main].cursorline)
t.check("none in the other", not vim.wo[right].cursorline)
local plain = t.gutter(3, right)
t.check(
  "its cursor line number is plain",
  plain.text == "     3  ▕ " and plain.at(5) == gutter.hl("LineNr"),
  plain.text .. " " .. tostring(plain.at(5))
)
local rinfo = vim.fn.getwininfo(right)[1]
local rcell = t.cell(rinfo.winrow - 1 + rinfo.winbar + 3 - rinfo.topline, rinfo.wincol - 1 + 5)
t.check(
  "on the gutter's shade",
  rcell.char == "3" and rcell.fg == p.gutter and rcell.bg == p.gutter_bg,
  vim.inspect(rcell)
)

-- Past the end of a file Neovim draws no gutter: a float of its width (the filler) runs the shade and
-- the rule down to the window's last row, under every other float and taking no focus.
gutter.without_ui = true
local function filler_ok(win)
  local f = t.wait(2000, function()
    return gutter.filler(win) ~= nil
  end) and gutter.filler(win)
  if not f then
    return false, "no filler"
  end
  -- A float's place on the screen is worked out when the screen is drawn.
  vim.cmd.redraw()
  local info = vim.fn.getwininfo(win)[1]
  local fpos = vim.api.nvim_win_get_position(f)
  local fill = vim.api.nvim_win_call(win, vim.fn.winsaveview).topfill
  local cfg = vim.api.nvim_win_get_config(f)
  local first = info.winrow - 1 + info.winbar + fill + vim.api.nvim_buf_line_count(vim.api.nvim_win_get_buf(win))
  local ok = fpos[1] == first
    and fpos[2] == info.wincol - 1
    and vim.api.nvim_win_get_width(f) == 10
    and fpos[1] + vim.api.nvim_win_get_height(f) == info.winrow - 1 + info.winbar + info.height
    and not cfg.focusable
    and cfg.zindex == 1
  return ok, vim.inspect({ pos = fpos, first = first, info = info, cfg = cfg })
end
t.check("a filler past the end of the file", filler_ok(right))
local last = vim.fn.getwininfo(right)[1]
local past = t.cell(last.winrow - 1 + last.winbar + last.height - 1, last.wincol - 1 + 3)
t.check("on the gutter's shade to the last row", past.bg == p.gutter_bg, vim.inspect(past))
local past_edge = t.cell(last.winrow - 1 + last.winbar + last.height - 1, last.wincol - 1 + 8)
t.check(
  "the rule too",
  past_edge.char == "▕" and past_edge.fg == p.gutter_edge and past_edge.bg == p.gutter_bg,
  vim.inspect(past_edge)
)
local past_gap = t.cell(last.winrow - 1 + last.winbar + last.height - 1, last.wincol - 1 + 9)
t.check("and the editor colour after it", past_gap.bg == p.bg, vim.inspect(past_gap))
t.check("none for the file that fills its window", gutter.filler(main) == nil)
t.check(
  "the rows with no number (the row under the path row) on the shade too",
  gutter.blank() == "%#" .. gutter.hl("LineNr") .. "#" .. (" "):rep(8) .. gutter.tail()
    and t.hex(gutter.hl("LineNr"), "bg") == p.gutter_bg,
  gutter.blank()
)
t.check(
  "off the band the cell after the rule in the editor colour",
  gutter.tail() == "%#" .. gutter.hl("NimbleGutterEdge") .. "#▕%#NimbleGutterGap# " and t.hex("NimbleGutterGap", "bg") == p.bg,
  gutter.tail()
)
t.check(
  "a wrapped row of the cursor line keeps the band, the rule on it",
  gutter.blank(true) == (" "):rep(8) .. "%#NimbleGutterEdge#▕ ",
  gutter.blank(true)
)
t.check("no trial command left", vim.fn.exists(":NimbleGutter") == 0)
-- The setting on again: the filler as narrow as the gutter, the rule in its 7th cell.
options.settings.gutter_fit.apply(true)
t.check("gutter_fit on: 8 cells again", t.wait(2000, function()
  return textoff(right) == 8 and textoff(main) == 8
end), textoff(right))
t.check("the filler follows", t.wait(2000, function()
  local f = gutter.filler(right)
  return f and vim.api.nvim_win_get_width(f) == 8
end))
vim.cmd.redraw()
last = vim.fn.getwininfo(right)[1]
local narrow_edge = t.cell(last.winrow - 1 + last.winbar + last.height - 1, last.wincol - 1 + 6)
t.check(
  "its rule in the 7th cell",
  narrow_edge.char == "▕" and narrow_edge.fg == p.gutter_edge and narrow_edge.bg == p.gutter_bg,
  vim.inspect(narrow_edge)
)
local narrow_gap = t.cell(last.winrow - 1 + last.winbar + last.height - 1, last.wincol - 1 + 7)
t.check("and the editor colour in its 8th", narrow_gap.bg == p.bg, vim.inspect(narrow_gap))
t.check(
  "and the rows with no number",
  gutter.blank(false, right) == "%#" .. gutter.hl("LineNr") .. "#" .. (" "):rep(6) .. gutter.tail(),
  gutter.blank(false, right)
)
vim.cmd("wincmd l")
t.check("the band follows the cursor", vim.wo[right].cursorline and not vim.wo[main].cursorline)
vim.cmd("wincmd h")
-- Not :only: a headless Neovim's stops at a scrollbar float when the one before it in the window
-- list closes with its window (E445).
vim.api.nvim_win_close(right, true)
t.check(
  "its filler goes with it",
  t.wait(2000, function()
    return gutter.filler(right) == nil
  end)
)

-- Visual: the selection colour, and the band on the rest of the cursor row.
local band = require("nimblevim.ui.band")
vim.api.nvim_win_set_cursor(main, { 12, 0 })
t.check("no band of its own outside Visual mode", band.visual_row(main) == nil)
t.keys("Vjjj")
t.check("Visual mode", vim.api.nvim_get_mode().mode == "V", vim.api.nvim_get_mode().mode)
t.check("the band stays on the cursor row", band.visual_row(main) == 14, band.visual_row(main))
t.check("the selection colour", t.hex("Visual", "bg") == p.selection)
t.keys("<Esc>")
t.check("gone after Visual mode", band.visual_row(main) == nil)

-- Search: matches in the number colour on the selection colour, the current one dark on the number
-- colour, the count at the end of the line while the cursor is on a match, gone with the highlight.
local count = require("nimblevim.ui.search_count")
vim.api.nvim_win_set_cursor(main, { 10, 0 })
t.keys("/lines<CR>")
t.check(
  "the count at the end of the line",
  t.wait(3000, function()
    return count.text() == "2 of 4"
  end),
  count.text()
)
t.check("on the match line", vim.api.nvim_win_get_cursor(0)[1] == 14)
t.check("in the muted colour", t.hex("NimbleSearchCount") == p.muted, t.hex("NimbleSearchCount"))
t.check("matches amber on the selection colour", t.hex("Search") == p.number and t.hex("Search", "bg") == p.selection)
t.check("the current match", t.hex("CurSearch", "bg") == p.number and t.hex("CurSearch") == p.bg_deep)
t.keys("n")
t.check("n counts on", t.wait(3000, function()
  return count.text() == "3 of 4"
end), count.text())
t.keys("j")
t.check("off a match no count", count.text() == nil, count.text())
t.keys("k")
t.check("back on it", count.text() == "3 of 4", count.text())
t.keys("H")
t.check("H takes it away with the highlight", count.text() == nil, count.text())
t.keys("H")
t.check("and brings it back", count.text() == "3 of 4", count.text())
t.keys("<Esc>")
t.check("Esc clears it", count.text() == nil, count.text())
t.check("Neovim's own count is off", vim.o.shortmess:find("S", 1, true) ~= nil)

-- A problem, as the Edit drawing shows it: the icon in the gutter's first cell in its status
-- colour, and on the cursor's line its text two cells after the code, the icon first.
local icons = require("nimblevim.ui.icons")
local warn = icons.diagnostic("warn")
vim.diagnostic.set(vim.api.nvim_create_namespace("gutter_test"), buf, {
  { lnum = 26, col = 4, message = "Undefined property", severity = vim.diagnostic.severity.WARN },
})
vim.api.nvim_win_set_cursor(main, { 26, 4 })
t.check("the problem gives the gutter its icon cells", t.wait(2000, function()
  return textoff(main) == 10
end), textoff(main))
local signed = t.gutter(27)
t.check("the warning's icon in the gutter", signed.text == warn.glyph .. "    1  ▕ ", ("%q"):format(signed.text))
info = vim.fn.getwininfo(main)[1]
row = info.winrow - 1 + info.winbar + vim.fn.winsaveview().topfill + 27 - info.topline
local sign = t.cell(row, 0)
t.check(
  "amber on the gutter's shade",
  sign.char == warn.glyph and sign.fg == p.number and sign.bg == p.gutter_bg,
  vim.inspect(sign)
)
local num = t.cell(row, 5)
t.check("the number in 4 cells after it", num.char == "1" and num.fg == p.gutter, vim.inspect(num))
local function line_text(lnum)
  for _, m in ipairs(vim.api.nvim_buf_get_extmarks(buf, -1, { lnum - 1, 0 }, { lnum - 1, -1 }, { details = true })) do
    if m[4].virt_text and m[4].virt_text_pos == "eol" then
      return m[4].virt_text
    end
  end
end
t.check("no text beside it while the cursor is elsewhere", line_text(27) == nil)
vim.api.nvim_win_set_cursor(main, { 27, 4 })
vim.api.nvim_exec_autocmds("CursorMoved", { buffer = buf })
local vt = line_text(27)
t.check(
  "on the cursor's line: a blank, the icon, the text",
  vt and vt[1][1] == " " and vt[2][1] == warn.glyph and vt[3][1] == " Undefined property",
  vim.inspect(vt)
)
t.check(
  "the icon amber, the text at 0.7",
  vt and t.hex(vt[2][2]) == p.number and t.hex(vt[3][2]) == p.mix(p.number, p.bg, 0.7),
  vim.inspect(vt)
)
vim.diagnostic.reset(vim.api.nvim_create_namespace("gutter_test"), buf)
t.check("gone with the problem", t.wait(2000, function()
  return textoff(main) == 8
end), textoff(main))
vim.api.nvim_buf_delete(buf, { force = true })
