-- Run with: make test
-- The shared window helpers in lua/nimblevim/ui: frame layout sizes, key rows, the selected-row
-- mark and the bottom key row of sidebars, under nvim --clean.
local root = vim.fn.getcwd()
vim.opt.rtp:prepend(root)

local function check(name, ok, detail)
  if not ok then
    io.stderr:write("FAIL " .. name .. (detail and (": " .. tostring(detail)) or "") .. "\n")
    os.exit(1)
  end
  io.stdout:write("ok   " .. name .. "\n")
end

local frame = require("nimblevim.ui.frame")
local keyrow = require("nimblevim.ui.keyrow")
local mark = require("nimblevim.ui.mark")
local sidebar = require("nimblevim.ui.sidebar")
vim.cmd.colorscheme("nimble")

local screen = { columns = 150, lines = 42, cursor = { row = 20, col = 30 } }
local function same(a, b)
  return vim.deep_equal(a, b), vim.inspect(a)
end
local function rect(row, col, width, height)
  return { row = row, col = col, width = width, height = height }
end

-- FinderPadded: 122 x 32 centred, title on the row under the border, field, list, rule, keys.
local finder = frame.layout({
  width = 122,
  height = 32,
  title = "Find files",
  count = "5 of 20",
  field = true,
  keys = { { "<CR>", "open" }, { "esc", "close", right = true } },
}, screen)
check("a centred frame sits as drawn", same(finder.outer, rect(5, 14, 122, 32)))
check("its inner area is inside the border", same(finder.inner, rect(6, 15, 120, 30)))
check("the header is the first inner row", same(finder.header, rect(6, 15, 120, 1)))
check("the field is inset and follows a blank row", same(finder.field, rect(8, 17, 116, 1)))
check("the body takes the rest", same(finder.body, rect(10, 15, 120, 24)))
check("the rule and keys are the last two rows", finder.rule.row == 34 and finder.keys.row == 35)
check(
  "the config is ready for nvim_open_win",
  same(finder.config, { relative = "editor", row = 5, col = 14, width = 120, height = 30, border = frame.border })
)

-- A side area (Finder's preview) leaves the header, rule and keys to the left part.
local side = frame.layout({ width = 122, height = 32, title = "x", keys = {}, side = 67 }, screen)
check("the side area spans the inner height", same(side.side, rect(6, 68, 67, 30)))
check("the header narrows to the left part", side.header.width == 53 and side.keys.width == 53)
check("a fractional side is of the inner width", frame.layout({ width = 122, side = 0.5 }, screen).side.width == 60)

-- Dialogs: Rename is 46 wide; its height fits header, field, rule and keys.
local rename = frame.layout({ width = 46, title = "Rename", field = true, keys = { { "enter", "rename" } } }, screen)
check("a content-sized frame: border, header, blank, field, blank, rule, keys", rename.outer.height == 8)
check("with no body rows", rename.body.height == 0 and rename.rule.row == rename.field.row + 2)
local actions = frame.layout({ width = 52, title = "Code actions", count = "4 of 4", body_height = 5, keys = {} }, screen)
check("a list of four and a blank row is 11 rows", actions.outer.height == 11)
local panel = frame.layout({ title = "Multi-cursor", body_height = 22 }, screen)
check("no keys: no rule, the body reaches the border", panel.rule == nil and panel.outer.height == 26)
check("a fraction sizes by the screen", frame.layout({ width = 0.5, height = 0.5 }, screen).outer.width == 75)

-- Width from the content when width is left out.
local fit = frame.layout({ title = "Rename", count = "1 of 1", body_width = 30 }, screen)
check("width fits the body plus padding and border", fit.outer.width == 30 + 4 + 2)
local titled = frame.layout({ title = "Restart", count = "2 pending" }, screen)
local with_icon = frame.layout({ title = "Restart", icon = "ui.restart", count = "2 pending" }, screen)
check("a title icon widens the title by its cell and a space", with_icon.outer.width == titled.outer.width + 2)
local long = { title = "Test output", count = "adds up the subtotal" }
check(
  "a title's icon takes 2 cells more",
  frame.layout(vim.tbl_extend("force", long, { icon = "ui.test_output" }), screen).outer.width
    == frame.layout(long, screen).outer.width + 2
)
local keys_fit = frame.layout({ keys = { { "enter", "apply" }, { "esc", "cancel", right = true } } }, screen)
check("or the key row", keys_fit.outer.width == keyrow.width({ { "enter", "apply" }, { "esc", "cancel" } }) + 4 + 2)

-- Narrow screens clamp.
local small = frame.layout({ width = 122, height = 32 }, { columns = 80, lines = 24 })
check("a frame never passes the screen", small.outer.width == 78 and small.outer.height == 22, vim.inspect(small.outer))

-- Near the cursor: under its line, the text column lined up with it; above when it does not fit.
local under = frame.layout({ width = 30, body_height = 3, at = "cursor" }, screen)
check("under the cursor line", under.outer.row == 21)
check("text lined up with the cursor column", under.body.col + frame.pad == 30, vim.inspect(under.body))
local low = frame.layout({ width = 30, body_height = 6, at = { row = 39, col = 30 } }, screen)
check("above the line near the bottom", low.outer.row == 39 - 8)
local edge = frame.layout({ width = 30, body_height = 3, at = { row = 3, col = 140 } }, screen)
check("kept on screen at the right edge", edge.outer.col == 120)
local right = frame.layout({ width = 38, height = 26, at = { right = 4 } }, screen)
check("from the right edge, centred down", right.outer.col == 150 - 38 - 4 and right.outer.row == 8)
check("border sizes", same(frame.border_sizes("none"), { top = 0, right = 0, bottom = 0, left = 0 }))
check(
  "a border without a top",
  same(frame.border_sizes({ "", "", "", "│", "┘", "─", "└", "│" }), { top = 0, right = 1, bottom = 1, left = 1 })
)
check("the shared border: square", same(frame.border, { "┌", "─", "┐", "│", "┘", "─", "└", "│" }))
check(
  "without its top or bottom, for a frame of two windows",
  same(frame.border_without("top"), { "", "", "", "│", "┘", "─", "└", "│" })
    and same(frame.border_without("bottom"), { "┌", "─", "┐", "│", "", "", "", "│" })
    and same(frame.border_sizes(frame.border_without("bottom")), { top = 1, right = 1, bottom = 0, left = 1 })
)
local open_top = frame.layout({ width = 30, body_height = 2, border = { "", "", "", "│", "┘", "─", "└", "│" } }, screen)
check("the layout follows the border", open_top.outer.height == 3 and open_top.inner.row == open_top.outer.row)

-- Key rows.
local items = {
  { "<CR>", "open" },
  { "<C-v>", "split" },
  { "esc", "close", right = true },
}
check("natural width: keys, labels, gaps", keyrow.width(items) == #"enter open" + 4 + #"Ctrl-v split" + 4 + #"esc close")
local line, hls = keyrow.line(items, 60, { pad = 2 })
check("a line is exactly as wide as asked", vim.api.nvim_strwidth(line) == 60, ("%q"):format(line))
check("mappings are named as the panel names them", line:find("  enter open    Ctrl-v split", 1, true) == 1, line)
check("the right group ends at the padding", line:sub(-11) == "esc close  ", line)
check("keys in NimbleKey, labels in NimbleKeyLabel", hls[1][3] == "NimbleKey" and hls[2][3] == "NimbleKeyLabel")
check("highlights are byte ranges", line:sub(hls[1][1] + 1, hls[1][2]) == "enter")
local narrow = keyrow.line(items, 24)
check("what does not fit goes, the left group's end first", narrow == "enter open     esc close", ("%q"):format(narrow))
local titled = keyrow.line({ { text = "File tree", hl = "NimbleKeyTitle", keep = true }, { "a", "add" } }, 12)
check("a kept item stays longest", titled == "File tree   ", ("%q"):format(titled))
check("nothing fits: blank", keyrow.line(items, 3) == "   ")
local chunks = keyrow.chunks(items, 40, { fill = "NimbleKeyRow" })
check("chunks give spaces the fill group", chunks[2][2] == "NimbleKeyLabel" and chunks[3][2] == "NimbleKeyRow")
check("a narrower gap", keyrow.width(items, { gap = 2 }) == keyrow.width(items) - 4)
local icons = require("nimblevim.ui.icons")
local jump = icons.get("ui.jump")
local iconed = { { "Jump back", " in", icon = "ui.jump", key_hl = "NimbleKeyLabel" }, { "esc", "stay", right = true } }
check("an icon and its space count two cells", keyrow.width(iconed) == 2 + #"Jump back  in" + 4 + #"esc stay")
local iline, ihls = keyrow.line(iconed, 40, { pad = 2 })
check(
  "the icon comes first, after the padding",
  iline:find("  " .. jump.glyph .. " Jump back  in", 1, true) == 1,
  iline
)
check(
  "in its own colour",
  ihls[1][3] == jump.hl and iline:sub(ihls[1][1] + 1, ihls[1][2]) == jump.glyph .. " ",
  vim.inspect(ihls)
)
check("a text item takes one too", keyrow.line({ { text = "T", icon = jump } }) == jump.glyph .. " T")

-- A frame on screen.
vim.o.columns, vim.o.lines = 150, 42
local closed = 0
local f = frame.open({
  width = 122,
  height = 32,
  title = "Find files",
  count = "5 of 20",
  field = true,
  keys = items,
  body = { "cart.ts", { { "Cart", "NimbleMatch" }, { "Service.php" } } },
  on_close = function()
    closed = closed + 1
  end,
})
local lines = vim.api.nvim_buf_get_lines(f.buf, 0, -1, false)
check("the frame has the inner height", #lines == 30)
check("title after the padding", lines[1]:find("^  Find files") ~= nil, lines[1])
check("count right-aligned before the padding", lines[1]:sub(-7) == "5 of 20" and #lines[1] == 118, lines[1])
check("body lines are padded", lines[5] == "  cart.ts" and lines[6] == "  CartService.php")
check("the rule", lines[29] == string.rep("─", 120))
check("the key row", lines[30]:find("^  enter open") ~= nil and vim.api.nvim_strwidth(lines[30]) == 120)
local marks = vim.api.nvim_buf_get_extmarks(f.buf, -1, { 5, 0 }, { 5, -1 }, { details = true })
check("chunk highlights land on the text", #marks == 1 and marks[1][3] == 2 and marks[1][4].hl_group == "NimbleMatch")
check("a backdrop under it", f.backdrop and vim.api.nvim_win_get_config(f.backdrop).zindex == 49)
f.opts.icon = "git.diff"
f:render()
local diff = icons.get("git.diff")
local head = vim.api.nvim_buf_get_lines(f.buf, 0, 1, false)[1]
check("an icon before the title", vim.startswith(head, "  " .. diff.glyph .. " Find files"), head)
check("the count stays right-aligned", vim.api.nvim_strwidth(head) == 118 and head:sub(-7) == "5 of 20", head)
local imarks = vim.api.nvim_buf_get_extmarks(f.buf, -1, { 0, 2 }, { 0, 2 }, { details = true })
check("the icon in its colour", #imarks == 1 and imarks[1][4].hl_group == diff.hl, vim.inspect(imarks))
check(
  "a fitted frame makes room for it",
  frame.layout({ title = "Change 1 of 2", icon = "git.diff" }, screen).outer.width
    == frame.layout({ title = "Change 1 of 2" }, screen).outer.width + 2
)
f.opts.icon = nil
f:render()
check("the backdrop blends", vim.wo[f.backdrop].winblend == frame.blend)
vim.cmd.colorscheme("nimble")
local function bg(name)
  return ("#%06x"):format(vim.api.nvim_get_hl(0, { name = name, link = false }).bg or 0)
end
check(
  "the window, its border and the backdrop on the editor colour",
  bg("NimbleFrame") == bg("Normal") and bg("NimbleFrameBorder") == bg("Normal") and bg("NimbleBackdrop") == bg("Normal")
)
check("the border sits on the fill", vim.wo[f.win].winhighlight:find("FloatBorder:NimbleFrameBorder,", 1, true))
check("opened without focus, it takes none", vim.api.nvim_win_get_config(f.win).focusable == false)
f:set_count("2 of 20")
check("set_count redraws", vim.api.nvim_buf_get_lines(f.buf, 0, 1, false)[1]:sub(-7) == "2 of 20")

-- A title icon, as a heading has: the icon and its space before the title, in the icon's group.
local add = require("nimblevim.ui.icons").get("ui.new_file")
local titled_frame = frame.open({ width = 56, title = "Add file", icon = "ui.new_file", backdrop = false })
local head = vim.api.nvim_buf_get_lines(titled_frame.buf, 0, 1, false)[1]
check("the title icon before the title", head == "  " .. add.glyph .. " Add file" .. (" "):rep(40), ("%q"):format(head))
local icon_marks = vim.api.nvim_buf_get_extmarks(titled_frame.buf, -1, { 0, 2 }, { 0, 2 }, { details = true })
check("in the icon's group", #icon_marks == 1 and icon_marks[1][4].hl_group == add.hl, vim.inspect(icon_marks))
titled_frame:close()
local with_icon =
  frame.open({ width = 84, height = 16, title = "Test output", icon = "ui.test_output", count = "fails" })
local glyph = require("nimblevim.ui.icons").get("ui.test_output").glyph
local head = vim.api.nvim_buf_get_lines(with_icon.buf, 0, 1, false)[1]
check(
  "a title's icon after the padding, the title after it, the count still at the right",
  head:find("^  " .. vim.pesc(glyph) .. " Test output") ~= nil
    and head:sub(-5) == "fails"
    and vim.api.nvim_strwidth(head) == 80,
  head
)
local head_marks = vim.api.nvim_buf_get_extmarks(with_icon.buf, -1, { 0, 0 }, { 0, -1 }, { details = true })
check(
  "the icon muted, the title in its colour",
  head_marks[1][3] == 2
    and head_marks[1][4].hl_group == "NimbleIconMuted"
    and head_marks[2][3] == 3 + #glyph
    and head_marks[2][4].hl_group == "NimbleFrameTitle",
  vim.inspect(head_marks)
)
with_icon:close()
local function joins(fr)
  return vim.tbl_map(function(w)
    local c = vim.api.nvim_win_get_config(w)
    return { c.row, c.col, vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(w), 0, 1, false)[1] }
  end, fr.joins)
end
local o = f.layout.outer
local rule_row = f.layout.rule.row
check(
  "the rule joins the border on both sides",
  same(joins(f), { { rule_row, o.col, "├" }, { rule_row, o.col + o.width - 1, "┤" } })
)
check("over the border", vim.api.nvim_win_get_config(f.joins[1]).zindex == 51)
f:set_rules({ 12 })
local own = vim.api.nvim_buf_get_lines(f.buf, 0, -1, false)[12 - f.layout.inner.row + 1]
check("a rule of its own, joined", own == string.rep("─", 120) and #f.joins == 4)
f:set_rules({})
check("and gone again", #f.joins == 2)

vim.o.columns = 100
vim.api.nvim_exec_autocmds("VimResized", {})
local cfg = vim.api.nvim_win_get_config(f.win)
check("a new layout on VimResized", cfg.width == 96 and cfg.col == 1, vim.inspect({ cfg.width, cfg.col }))
check("the backdrop follows", vim.api.nvim_win_get_config(f.backdrop).width == 100)
check("the chrome is redrawn", #vim.api.nvim_buf_get_lines(f.buf, 29, 30, false)[1] == 96)

local extra = vim.api.nvim_open_win(vim.api.nvim_create_buf(false, true), false, {
  relative = "editor",
  row = 10,
  col = 10,
  width = 10,
  height = 1,
  zindex = 51,
})
f:attach(extra)
vim.api.nvim_win_close(extra, true)
vim.wait(100, function()
  return closed > 0
end)
check("closing one window closes them all", not vim.api.nvim_win_is_valid(f.win) and not vim.api.nvim_win_is_valid(f.backdrop))
check("on_close runs once", closed == 1)

-- A side area with a divider: the rule down the inner height, joined to both edges and the key rule.
local d = frame.open({
  width = 60,
  height = 12,
  side = 20,
  divider = true,
  title = "T",
  keys = items,
  at = { top = 2, left = 4 },
})
check("the divider before the side", d.layout.divider == 43 and d.layout.side.col == 44 and d.layout.side.width == 19)
local drawn = vim.api.nvim_buf_get_extmarks(d.buf, -1, 0, -1, { details = true })
local cells = {}
for _, m in ipairs(drawn) do
  if m[4].virt_text_win_col == 38 then
    cells[m[2] + 1] = m[4].virt_text[1][1]
  end
end
check(
  "down every inner row, ┤ at the key rule",
  #cells == 10 and cells[9] == "┤" and cells[1] == "│",
  vim.inspect(cells)
)
check(
  "┬ and ┴ on the edges, ├ at the key rule",
  same(joins(d), { { d.layout.rule.row, 4, "├" }, { 2, 43, "┬" }, { 13, 43, "┴" } })
)
d:close()
local left = vim.tbl_filter(function(w)
  return vim.api.nvim_win_get_config(w).relative ~= ""
end, vim.api.nvim_list_wins())
check("the joins close with the frame", #left == 0, vim.inspect(left))

local g = frame.open({ width = 40, title = "Pick", body_height = 2, enter = true, backdrop = false })
check("enter focuses the frame", vim.api.nvim_get_current_win() == g.win)
check("no backdrop when asked", g.backdrop == nil)
check("the border sits on the fill", vim.wo[g.win].winhighlight:find("FloatBorder:NimbleFrameBorder,", 1, true))
vim.cmd.wincmd("p")
vim.wait(100, function()
  return not g:valid()
end)
check("leaving a focused frame closes it", not g:valid())

-- The selected-row look.
local buf = vim.api.nvim_create_buf(false, true)
vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "  one", "  two", "  three" })
mark.set(buf, 1)
local sel = vim.api.nvim_buf_get_extmarks(buf, mark.ns, 0, -1, { details = true })
check("a mark: the row colour and the bar", #sel == 2 and sel[1][2] == 1, vim.inspect(sel))
check(
  "the bar is a leaf in the first cell",
  vim.iter(sel):any(function(m)
    return m[4].virt_text and m[4].virt_text[1][1] == "▎" and m[4].virt_text[1][2] == "NimbleSelectBar"
  end)
)
mark.set(buf, 2)
check("one mark per buffer", #vim.api.nvim_buf_get_extmarks(buf, mark.ns, 0, -1, {}) == 2)
mark.clear(buf)
check("clear", #vim.api.nvim_buf_get_extmarks(buf, mark.ns, 0, -1, {}) == 0)
local pw = vim.api.nvim_open_win(buf, false, { relative = "editor", row = 1, col = 1, width = 20, height = 3 })
vim.wo[pw].winhighlight = "Normal:Pmenu,CursorLine:Visual"
local undo = mark.window(pw)
check("a plugin window gets the cursor line", vim.wo[pw].cursorline)
check("shown as NimbleSelectLine", vim.wo[pw].winhighlight == "Normal:Pmenu,CursorLine:NimbleSelectLine")
check("and is followed", vim.tbl_contains(mark.windows(), pw))
undo()
check("until taken away", not vim.tbl_contains(mark.windows(), pw))

local shown = vim.o.guicursor
local HIDDEN = shown .. ",n-v:block-NimbleMarkCursor"
local lw = vim.api.nvim_open_win(buf, true, { relative = "editor", row = 1, col = 1, width = 20, height = 3 })
undo = mark.window(lw)
check(
  "no terminal cursor while it has focus",
  vim.o.guicursor == HIDDEN and vim.api.nvim_get_hl(0, { name = "NimbleMarkCursor" }).blend == 100,
  vim.o.guicursor
)
vim.cmd.wincmd("p")
check("the cursor shows again as focus leaves", vim.o.guicursor == shown, vim.o.guicursor)
vim.cmd.wincmd("p")
vim.wait(50)
check("and hides again as it comes back", vim.o.guicursor == HIDDEN, vim.o.guicursor)
vim.cmd.colorscheme("nimble")
check(
  "a colour scheme keeps it hidden",
  vim.o.guicursor == HIDDEN and vim.api.nvim_get_hl(0, { name = "NimbleMarkCursor" }).blend == 100
)
vim.api.nvim_win_set_buf(lw, vim.api.nvim_create_buf(false, true))
vim.wait(50)
check("another buffer in the window keeps its cursor", vim.o.guicursor == shown, vim.o.guicursor)
vim.api.nvim_win_set_buf(lw, buf)
vim.wait(50)
undo()
check("taken away, the cursor shows", vim.o.guicursor == shown, vim.o.guicursor)
mark.window(lw)
vim.cmd.close()
vim.wait(50)
check("closed, the cursor is as it was", vim.o.guicursor == shown, vim.o.guicursor)
local term = vim.api.nvim_create_buf(false, true)
vim.api.nvim_open_term(term, {})
local tw = vim.api.nvim_open_win(term, true, { relative = "editor", row = 1, col = 1, width = 20, height = 3 })
mark.window(tw)
vim.wait(50)
check("a terminal keeps its cursor", vim.o.guicursor == shown, vim.o.guicursor)
vim.cmd.close()
vim.wait(50)

-- The bottom key row.
sidebar.show("tree", { title = "File tree", keys = { { "<CR>", "open" }, { "?", "all keys", right = true } } })
local sw = sidebar.win()
local scfg = sw and vim.api.nvim_win_get_config(sw)
check("a one-row float on the last row", scfg and scfg.row == 41 and scfg.height == 1 and scfg.width == 100)
check("not focusable", scfg and scfg.focusable == false)
check("title, keys and the right group", sidebar.text():find("^   File tree    enter open") ~= nil, sidebar.text())
check("as wide as the screen", vim.api.nvim_strwidth(sidebar.text()) == 100)
sidebar.show("copilot", { title = "Copilot suggestion", icon = "ui.copilot", keys = {}, pad = 2 })
check(
  "a title with its icon",
  vim.startswith(sidebar.text(), "  " .. icons.get("ui.copilot").glyph .. " Copilot suggestion"),
  sidebar.text()
)
sidebar.hide("copilot")
check("the row's own group", vim.wo[sw].winhighlight:find("Normal:NimbleKeyRow", 1, true))
local before = vim.api.nvim_win_get_height(0)
sidebar.show("multi", { title = "Multi-cursor", keys = {} })
check("one owner at a time: the latest", sidebar.current() == "multi" and sidebar.text():find("Multi-cursor", 1, true))
sidebar.hide("multi")
check("the one before comes back", sidebar.current() == "tree" and sidebar.text():find("File tree", 1, true))
check("no window changes size", vim.api.nvim_win_get_height(0) == before)
sidebar.hide("tree")
check("gone with its last owner", sidebar.win() == nil and sidebar.current() == nil)

local guicursor = vim.o.guicursor
local stop =
  sidebar.watch("outline", { filetype = "nimbletestoutline", title = "Outline", keys = {}, hide_cursor = true })
vim.cmd("vsplit | enew")
vim.bo.filetype = "nimbletestoutline"
vim.wait(100, function()
  return sidebar.current() == "outline"
end)
check("a watched row shows while its window has focus", sidebar.current() == "outline")
check(
  "the terminal cursor is hidden there in Normal and Visual mode",
  vim.o.guicursor == guicursor .. ",n-v:block-NimbleCursorHidden"
    and vim.api.nvim_get_hl(0, { name = "NimbleCursorHidden" }).blend == 100,
  vim.o.guicursor
)
vim.cmd.wincmd("p")
vim.wait(100, function()
  return sidebar.current() == nil
end)
check("and goes when focus leaves", sidebar.current() == nil)
check("the cursor shows again", vim.o.guicursor == guicursor, vim.o.guicursor)
stop()

vim.cmd("qall!")
