-- Run with: make test
-- The start screen's layout (modules/ui/dashboard.lua) on the drawn 150 x 42 screen and on smaller
-- ones, and how it reads git status, under nvim --clean.
local root = vim.fn.getcwd()
vim.opt.rtp:prepend(root)

local function check(name, ok, detail)
  if not ok then
    io.stderr:write("FAIL " .. name .. (detail and (": " .. tostring(detail)) or "") .. "\n")
    os.exit(1)
  end
  io.stdout:write("ok   " .. name .. "\n")
end

-- lazy.nvim's checker has run and found two updates.
package.loaded["lazy.core.config"] = {
  options = { checker = { enabled = true } },
  plugins = { a = { _ = { updates = {} } }, b = { _ = { updates = {} } }, c = { _ = {} } },
}

local start = require("nimblevim.modules.ui.dashboard")
local leaf = require("nimblevim.theme.leaf")

-- Rows as the screen shows them (0-based, as the drawings count), each { text, col }.
local function screen(s, rows, cols)
  local l = start.layout(s, rows, cols)
  local out = {}
  for r, line in pairs(l.lines) do
    local text = {}
    for _, c in ipairs(line.chunks) do
      text[#text + 1] = c[1]
    end
    out[r - 1] = { text = table.concat(text), col = line.col, chunks = line.chunks, sel = line.sel }
  end
  return out, l
end

local function find(rows, text)
  for r, line in pairs(rows) do
    local at = line.text:find(text, 1, true)
    if at then
      return r, line.col + vim.fn.strdisplaywidth(line.text:sub(1, at - 1))
    end
  end
end

local function last_row(rows)
  local n = -1
  for r in pairs(rows) do
    n = math.max(n, r)
  end
  return n
end

local KEYS = {}
for _, k in ipairs({ { "f", "Find file" }, { "n", "New file" }, { "t", "Terminal" }, { "s", "Last session" }, { "m", "Modules" }, { "q", "Quit" } }) do
  KEYS[#KEYS + 1] = { key = k[1], label = k[2] }
end
local function without(key)
  return vim.tbl_filter(function(k)
    return k.key ~= key
  end, KEYS)
end

local cwd = "/w/shop"
local git = start.parse_git(
  table.concat({
    "## main...origin/main [ahead 1]",
    " M app/Services/CartService.php",
    " M composer.json",
    "?? notes/",
  }, "\n"),
  cwd
)
check("git: the branch", git.branch == "main", git.branch)
check("git: one change per entry", git.count == 3, git.count)
check("git: the file's letter", git.files[cwd .. "/app/Services/CartService.php"] == "M")
check("git: an untracked folder", git.dirs[1] and git.dirs[1][2] == "U", vim.inspect(git.dirs))
check("git: no commits yet", start.parse_git("## No commits yet on dev", cwd).branch == "dev")
check("git: a rename keeps the new name", start.parse_git("R  a.txt -> b.txt", cwd).files[cwd .. "/b.txt"] == "R")

local recent = {}
for _, f in ipairs({
  { "CartService.php", "app/Services" },
  { "web.php", "routes" },
  { "Product.php", "app/Models" },
  { "cart.ts", "resources/js" },
  { "CartServiceTest.php", "tests/Unit" },
}) do
  recent[#recent + 1] = { path = cwd .. "/" .. f[2] .. "/" .. f[1], name = f[1], folder = f[2] }
end

-- Start: the drawing, row by row.
local s = { cwd = cwd, recent = recent, keys = KEYS, selected = 1, git = git }
local rows = screen(s, 42, 150)
local art = vim.split(leaf.full, "\n")
check("the leaf is 10 rows", #art == 10, #art)
check("and at most 40 columns", vim.iter(art):all(function(l)
  return vim.fn.strdisplaywidth(l) <= 40
end))
check(
  "the leaf is only block characters",
  not (leaf.full .. leaf.small):gsub("[ \n]", ""):gsub("[\226][\150][\128-\159]", ""):find("."),
  "every character must be U+2580..U+259F"
)
check("leaf from row 4, col 55", rows[4] and rows[4].col == 55 and rows[4].text == art[1], vim.inspect(rows[4]))
check("leaf to row 13", rows[13] and rows[13].text == art[10] and rows[14] == nil)
check("leaf colour", rows[4].chunks[1][2] == "NimbleStartLeaf")
check("name at row 16, cols 70-79", vim.deep_equal({ find(rows, "Nimble Vim") }, { 16, 70 }), find(rows, "Nimble Vim"))
check("name colour", rows[16].chunks[1][2] == "NimbleStartName")
check("project line at row 17", rows[17] and rows[17].text == "shop  main  3 files changed", rows[17] and rows[17].text)
check("the count in the changed colour", rows[17].chunks[5][2] == "Changed", vim.inspect(rows[17].chunks))
check("Recent files at row 20, col 42", vim.deep_equal({ find(rows, "Recent files") }, { 20, 42 }))
check("press a number ends at col 107", select(2, find(rows, "press a number")) + 13 == 107)
check("row 21 is blank", rows[21] == nil and rows[18] == nil and rows[19] == nil)
for i, f in ipairs(recent) do
  local r = 21 + i
  check(("recent %d on row %d"):format(i, r), rows[r] and rows[r].col == 40 and rows[r].text:find("^  " .. i .. "  " .. f.name .. "  " .. f.folder), rows[r] and rows[r].text)
  check(("recent %d is 70 columns"):format(i), vim.fn.strdisplaywidth(rows[r].text) == 70)
end
check("1 is selected", rows[22].sel and not rows[23].sel)
check("number colour", rows[22].chunks[2][2] == "NimbleKey")
check("selected name bright", rows[22].chunks[4][2] == "NimbleStartSelectName" and rows[23].chunks[4][2] == "NimbleStartText")
check("M at col 107", vim.deep_equal({ find(rows, "M  ") }, { 22, 107 }) and rows[22].chunks[8][2] == "Changed", vim.inspect({ find(rows, "M  ") }))
check("no mark on a clean file", not rows[23].text:find("M  $"))
local keys_text = " f  Find file     n  New file     t  Terminal     s  Last session     m  Modules     q  Quit"
check("key row at row 30, cols 29-120", rows[30] and rows[30].col == 29 and rows[30].text == keys_text, rows[30] and "[" .. rows[30].text .. "] " .. rows[30].col)
check("keycap colour", rows[30].chunks[1][2] == "NimbleStartKeycap" and rows[30].chunks[2][2] == "NimbleStartText")
check("rows 31-38 empty", vim.iter(vim.fn.range(31, 38)):all(function(r)
  return rows[r] == nil
end))
check(
  "footer at row 39, cols 58-91",
  rows[39] and rows[39].text == "0.0.1  ·  2 plugin updates waiting" and rows[39].col == 58,
  rows[39] and rows[39].text
)
check("nothing under the footer", last_row(rows) == 39)

-- StartEmpty: nothing opened here, not a git repository, no saved session.
local e = { cwd = cwd, recent = {}, keys = without("s"), selected = 1, git = { none = true, count = 0, files = {}, dirs = {} } }
rows = screen(e, 42, 150)
check("empty: leaf from row 6", rows[6] and rows[6].col == 55 and rows[6].text == art[1] and rows[5] == nil)
check("empty: name at row 18", find(rows, "Nimble Vim") == 18)
check("empty: not a git repository", rows[19] and rows[19].text == "shop  not a git repository", rows[19] and rows[19].text)
check(
  "empty: the message at rows 23-24, centred",
  vim.deep_equal({ find(rows, "Nothing opened in this folder yet.") }, { 23, 58 })
    and vim.deep_equal({ find(rows, "Press f to find a file, or n to start a new one.") }, { 24, 51 })
)
check("empty: f and n in the key colour", rows[24].chunks[2][2] == "NimbleKey" and rows[24].chunks[4][2] == "NimbleKey")
check("empty: key row at row 29, cols 39-110, no s", rows[29] and rows[29].col == 39 and not rows[29].text:find("session") and vim.fn.strdisplaywidth(rows[29].text) == 72, rows[29] and rows[29].text)
check("empty: footer at row 39", find(rows, "0.0.1") == 39)
local nofind = { cwd = cwd, recent = {}, keys = without("f"), selected = 1, git = e.git }
rows = screen(nofind, 42, 150)
check("empty without the finder: only n", find(rows, "Press n to start a new file.") == 24)

-- No update count until one is known, and none when nothing waits.
package.loaded["lazy.core.config"].options.checker.enabled = false
rows = screen(e, 42, 150)
check("unknown updates: the version alone", rows[39] and rows[39].text == "0.0.1", rows[39] and rows[39].text)
package.loaded["lazy.core.config"].options.checker.enabled = true

-- Selection moves the band and the bar.
s.selected = 3
rows = screen(s, 42, 150)
check("3 selected", rows[24].sel and not rows[22].sel)

-- Smaller screens: the small leaf, tighter gaps, the name alone; everything stays inside.
local small = vim.split(leaf.small, "\n")
local function fits(r, rows_n)
  return last_row(r) <= rows_n - 1 and find(r, "Quit") and find(r, "0.0.1") and find(r, "Nimble Vim")
end
local sizes = {
  { 100, 30, small[1] },
  { 80, 24, small[1] },
  { 80, 16, nil },
  { 50, 45, art[1] },
}
for _, size in ipairs(sizes) do
  local cols, n, first = size[1], size[2], size[3]
  rows = screen(s, n, cols)
  local name = ("%dx%d"):format(cols, n)
  check(name .. ": name, keys, footer fit", fits(rows, n), vim.inspect(rows))
  if first then
    check(name .. ": the leaf it fits", find(rows, vim.trim(first)) ~= nil)
  else
    check(name .. ": no leaf", find(rows, vim.trim(small[2])) == nil and find(rows, vim.trim(art[2])) == nil)
  end
  check(name .. ": every recent file", find(rows, "CartServiceTest.php") ~= nil)
end
rows = screen(s, 10, 80)
check("10 rows: fewer recent files, still the keys", find(rows, "Quit") and last_row(rows) <= 9, vim.inspect(rows))
rows = screen(s, 42, 60)
check("60 columns: the rows fit the width", vim.iter(pairs(rows)):all(function(_, l)
  return l.col + vim.fn.strdisplaywidth(l.text) <= 60
end))
check("60 columns: the keys stay", find(rows, "Quit") ~= nil)

-- A long name or folder is cut to the block.
local long = { cwd = cwd, recent = { { path = "/x", name = ("n"):rep(80), folder = ("d"):rep(80) } }, keys = KEYS, selected = 1, git = git }
rows = screen(long, 42, 150)
check("a long name is cut to 70 columns", vim.fn.strdisplaywidth(rows[22].text) == 70, rows[22].text)
