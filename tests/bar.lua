-- Run with: make test
-- The top bar (lua/nimblevim/ui/bar.lua) in every state of the BarStates drawing, and the width
-- rules, on the pure layout function under nvim --clean.
local root = vim.fn.getcwd()
vim.opt.rtp:prepend(root)

local function check(name, ok, detail)
  if not ok then
    io.stderr:write("FAIL " .. name .. (detail and (": " .. tostring(detail)) or "") .. "\n")
    os.exit(1)
  end
  io.stdout:write("ok   " .. name .. "\n")
end

local bar = require("nimblevim.ui.bar")
local p = require("nimblevim.theme.palette")
vim.cmd.colorscheme("nimble")

-- The cells of a layout: { char, group } per screen column, 1-based.
local function cells(chunks)
  local out = {}
  for _, c in ipairs(chunks) do
    for _, ch in ipairs(vim.fn.split(c[1], "\\zs")) do
      out[#out + 1] = { ch = ch, group = c[2], buf = c.buf }
    end
  end
  return out
end

local function text(chunks)
  return bar.text(chunks)
end

-- The characters of the cells first..last.
local function chars(chunks, first, last)
  return table.concat(vim.tbl_map(function(c)
    return c.ch
  end, vim.list_slice(cells(chunks), first, last)))
end

-- The group of the cells first..last when they share one, else nil.
local function group(chunks, first, last)
  local all = cells(chunks)
  local g = all[first] and all[first].group
  for i = first, last or first do
    if not all[i] or all[i].group ~= g then
      return nil
    end
  end
  return g
end

local function hex(name, attr)
  local v = vim.api.nvim_get_hl(0, { name = name, link = false })[attr]
  return v and ("#%06x"):format(v) or nil
end

local function tabs(names, current)
  local out = {}
  for i, name in ipairs(names) do
    out[i] = { name = name, current = i == (current or 1), buf = 100 + i }
  end
  return out
end

local THREE = { "CartService.php", "web.php", "Product.php" }

local function state(over)
  local s = {
    mode = "n",
    recording = "",
    tabs = tabs(THREE),
    numbered = true,
    errors = 0,
    warnings = 0,
    branch = "main",
    changes = { added = 2, changed = 1, removed = 1 },
    position = "26:9",
  }
  for k, v in pairs(over or {}) do
    s[k] = v
  end
  return s
end

-- Icons (ui/icons.lua) with their space cell: the file types, the branch, the problems.
local icons = require("nimblevim.ui.icons")
local function icon(role)
  return role.glyph .. " "
end
local PHP, TS, TXT = icon(icons.file("a.php")), icon(icons.file("a.ts")), icon(icons.file("a.txt"))
local ERR, WARN = icon(icons.diagnostic("error")), icon(icons.diagnostic("warn"))
local DOT = icons.get("mark.modified").glyph
local LEFT = "        1  " .. PHP .. "CartService.php      2  " .. PHP .. "web.php      3  " .. PHP .. "Product.php   "
local LEFT2 = "        1  " .. PHP .. "CartService.php      2  " .. PHP .. "web.php   "
local MAIN = icon(icons.get("git.branch")) .. "main"
local N = "  N  "
local RIGHT = "   " .. MAIN .. "   +2 ~1 -1   26:9   " .. N
local function spaces(n)
  return (" "):rep(n)
end

-- 1. Normal: the Edit drawing's row 1.
local normal = bar.layout(state(), 150)
check("normal: 150 cells", vim.api.nvim_strwidth(text(normal)) == 150, #text(normal))
check("normal: text as drawn", text(normal) == LEFT .. spaces(44) .. RIGHT, "[" .. text(normal) .. "]")
check("normal: 5 cells of bar before the first tab", group(normal, 1, 5) == "NimbleBar")
check("normal: the mode block is the last 5 cells", group(normal, 146, 150) == "NimbleBarModeNormal")
check("normal: the current tab is cols 6-31 on the editor background", group(normal, 6, 8) == "NimbleBarTabCurrent")
check("normal: its number is leaf and bold", group(normal, 9) == "NimbleBarTabNumberCurrent")
check(
  "normal: the file's icon at col 12, then a space",
  chars(normal, 12, 13) == PHP and group(normal, 12, 13) == "NimbleIconPurpleOnNimbleBarTabCurrent"
)
check(
  "the icon in its type's colour on the tab's background, not bold",
  hex("NimbleIconPurpleOnNimbleBarTabCurrent", "fg") == p.keyword
    and hex("NimbleIconPurpleOnNimbleBarTabCurrent", "bg") == p.bg
    and not vim.api.nvim_get_hl(0, { name = "NimbleIconPurpleOnNimbleBarTabCurrent" }).bold
)
check("normal: its name is bright and bold", group(normal, 14, 28) == "NimbleBarTabCurrent" and group(normal, 29, 31))
check(
  "normal: the other tabs are muted",
  group(normal, 32, 37) == "NimbleBarTab" and group(normal, 40, 49) == "NimbleBarTab" and group(normal, 50, 71) == nil
)
check(
  "normal: their icons on the bar",
  chars(normal, 38, 39) == PHP
    and group(normal, 38, 39) == "NimbleIconPurpleOnNimbleBarTab"
    and hex("NimbleIconPurpleOnNimbleBarTab", "bg") == p.bg_deep
)
check(
  "every file type has its icon",
  chars(bar.layout(state({ tabs = tabs({ "cart.ts" }) }), 150), 12, 13) == TS
    and chars(bar.layout(state({ tabs = tabs({ "[No Name]" }) }), 150), 12, 13) == TXT
)
check("normal: the fill is the bar", group(normal, 72, 118) == "NimbleBar")
check(
  "normal: the branch icon at col 119, muted, and the branch at col 121",
  group(normal, 119, 120) == "NimbleIconMuted" and group(normal, 121, 124) == "NimbleBarBranch"
)
check(
  "normal: the counts are added, changed, removed",
  group(normal, 128, 129) == "NimbleBarAdd"
    and group(normal, 131, 132) == "NimbleBarChange"
    and group(normal, 134, 135) == "NimbleBarDelete"
)
check(
  "normal: the position ends 3 cells before the mode block",
  vim.endswith(text(normal), "26:9   " .. N) and group(normal, 139, 142) == "NimbleBarPos"
)
check("normal: clicking a tab knows its buffer", cells(normal)[15].buf == 101 and cells(normal)[35].buf == 102)

-- The groups have the drawn colours.
check(
  "N is #141b27 on leaf, bold",
  hex("NimbleBarModeNormal", "bg") == p.leaf and hex("NimbleBarModeNormal", "fg") == p.bg_deep
)
check(
  "the current tab sits on the editor background",
  hex("NimbleBarTabCurrent", "bg") == p.bg and hex("NimbleBarTabCurrent", "fg") == p.fg_bright
)
check("its number is leaf", hex("NimbleBarTabNumberCurrent", "fg") == p.leaf)
check("the bar is #141b27", hex("NimbleBar", "bg") == p.bg_deep and hex("NimbleBarTab", "fg") == p.muted)
check(
  "the counts are leaf, number, error",
  hex("NimbleBarAdd", "fg") == p.leaf
    and hex("NimbleBarChange", "fg") == p.number
    and hex("NimbleBarDelete", "fg") == p.error
)
check("the position is text", hex("NimbleBarPos", "fg") == p.fg)

-- 2. Insert.
local insert = bar.layout(state({ mode = "i", position = "27:46" }), 150)
check(
  "insert: I on func, at the right end",
  vim.endswith(text(insert), "  I  ") and group(insert, 146, 150) == "NimbleBarModeInsert"
)
check("insert: the position", vim.endswith(text(insert), "   27:46     I  ") and vim.api.nvim_strwidth(text(insert)) == 150)
check("I is func", hex("NimbleBarModeInsert", "bg") == p.func)

-- 3. Visual: the position becomes the size of the selection.
local visual = bar.layout(state({ mode = "V", position = bar.selection("V", 12, 5, 15, 5) }), 150)
check(
  "visual: V on keyword",
  vim.endswith(text(visual), "  V  ") and hex("NimbleBarModeVisual", "bg") == p.keyword
)
check(
  "visual: 4 lines in place of the position",
  vim.endswith(text(visual), "   " .. MAIN .. "   +2 ~1 -1   4 lines     V  "),
  text(visual)
)
check(
  "a linewise selection counts lines",
  bar.selection("V", 15, 1, 12, 9) == "4 lines" and bar.selection("V", 3, 1, 3, 1) == "1 line"
)
check("a charwise one over lines counts lines", bar.selection("v", 3, 1, 5, 2) == "3 lines")
check(
  "a charwise one on one line counts characters",
  bar.selection("v", 3, 9, 3, 2) == "8 chars" and bar.selection("v", 3, 2, 3, 2) == "1 char"
)
check("a block is rows by columns", bar.selection("\22", 2, 4, 5, 9) == "4x6")
check("select mode counts the same way", bar.selection("S", 1, 1, 2, 1) == "2 lines" and bar.mode("s") == "S")

-- 4. Recording into register q: after the position, before the mode block.
local rec = bar.layout(state({ recording = "q" }), 150)
local REC = icon(icons.get("mark.recording"))
check("recording: before the mode block", chars(rec, 129, 145) == REC .. "recording @q   ", text(rec))
check(
  "recording: in the error colour",
  group(rec, 131, 145) == "NimbleBarRecording" and hex("NimbleBarRecording", "fg") == p.error
)
check("recording: its icon red", group(rec, 129, 130) == "NimbleIconRed" and hex("NimbleIconRed", "fg") == p.error)
check("recording: the tabs stay", chars(rec, 6, 31) == "   1  " .. PHP .. "CartService.php   ")
check(
  "recording: still 150 cells, the right group kept",
  vim.api.nvim_strwidth(text(rec)) == 150
    and vim.endswith(text(rec), "   " .. MAIN .. "   +2 ~1 -1   26:9   " .. REC .. "recording @q   " .. N),
  text(rec)
)

-- 5. Unsaved changes: a yellow dot after the name, inside the tab.
local three = tabs(THREE)
three[1].modified = true
local unsaved = bar.layout(state({ tabs = three }), 150)
check(
  "unsaved: the dot follows the name",
  chars(unsaved, 6, 33) == "   1  " .. PHP .. "CartService.php " .. DOT .. "   ",
  text(unsaved)
)
check(
  "unsaved: the dot is the modified icon, amber on the tab",
  group(unsaved, 30) == "NimbleIconAmberOnNimbleBarTabCurrent"
    and hex("NimbleIconAmberOnNimbleBarTabCurrent", "fg") == p.number
    and hex("NimbleIconAmberOnNimbleBarTabCurrent", "bg") == p.bg,
  group(unsaved, 30)
)
three = tabs(THREE)
three[2].modified = true
local other = bar.layout(state({ tabs = three }), 150)
check(
  "an unsaved file that is not current gets the dot too",
  text(other):find("2  " .. PHP .. "web.php " .. DOT, 1, true) and group(other, 48) == "NimbleIconAmberOnNimbleBarTab"
)

-- 6. Errors and warnings in this file, after the change counts: an icon and a count each.
local diag = bar.layout(state({ errors = 2, warnings = 1 }), 150)
local DIAG = "   " .. MAIN .. "   +2 ~1 -1   " .. ERR .. "2  " .. WARN .. "1   26:9   " .. N
check("diagnostics: after the counts", vim.endswith(text(diag), DIAG), text(diag))
check(
  "diagnostics: the error icon at col 128, the warning icon at col 133",
  chars(diag, 128, 130) == ERR .. "2" and chars(diag, 133, 135) == WARN .. "1",
  chars(diag, 125, 150)
)
check(
  "diagnostics: icons and counts red and amber",
  group(diag, 128, 129) == "NimbleIconRed"
    and group(diag, 130) == "NimbleBarError"
    and group(diag, 133, 134) == "NimbleIconAmber"
    and group(diag, 135) == "NimbleBarWarn"
)
check(
  "diagnostics: colours",
  hex("NimbleBarError", "fg") == p.error
    and hex("NimbleBarWarn", "fg") == p.number
    and hex("NimbleIconAmber", "fg") == p.number
)
check(
  "one error alone",
  vim.endswith(text(bar.layout(state({ errors = 1 }), 150)), "   +2 ~1 -1   " .. ERR .. "1   26:9   " .. N)
)
check(
  "warnings alone",
  vim.endswith(text(bar.layout(state({ warnings = 3 }), 150)), "   +2 ~1 -1   " .. WARN .. "3   26:9   " .. N)
)

-- 7. Eight open files: the ones that do not fit collapse into +N. Four tabs and +4 fit in 150 cells
-- with the 5 cells before the first tab and the mode block at the right end.
local EIGHT = {
  "CartService.php",
  "web.php",
  "Product.php",
  "Money.php",
  "cart.ts",
  "OrderService.php",
  "Checkout.vue",
  "routes.php",
}
local eight = bar.layout(state({ tabs = tabs(EIGHT) }), 150)
local shown = LEFT .. "   4  " .. PHP .. "Money.php      +4   "
local plus = vim.fn.strchars(shown)
check("eight files: tabs 1-4 then +4", vim.startswith(text(eight), shown), text(eight))
check(
  "eight files: +4 is text colour",
  group(eight, plus - 4, plus - 3) == "NimbleBarMore" and hex("NimbleBarMore", "fg") == p.fg
)
check("eight files: the right group stays", vim.endswith(text(eight), RIGHT) and vim.api.nvim_strwidth(text(eight)) == 150)
local late = bar.layout(state({ tabs = tabs(EIGHT, 8) }), 150)
check(
  "the current file stays in view when it is past the fit",
  text(late):find("8  " .. PHP .. "routes.php", 1, true) and text(late):find("+", 1, true),
  text(late)
)
check(
  "the run that holds it starts as far left as fits",
  not text(late):find("   1  ", 1, true) and text(late):find("+", 1, true) > text(late):find("routes.php", 1, true)
)

-- 8. 75 columns: the branch and change counts go first, a tab that does not fit collapses into +1,
-- the position stays.
local narrow = bar.layout(state(), 75)
check(
  "75 columns: two tabs, +1 and the position, exactly",
  text(narrow) == LEFT2 .. "   +1   " .. spaces(3) .. "   26:9   " .. N,
  "[" .. text(narrow) .. "]"
)
local narrow_diag = bar.layout(state({ errors = 2 }), 80)
check(
  "80 columns: diagnostics go after the branch and counts",
  text(narrow_diag) == LEFT2 .. "   +1   " .. spaces(2) .. "   " .. ERR .. "2   26:9   " .. N,
  text(narrow_diag)
)
check("all three tabs when they fit with the position", text(bar.layout(state(), 86)) == LEFT .. "   26:9   " .. N)
local mid = bar.layout(state(), 95)
check("the counts go before the branch", text(mid) == LEFT .. "   " .. MAIN .. "   26:9   " .. N, text(mid))
local tight = bar.layout(state(), 60)
check(
  "then the tabs fold into +N",
  text(tight):find("1  " .. PHP .. "CartService.php", 1, true)
    and text(tight):find("+2", 1, true)
    and vim.endswith(text(tight), "26:9   " .. N),
  text(tight)
)
check("still exactly the width", vim.api.nvim_strwidth(text(tight)) == 60)
local tiny = bar.layout(state(), 34)
check(
  "then only the current tab, its name cut",
  vim.api.nvim_strwidth(text(tiny)) == 34 and text(tiny):find("…", 1, true) and vim.endswith(text(tiny), "26:9   " .. N),
  text(tiny)
)
check(
  "narrower than the position and the mode: cut at the left edge, the mode kept",
  text(bar.layout(state(), 12)) == "26:9   " .. N,
  text(bar.layout(state(), 12))
)

-- The modes drawn in other screens and the ones not drawn.
check("C (Cmdline) on number", bar.mode("c") == "C" and hex("NimbleBarModeCommand", "bg") == p.number)
local cmd = bar.layout(state({ mode = "c" }), 150)
check(
  "the C block is 5 cells like the others, after the position",
  vim.endswith(text(cmd), "26:9     C  ")
)
check(
  "R on error",
  bar.mode("Rv") == "R"
    and select(2, bar.mode("Rv")) == "NimbleBarModeReplace" and hex("NimbleBarModeReplace", "bg") == p.error
)
check("T on type", bar.mode("t") == "T" and hex("NimbleBarModeTerminal", "bg") == p.type)
check("operator pending and terminal-normal are N", bar.mode("no") == "N" and bar.mode("nt") == "N")

-- Parts that are off or empty.
local quiet = bar.layout(state({ branch = nil, changes = { added = 0, changed = 0, removed = 0 } }), 150)
check("no branch and no changes: only the position on the right", vim.endswith(text(quiet), "   26:9   " .. N), text(quiet))
local some = bar.layout(state({ changes = { added = 3, changed = 0, removed = 0 } }), 150)
check("only the counts that are not zero", vim.endswith(text(some), "   " .. MAIN .. "   +3   26:9   " .. N), text(some))
local no_status = bar.layout({ tabs = tabs(THREE), numbered = true }, 150)
check(
  "ui.statusline off: tabs only",
  vim.startswith(text(no_status), "        1  " .. PHP .. "CartService.php   ") and vim.trim(text(no_status)):find("Product.php$")
)
local no_tabs = bar.layout(state({ tabs = { { name = "CartService.php", current = true } }, numbered = false }), 150)
check(
  "editor.buffers off: the current file without a number",
  chars(no_tabs, 6, 28) == "   " .. PHP .. "CartService.php   ",
  text(no_tabs)
)
check(
  "no files: fill, right group, mode",
  text(bar.layout(state({ tabs = {} }), 150)) == spaces(115) .. RIGHT
)
local pct = bar.layout(state({ tabs = tabs({ "100%.txt" }) }), 150)
check("render-safe names: layout keeps the % as text", text(pct):find("100%.txt", 1, true))

-- render(): the 'tabline' string in a real editor (nvim --clean, so util/buffers and no modules).
bar.show.status, bar.show.tabs = true, true
local dir = vim.fn.tempname()
vim.fn.mkdir(dir .. "/a", "p")
vim.fn.mkdir(dir .. "/b", "p")
vim.cmd.edit(dir .. "/a/same.txt")
vim.cmd.edit(dir .. "/b/same.txt")
vim.cmd.edit(vim.fn.fnameescape(dir .. "/50%.txt"))
vim.o.columns = 150
local function eval()
  return vim.api.nvim_eval_statusline(bar.render(), { use_tabline = true, highlights = true, maxwidth = 150 })
end
local res = eval()
check("render: as wide as the screen", res.width == 150, res.width)
check(
  "render: files with one name show their folder",
  res.str:find("1  " .. TXT .. "a/same.txt", 1, true) and res.str:find("2  " .. TXT .. "b/same.txt", 1, true),
  res.str
)
check("render: a % in a name is shown as is", res.str:find("3  " .. TXT .. "50%.txt", 1, true), res.str)
check(
  "render: N and the position",
  vim.endswith(res.str, "   1:1     N  "),
  res.str
)
check("render: highlights end with the mode block", res.highlights[#res.highlights].group == "NimbleBarModeNormal")
check(
  "render: click labels name the buffer",
  bar.render():find("%%" .. vim.fn.bufnr(dir .. "/a/same.txt") .. "@v:lua.NimbleBarClick@") ~= nil
)
_G.NimbleBarClick(vim.fn.bufnr(dir .. "/a/same.txt"))
check("clicking a tab shows that file", vim.api.nvim_get_current_buf() == vim.fn.bufnr(dir .. "/a/same.txt"))
eval()
vim.api.nvim_buf_set_lines(0, 0, -1, false, { "one", "  two" })
vim.api.nvim_win_set_cursor(0, { 2, 3 })
local scratch = vim.api.nvim_create_buf(false, true)
vim.api.nvim_buf_set_lines(scratch, 0, -1, false, { "a", "b", "c", "d", "e", "f" })
local float = vim.api.nvim_open_win(scratch, true, { relative = "editor", row = 2, col = 2, width = 20, height = 6 })
vim.api.nvim_win_set_cursor(float, { 6, 0 })
check("a float with focus: the position of the file beside it", vim.endswith(eval().str, "   2:4     N  "), eval().str)
vim.api.nvim_win_close(float, true)
vim.cmd("topleft vsplit")
-- Drawn while the new split still shows the file, before the sidebar takes it over.
eval()
vim.api.nvim_win_set_buf(0, scratch)
vim.api.nvim_win_set_cursor(0, { 5, 0 })
check("a sidebar with focus: the same", vim.endswith(eval().str, "   2:4     N  "), eval().str)
vim.cmd("close")
vim.cmd("silent undo")
vim.cmd("enew")
vim.bo.buflisted = false
check("a buffer that is not a file keeps the last file current", eval().str:find("a/same.txt", 1, true) ~= nil)
local cur = vim.iter(eval().highlights):find(function(h)
  return h.group == "NimbleBarTabNumberCurrent"
end)
check("and draws it as the current tab", cur and eval().str:sub(cur.start + 1, cur.start + 1) == "1", vim.inspect(cur))
vim.cmd("buffer " .. vim.fn.bufnr(dir .. "/b/same.txt"))
vim.api.nvim_buf_set_lines(0, 0, -1, false, { "one", "two", "three", "four" })
vim.cmd("normal! ggVjj")
check(
  "render: V with the line count",
  vim.endswith(eval().str, "   3 lines     V  "),
  eval().str
)
vim.cmd("normal! \27")
check("render: the unsaved dot", eval().str:find("b/same.txt " .. DOT, 1, true) ~= nil, eval().str)
vim.diagnostic.set(vim.api.nvim_create_namespace("bar_test"), 0, {
  { lnum = 0, col = 0, message = "x", severity = vim.diagnostic.severity.ERROR },
  { lnum = 1, col = 0, message = "y", severity = vim.diagnostic.severity.WARN },
})
check(
  "render: this file's errors and warnings",
  eval().str:find(ERR .. "1  " .. WARN .. "1", 1, true) ~= nil,
  eval().str
)
local txt_hl = vim.iter(eval().highlights):find(function(h)
  return h.group == "NimbleIconMutedOnNimbleBarTabCurrent"
end)
check(
  "render: the current text file's icon muted on the tab",
  txt_hl and hex(txt_hl.group, "fg") == p.muted and hex(txt_hl.group, "bg") == p.bg,
  vim.inspect(eval().highlights)
)
vim.b.gitsigns_head = "main"
vim.b.gitsigns_status_dict = { added = 2, changed = 1, removed = 0 }
check("render: gitsigns' branch and counts", eval().str:find("main   +2 ~1   ", 1, true) ~= nil, eval().str)
bar.show.status = false
check(
  "render: ui.statusline off shows no mode",
  not vim.iter(eval().highlights):any(function(h)
    return vim.startswith(h.group, "NimbleBarMode")
  end)
)
bar.show.tabs = false
check(
  "render: editor.buffers off shows only this file",
  vim.trim(eval().str) == TXT .. "same.txt " .. DOT,
  eval().str
)
bar.show.status, bar.show.tabs = true, true

-- Under another scheme the bar groups follow their links.
vim.cmd.colorscheme("default")
check("under another scheme the mode block keeps a colour", hex("NimbleBarModeNormal", "bg") ~= nil)
