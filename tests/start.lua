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
local icons = require("nimblevim.ui.icons")
local function glyph(name)
  return icons.get(name).glyph
end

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
for _, k in ipairs({
  { "f", "Find file", "ui.search" },
  { "n", "New file", "ui.new_file" },
  { "t", "Terminal", "ui.terminal" },
  { "s", "Last session", "ui.recent" },
  { "m", "Modules", "ui.module" },
  { "q", "Quit", "ui.quit" },
}) do
  KEYS[#KEYS + 1] = { key = k[1], label = k[2], icon = k[3] }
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
check("git: the file's state", git.files[cwd .. "/app/Services/CartService.php"] == "modified")
check("git: an untracked folder", git.dirs[1] and git.dirs[1][2] == "untracked", vim.inspect(git.dirs))
check("git: no commits yet", start.parse_git("## No commits yet on dev", cwd).branch == "dev")
check("git: a rename keeps the new name", start.parse_git("R  a.txt -> b.txt", cwd).files[cwd .. "/b.txt"] == "renamed")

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
local branch = glyph("git.branch")
check("project line at row 17, col 60", rows[17] and rows[17].text == "shop  " .. branch .. " main  3 files changed" and rows[17].col == 60, rows[17] and rows[17].text)
check("the branch icon muted", rows[17].chunks[3][2] == "NimbleIconMuted", vim.inspect(rows[17].chunks))
check("the count in the changed colour", rows[17].chunks[6][2] == "Changed", vim.inspect(rows[17].chunks))
check("Recent files at row 20, col 47", vim.deep_equal({ find(rows, "Recent files") }, { 20, 47 }))
check("its icon at col 45, muted", vim.deep_equal({ find(rows, glyph("ui.recent") .. " Recent") }, { 20, 45 }) and rows[20].chunks[2][2] == "NimbleIconMuted")
check("press a number ends at col 107", select(2, find(rows, "press a number")) + 13 == 107)
check("row 21 is blank", rows[21] == nil and rows[18] == nil and rows[19] == nil)
for i, f in ipairs(recent) do
  local r = 21 + i
  local icon = icons.file(f.name)
  check(("recent %d on row %d"):format(i, r), rows[r] and rows[r].col == 40 and rows[r].text:find("^  " .. i .. "  " .. icon.glyph .. " " .. f.name .. "  " .. f.folder), rows[r] and rows[r].text)
  check(("recent %d: its file-type icon at col 45"):format(i), select(2, find({ rows[r] }, icon.glyph .. " " .. f.name)) == 45 and rows[r].chunks[4][2] == icon.hl)
  check(("recent %d is 70 columns"):format(i), vim.fn.strdisplaywidth(rows[r].text) == 70)
end
check("php and ts icons", rows[22].chunks[4][1] == glyph("file.php") .. " " and rows[25].chunks[4][1] == glyph("file.ts") .. " ")
check("1 is selected", rows[22].sel and not rows[23].sel)
check("number colour", rows[22].chunks[2][2] == "NimbleKey")
check("selected name bright", rows[22].chunks[5][2] == "NimbleStartSelectName" and rows[23].chunks[5][2] == "NimbleStartText")
local modified = icons.git("modified")
check(
  "the modified icon at col 107, no letter",
  vim.deep_equal({ find(rows, modified.glyph .. "  ") }, { 22, 107 }) and rows[22].chunks[9][2] == modified.hl and not rows[22].text:find("M  $"),
  vim.inspect({ find(rows, modified.glyph .. "  ") })
)
check("no mark on a clean file", not rows[23].text:find(modified.glyph, 1, true))
local function key(k, label, role)
  return " " .. k .. "  " .. glyph(role) .. " " .. label
end
local keys_text = table.concat({
  key("f", "Find file", "ui.search"),
  key("n", "New file", "ui.new_file"),
  key("t", "Terminal", "ui.terminal"),
  key("s", "Last session", "ui.recent"),
  key("m", "Modules", "ui.module"),
  key("q", "Quit", "ui.quit"),
}, "    ")
check("key row at row 30, cols 23-126", rows[30] and rows[30].col == 23 and rows[30].text == keys_text, rows[30] and "[" .. rows[30].text .. "] " .. rows[30].col)
check("keycap colour", rows[30].chunks[1][2] == "NimbleStartKeycap" and rows[30].chunks[2][2] == "NimbleStartText")
check("key icons muted, labels in text colour", rows[30].chunks[3][2] == "NimbleIconMuted" and rows[30].chunks[4][2] == "NimbleStartText")
check("rows 31-38 empty", vim.iter(vim.fn.range(31, 38)):all(function(r)
  return rows[r] == nil
end))
check(
  "footer at row 39, cols 57-92",
  rows[39] and rows[39].text == "0.0.1  ·  " .. glyph("mark.update") .. " 2 plugin updates waiting" and rows[39].col == 57,
  rows[39] and rows[39].text
)
check("the update icon blue", rows[39].chunks[2][2] == "NimbleIconBlue", vim.inspect(rows[39].chunks))
check("nothing under the footer", last_row(rows) == 39)

-- StartEmpty: nothing opened here, not a git repository, no saved session.
local e = { cwd = cwd, recent = {}, keys = without("s"), selected = 1, git = { none = true, count = 0, files = {}, dirs = {} } }
rows = screen(e, 42, 150)
check("empty: leaf from row 4, where the list puts it", rows[4] and rows[4].col == 55 and rows[4].text == art[1] and rows[3] == nil)
check("empty: name at row 16", find(rows, "Nimble Vim") == 16)
check("empty: not a git repository", rows[17] and rows[17].text == "shop  not a git repository", rows[17] and rows[17].text)
check(
  "empty: the message at rows 21-22, centred",
  vim.deep_equal({ find(rows, "Nothing opened in this folder yet.") }, { 21, 58 })
    and vim.deep_equal({ find(rows, "Press f to find a file, or n to start a new one.") }, { 22, 51 })
)
check("empty: f and n in the key colour", rows[22].chunks[2][2] == "NimbleKey" and rows[22].chunks[4][2] == "NimbleKey")
check("empty: key row at row 27, cols 34-115, no s", rows[27] and rows[27].col == 34 and not rows[27].text:find("session") and vim.fn.strdisplaywidth(rows[27].text) == 82, rows[27] and rows[27].text)
check("empty: footer at row 39", find(rows, "0.0.1") == 39)
local nofind = { cwd = cwd, recent = {}, keys = without("f"), selected = 1, git = e.git }
rows = screen(nofind, 42, 150)
check("empty without the finder: only n", find(rows, "Press n to start a new file.") == 22)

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
