-- The panel's layout and key labels in a real session, at the sizes people use: names in full from
-- 100 columns on, the state against the right edge, the details beside the list when there is
-- room, Option keys named by their chord, the <C-_> twins folded into their Ctrl-/ key, and the
-- Keys tab on the active keys until "a". Then the Keys and Main drawings at 150x42, and paging there.
local t = require("e2e.helper")

t.check("lazy.nvim has nothing left to install", t.wait_lazy(300000))
local modules = require("nimblevim.modules")
local panel = require("nimblevim.panel")
local restart = require("nimblevim.panel.restart")
local icons = require("nimblevim.ui.icons")
local ON, OFF = icons.get("mark.on").glyph, icons.get("mark.off").glyph
local ICON = "[\192-\255][\128-\191]*"
local MORE = vim.pesc(icons.get("mark.more_below").glyph)

local function lines()
  return panel.lines()
end
local function find(pattern, plain)
  for i, line in ipairs(lines()) do
    if line:find(pattern, 1, plain) then
      return i, line
    end
  end
end
local function footer()
  return panel.footer()
end
local function details_of(name)
  for i, line in ipairs(lines()) do
    if line:find(name, 1, true) then
      vim.api.nvim_win_set_cursor(panel.info().win, { i, 0 })
      vim.api.nvim_exec_autocmds("CursorMoved", { buffer = panel.info().buf })
      return table.concat(panel.details(), "\n")
    end
  end
  return ""
end
local function resize(cols, rows)
  vim.o.columns, vim.o.lines = cols, rows
  vim.api.nvim_exec_autocmds("VimResized", {})
end
-- A details text with each line's icon, or the two cells standing in for one, left out.
local function after_icons(text)
  return (
    table.concat(
      vim.tbl_map(function(l)
        return l:match("^" .. ICON .. " (.*)$") or l:match("^  (.*)$") or l
      end, vim.split(text, "\n")),
      "\n"
    )
  )
end
local function module_row(mod)
  for _, line in ipairs(lines()) do
    local rest = line:match("^  " .. ON .. " (.*)$") or line:match("^  " .. OFF .. " (.*)$")
    rest = rest and rest:gsub("^" .. ICON .. " ", "")
    if rest and (rest == mod.name or vim.startswith(rest, mod.name .. "  ")) then
      return line
    end
  end
end

t.keys(",m")
for _, size in ipairs({ { 160, 45 }, { 100, 30 }, { 80, 24 } }) do
  resize(size[1], size[2])
  local at = ("%dx%d"):format(size[1], size[2])
  local width = vim.api.nvim_win_get_config(panel.info().win).width
  local narrow = panel.info().narrow
  local cut, misplaced, wide
  for _, mod in ipairs(modules.all()) do
    local line = module_row(mod)
    local st = (require("nimblevim.panel.modules").short[restart.module_state(mod.id)] or {})[1]
    if not line then
      cut = cut or mod.name
    elseif st and (vim.fn.strdisplaywidth(line) ~= width - 2 or not vim.endswith(line, "  " .. st)) then
      misplaced = misplaced or line
    end
  end
  for _, l in ipairs(lines()) do
    if vim.fn.strdisplaywidth(l) > width then
      wide = wide or l
    end
  end
  if size[1] >= 100 then
    t.check("no module name is cut at " .. at, cut == nil, cut)
  end
  t.check("the state ends two cells from the edge at " .. at, misplaced == nil, misplaced)
  t.check(
    "the details sit beside the list from 100 columns on, at " .. at,
    narrow == (size[1] < 100) and (narrow or width == 50),
    vim.inspect({ narrow, width })
  )
  t.check("no line is wider than the panel at " .. at, wide == nil, wide)
end

local mac = modules.get("keys.mac-option")
local function set(name)
  return (vim.env[name] or "") ~= ""
end
-- The Option keys map on a Mac or over SSH: this real start has the machine's own.
local mapped = vim.fn.has("mac") == 1 or set("SSH_CONNECTION") or set("SSH_CLIENT") or set("SSH_TTY")
resize(160, 45)
local option = details_of("Option-key shortcuts (Mac)")
if mapped then
  t.check(
    "the Option keys details name chords",
    option:find("Shift-Option-F", 1, true) and not option:find("Ï", 1, true),
    option
  )
else
  t.check(
    "off a Mac and SSH the Option keys details say it maps nothing",
    option:find("Mac or SSH from a Mac only", 1, true),
    option
  )
end
local term = details_of("Floating terminal")
t.check("the terminal details list Ctrl-/ once", select(2, term:gsub("Ctrl%-/ ", "")) == 1, term)

t.keys("2")
t.check("2 shows Keys", panel.info().tab == "keys")
t.check("the footer offers a every key", footer():find("a every key, working or not", 1, true) ~= nil, footer())
t.check(
  "by default no row is a key that does nothing now",
  find("not built yet$") == nil and find("  off$") == nil and find("replaced by yours$") == nil,
  table.concat(lines(), "\n")
)
t.check("an off module is left out", find("^  " .. ICON .. " PYTHON REPL") == nil)
if mac and modules.running(mac.id) and mapped then
  local _, grep = find("^    Shift%-Option%-F ")
  t.check("Shift-Option-F, with its desc", grep and grep:match("Search text in files") ~= nil, grep)
  local _, go1 = find("^    Option%-1 ")
  t.check("Option-1", go1 and go1:find("Go to buffer 1", 1, true) and not go1:find("(Option", 1, true), go1)
end
local typed = vim
  .iter({ "Ï", "∏", "¨", "€", "¡", "™", "£", "¢", "∞", "§", "¶", "•", "ª", "º", "”", "’" })
  :find(function(ch)
    return find("    " .. ch .. " ", true) ~= nil
  end)
t.check("no key reads as the character macOS types", typed == nil, typed)
t.check("no Ctrl-_ row: the twins are folded", find("Ctrl-_", true) == nil and find("<C-_>", true) == nil)
local _, hide = find("^    Ctrl%-/ .*Hide the floating terminal")
t.check("the terminal's Ctrl-/ key is there", hide ~= nil, table.concat(lines(), "\n"))

t.keys("a")
t.keys("gg")
t.check("a shows them all", footer():find("a only keys that work", 1, true) ~= nil, footer())
t.check("an off module's keys are back, marked", find("^  " .. ICON .. " PYTHON REPL  off") ~= nil)
t.keys("a")
t.check("a again: active only", find("^  " .. ICON .. " PYTHON REPL") == nil)

-- The Keys drawing at 150x42: space g under Finder, its details beside the list, enter to Finder.
resize(150, 42)
t.keys("gg")
t.check("the Keys header sums up", vim.endswith(panel.header(), "keys that work now"), panel.header())
local L = panel.info().layout
local more = vim.api.nvim_buf_get_lines(panel.info().frame_buf, L.list + L.list_rows, L.list + L.list_rows + 1, false)[1]
t.check("the Keys list ends in more, without a count", more:match("^│  " .. MORE .. " more%s+│") ~= nil, more)
local _, finder = find("^  " .. ICON .. " FINDER  %d+ keys$")
t.check("Finder's keys sit under FINDER  N keys", finder ~= nil, table.concat(lines(), "\n"))
local grep = after_icons(details_of("Search text in files"))
t.check(
  "space g's details: mode, owner with its checkbox, works, more from Finder",
  vim.startswith(grep, "space g\nSearch text in files\n\nMode          normal\nFrom          Finder  " .. ON .. " on\n")
    and grep:find("\nWorks         yes, nothing of yours replaces it\n\nMore from Finder  %d+\n") ~= nil,
  grep
)
local dpos = vim.api.nvim_win_get_position(panel.info().details)
local title = t.cell(dpos[1], dpos[2])
t.check("the key on top is the key colour, bold", title.char == "s" and title.bold and title.fg == t.hex("NimbleKey"), vim.inspect(title))
t.keys("<CR>")
t.check(
  "enter goes to Finder on the Modules tab",
  panel.info().tab == "modules" and vim.api.nvim_get_current_line() == "  " .. ON .. " Finder",
  vim.api.nvim_get_current_line()
)
t.check(
  "the Modules header counts the modules on",
  panel.header():match("%d+ of " .. #modules.all() .. " on$") ~= nil,
  panel.header()
)
local fdetails = after_icons(table.concat(panel.details(), "\n"))
t.check(
  "Finder's details as drawn",
  fdetails:match("^Finder%s+" .. ON .. " on\neditor%.finder · Editor · on by default\n\nKeys  %d+\nCtrl%-p        Find a file\n") ~= nil
    and fdetails:find("\nNeeds         nothing else\nInstalls      no tools\nSettings      none\n\nPlugins  %d+\n") ~= nil,
  fdetails
)
t.check(
  "the wide footer as drawn",
  vim.startswith(footer(), "space toggle    s settings    d default    / filter    [ ] group    Ctrl-d Ctrl-u scroll details")
    and vim.endswith(footer(), "? help    q close"),
  footer()
)
-- The border meets the fill: every border cell on the panel's fill, so the half cell inside the
-- line is the same colour as the header, list, details and key row beside it. Measured on the
-- three places a dark strip showed when the border cells were the editor's colour.
local pal = require("nimblevim.theme.palette")
local box, ML = t.outer(panel.info().frame), panel.info().layout
local joins = { box.row + 1 + ML.top_rule, box.row + 1 + ML.bottom_rule }
local ok, bad = t.border(box, pal.border, pal.bg, joins)
t.check("the square border, every cell on the panel's fill", ok, bad)
local function meets(name, edge, inner, fill)
  local e, i = t.cell(edge[1], edge[2]), t.cell(inner[1], inner[2])
  t.check(name, e.bg == fill and i.bg == fill, vim.inspect({ edge = e, inner = i }))
end
local hrow = box.row + 1 + ML.header
meets("over the header: the top line on its fill", { box.row, box.col + 75 }, { hrow, box.col + 75 }, pal.bg)
t.check("the top line is a thin line", t.cell(box.row, box.col + 75).char == "─")
local lrow = box.row + 1 + ML.list + 8
meets("beside the list: the left line on the list's fill", { lrow, box.col }, { lrow, box.col + 1 }, pal.bg)
local right = box.col + box.width - 1
meets("beside the details: the right line on their fill", { lrow, right }, { lrow, right - 1 }, pal.bg)
local lwin = panel.info().win
local srow = vim.api.nvim_win_get_position(lwin)[1] + vim.fn.line(".", lwin) - vim.fn.line("w0", lwin)
local sel, sedge = t.cell(srow, box.col + 1), t.cell(srow, box.col)
t.check(
  "beside the selected row: the left line on the panel's fill, then the row",
  sedge.bg == pal.bg and sel.bg == pal.selection,
  vim.inspect({ edge = sedge, inner = sel })
)
local frow = box.row + 1 + ML.footer
meets("beside the key row: the right line on its fill", { frow, right }, { frow, right - 1 }, pal.bg)
local bottom = box.row + box.height - 1
meets("under the key row: the bottom line on its fill", { bottom, right - 1 }, { frow, right - 1 }, pal.bg)

-- Paging, typed, at 150x42: on Keys Ctrl-d Ctrl-u move the list half a page and Ctrl-f Ctrl-b a
-- page, to a key, stopping at both ends, the first row shown never blank. Beside the Modules
-- details Ctrl-d scrolls them and leaves the row; Ctrl-f pages the list.
local function at()
  return vim.fn.line(".", panel.info().win)
end
local function first_shown()
  local pos = vim.api.nvim_win_get_position(lwin)
  local cells = {}
  for c = 0, vim.api.nvim_win_get_width(lwin) - 1 do
    cells[#cells + 1] = t.cell(pos[1], pos[2] + c).char
  end
  return vim.trim(table.concat(cells))
end
t.keys("2")
t.keys("gg")
local first_key = at()
local h = vim.api.nvim_win_get_height(lwin)
local half = math.floor(h / 2)
for _, step in ipairs({ { "<C-d>", half }, { "<C-f>", h - 2 }, { "<C-u>", -half }, { "<C-b>", 2 - h } }) do
  local from = at()
  t.keys(step[1])
  local moved, n = at() - from, step[2]
  t.check(
    "Keys: " .. step[1] .. " moves the list " .. n .. " rows, to a key",
    (n > 0 and moved >= n and moved <= n + 2 or n < 0 and (moved <= n and moved >= n - 2 or at() == first_key))
      and vim.api.nvim_get_current_line():match("^    %S") ~= nil,
    vim.inspect({ from, at(), vim.api.nvim_get_current_line() })
  )
  t.check(
    "Keys: the first row shown after " .. step[1] .. " is not blank",
    first_shown() ~= "",
    vim.fn.line("w0", lwin)
  )
end
t.keys("G")
local last_key = at()
t.keys("<C-f>")
t.keys("<C-d>")
t.check("Ctrl-f and Ctrl-d stop at the last key", at() == last_key, vim.inspect({ at(), last_key }))
t.keys("gg")
t.keys("<C-b>")
t.keys("<C-u>")
t.check(
  "Ctrl-b and Ctrl-u stop at the first key, its heading shown",
  at() == first_key and vim.fn.line("w0", lwin) == 1 and first_shown():find("CORE", 1, true),
  first_shown()
)
t.keys("1")
details_of("Syntax and text objects")
local syn_row, dtop = at(), vim.fn.line("w0", panel.info().details)
t.keys("<C-d>")
t.check(
  "beside the Modules details Ctrl-d scrolls them and leaves the row",
  at() == syn_row and vim.fn.line("w0", panel.info().details) > dtop,
  vim.inspect({ at(), syn_row, dtop, vim.fn.line("w0", panel.info().details) })
)
t.keys("gg")
local first_mod = at()
t.keys("<C-f>")
t.check("Ctrl-f pages the Modules list", at() - first_mod >= h - 2, vim.inspect({ first_mod, at() }))
t.keys("q")
t.check("q closes", not panel.is_open())
