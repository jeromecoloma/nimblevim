-- ui.dashboard, the start screen: this nvim starts on it (no file). Then a git folder with files
-- opened before: its rows and colours as drawn, the selection, 1-5 and Enter, the keys, an empty
-- folder, and the top bar and cursor coming back once it goes.
local t = require("e2e.helper")
local p = require("nimblevim.theme.palette")
local start = require("nimblevim.modules").get("ui.dashboard")
local icons = require("nimblevim.ui.icons")
local function glyph(name)
  return icons.get(name).glyph
end

t.check("lazy.nvim has nothing left to install", t.wait_lazy(300000))
t.wait(2000, function()
  return vim.o.showtabline == 0
end)
t.check("nvim with no file starts on the start screen", vim.bo.filetype == "nimblestart", vim.bo.filetype)
t.check("no top bar on it", vim.o.showtabline == 0, vim.o.showtabline)
t.check("no cursor on it", vim.o.guicursor:find("NimbleStartCursor", 1, true) ~= nil, vim.o.guicursor)
local guicursor = vim.o.guicursor
local panel = require("nimblevim.panel")
vim.cmd("Nimble")
t.check(
  "the panel over it hides the cursor by itself",
  vim.o.guicursor == guicursor:gsub(",n%-v:block%-NimbleStartCursor$", "") .. ",n-v:block-NimblePanelCursor",
  vim.o.guicursor
)
t.keys("q")
t.check(
  "closed, the start screen's cursor is as it was",
  not panel.is_open() and vim.bo.filetype == "nimblestart" and vim.o.guicursor == guicursor,
  vim.o.guicursor
)
vim.cmd("Nimble")
t.keys("<C-w>p")
t.check(
  "and so when focus leaves the panel for it",
  t.wait(1000, function()
    return not panel.is_open()
  end) and vim.bo.filetype == "nimblestart" and vim.o.guicursor == guicursor,
  vim.o.guicursor
)
local mark = require("nimblevim.ui.mark")
local HIDDEN = guicursor:gsub(",n%-v:block%-NimbleStartCursor$", "") .. ",n-v:block-NimbleMarkCursor"
local function lazy()
  -- lazy.nvim opens no window without a UI; this nvim is headless.
  local config = require("lazy.core.config")
  local headless = config.headless
  config.headless = function()
    return false
  end
  require("lazy").show()
  config.headless = headless
  return t.wait(5000, function()
    return vim.bo.filetype == "lazy" and vim.list_contains(mark.windows(), vim.api.nvim_get_current_win())
  end)
end
t.check(
  "lazy.nvim over it hides the cursor by itself",
  lazy() and vim.o.guicursor == HIDDEN,
  vim.o.guicursor
)
t.keys("q")
t.check(
  "closed, the start screen's cursor is as it was",
  t.wait(1000, function()
    return vim.bo.filetype == "nimblestart" and vim.o.guicursor == guicursor
  end),
  vim.o.guicursor
)
lazy()
t.keys("<C-w>p")
t.check(
  "and so when focus leaves it for the start screen",
  t.wait(1000, function()
    return vim.bo.filetype == "nimblestart" and vim.o.guicursor == guicursor
  end),
  vim.o.guicursor
)
t.keys("<C-w>p")
t.check(
  "and back on it, hidden again",
  t.wait(1000, function()
    return vim.bo.filetype == "lazy" and vim.o.guicursor == HIDDEN
  end),
  vim.o.guicursor
)
t.keys("q")
t.check(
  "closed again, as it was",
  t.wait(1000, function()
    return vim.bo.filetype == "nimblestart" and vim.o.guicursor == guicursor
  end),
  vim.o.guicursor
)
t.check("no line numbers or signs", not vim.wo.number and vim.wo.signcolumn == "no")

local function start_bufs()
  return vim.tbl_filter(function(b)
    return vim.api.nvim_buf_is_valid(b) and vim.bo[b].filetype == "nimblestart"
  end, vim.api.nvim_list_bufs())
end

-- A project in git: CartService.php changed, notes.txt new.
local root = vim.fs.joinpath(vim.fn.stdpath("cache"), "start")
vim.fn.delete(root, "rf")
local shop = root .. "/shop"
local files = {
  "app/Services/CartService.php",
  "routes/web.php",
  "README.md",
}
for _, f in ipairs(files) do
  vim.fn.mkdir(vim.fs.dirname(shop .. "/" .. f), "p")
  vim.fn.writefile({ "x" }, shop .. "/" .. f)
end
local function git(...)
  local res = vim.system(
    { "git", "-c", "user.name=t", "-c", "user.email=t@t", "-c", "init.defaultBranch=main", ... },
    { cwd = shop, text = true }
  ):wait()
  return res.code == 0
end
t.check("a git project", git("init", "-q") and git("add", ".") and git("commit", "-qm", "one"))
vim.fn.writefile({ "y" }, shop .. "/app/Services/CartService.php")
vim.fn.writefile({ "n" }, shop .. "/notes.txt")

vim.fn.chdir(shop)
local session = require("nimblevim.modules").get("editor.session")
vim.fn.delete(session.file())
vim.fn.delete(session.file(false))
-- Opened before, the newest last; and Neovim's list, as the last start read it.
vim.cmd("edit README.md | edit routes/web.php | edit app/Services/CartService.php")
vim.v.oldfiles = {
  shop .. "/app/Services/CartService.php",
  shop .. "/routes/web.php",
  root .. "/elsewhere.txt",
  shop .. "/.git/COMMIT_EDITMSG",
  shop .. "/gone.txt",
  shop .. "/README.md",
}
vim.o.columns, vim.o.lines = 150, 42
vim.cmd("NimbleStart")
local buf = vim.api.nvim_get_current_buf()
t.check(":NimbleStart on the start screen keeps it", vim.bo[buf].filetype == "nimblestart")
vim.cmd("enew")
t.check("leaving it wipes it", #start_bufs() == 0)
t.check("the top bar comes back", vim.o.showtabline ~= 0, vim.o.showtabline)
t.check("and the cursor", vim.o.guicursor == guicursor:gsub(",n%-v:block%-NimbleStartCursor$", ""), vim.o.guicursor)
vim.cmd("NimbleStart")
buf = vim.api.nvim_get_current_buf()
t.check(":NimbleStart shows it again", vim.bo[buf].filetype == "nimblestart" and vim.o.showtabline == 0)
t.check(
  "git status is read",
  t.wait(5000, function()
    local s = start.screen(buf)
    return s.git and s.git.branch
  end),
  vim.inspect(start.screen(buf))
)

local function text()
  return table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n")
end
local function row_of(s)
  for i, l in ipairs(vim.api.nvim_buf_get_lines(buf, 0, -1, false)) do
    if l:find(s, 1, true) then
      return i - 1, vim.fn.strdisplaywidth(l:sub(1, l:find(s, 1, true) - 1))
    end
  end
end
local screen = text()
local php, md = glyph("file.php"), glyph("file.markdown")
t.check("folder, branch and changes", screen:find("shop  " .. glyph("git.branch") .. " main  2 files changed", 1, true), screen)
t.check("recent 1", screen:find("1  " .. php .. " CartService.php  app/Services", 1, true), screen)
t.check("recent 2", screen:find("2  " .. php .. " web.php  routes", 1, true), screen)
t.check("recent 3 at the root has no folder", screen:find("3  " .. md .. " README.md   ", 1, true), screen)
t.check(
  "only readable files of this folder, not git's own",
  not screen:find("elsewhere", 1, true) and not screen:find("COMMIT", 1, true) and not screen:find("gone", 1, true),
  screen
)
t.check("Recent files and its hint", screen:find("Recent files", 1, true) and screen:find("press a number", 1, true))
t.check("the session key only with a saved session", not screen:find("Last session", 1, true), screen)
t.check("the version", screen:find(require("nimblevim").version, 1, true))
t.check("Recent files has its icon", screen:find(glyph("ui.recent") .. " Recent files", 1, true), screen)

-- Colours, cell by cell, as Start draws them (the window may be a row shorter than the drawing
-- while a status line shows).
local r = row_of("1  " .. php .. " CartService.php")
local function cell(row, col)
  return t.cell(row, col)
end
local bar = cell(r, 40)
t.check("leaf bar on the selected row", bar.char == "▎" and bar.fg == p.leaf and bar.bg == p.band, vim.inspect(bar))
local num = cell(r, 42)
t.check("number in the key colour", num.char == "1" and num.fg == p.type and num.bold and num.bg == p.band, vim.inspect(num))
local icon = cell(r, 45)
t.check("the php icon at col 45, purple on the band", icon.char == php and icon.fg == p.keyword and icon.bg == p.band, vim.inspect(icon))
local name = cell(r, 47)
t.check("selected name bright and bold", name.char == "C" and name.fg == p.fg_bright and name.bold, vim.inspect(name))
local folder = cell(r, 64)
t.check("folder muted", folder.char == "a" and folder.fg == p.muted and folder.bg == p.band, vim.inspect(folder))
local mark = cell(r, 107)
t.check("the modified icon in amber at col 107, no letter", mark.char == glyph("git.modified") and mark.fg == p.number and mark.bg == p.band, vim.inspect(mark))
t.check("the band stops at the block", cell(r, 109).bg == p.band and cell(r, 110).bg == p.bg and cell(r, 39).bg == p.bg)
local other = cell(r + 1, 47)
t.check("other rows plain", other.char == "w" and other.fg == p.fg and other.bg == p.bg and not other.bold, vim.inspect(other))
local kr, kc = row_of(" f  " .. glyph("ui.search") .. " Find file")
local cap = cell(kr, kc + 1)
t.check("keycap", cap.char == "f" and cap.fg == p.type and cap.bg == p.selection and cap.bold, vim.inspect(cap))
local find = cell(kr, kc + 4)
t.check("its icon muted, after a space", find.char == glyph("ui.search") and find.fg == p.muted and find.bg == p.bg, vim.inspect(find))
t.check("key row without s from col 34", kc == 34, kc)
local lr, lc = row_of("Nimble Vim")
local title = cell(lr, lc)
t.check("the name bright and bold, at col 70", lc == 70 and title.fg == p.fg_bright and title.bold, vim.inspect(title))
local leaf = cell(lr - 9, 75)
t.check("the leaf in leaf green", leaf.fg == p.leaf, vim.inspect(leaf))
local count = cell(row_of("2 files changed"))
t.check("the count in the changed colour", count.fg == p.number, vim.inspect(count))

-- Selection: j and k move it, Enter opens it.
t.keys("j")
t.check("j selects 2", start.screen(buf).selected == 2 and cell(r + 1, 40).char == "▎" and cell(r, 40).char == " ")
t.check("the cursor follows", vim.api.nvim_win_get_cursor(0)[1] == r + 2)
t.keys("jjjj")
t.check("not past the last", start.screen(buf).selected == 3)
t.keys("k")
t.check("k goes back", start.screen(buf).selected == 2)
t.keys("<CR>")
t.check("Enter opens the selected file", vim.fn.expand("%:t") == "web.php", vim.fn.expand("%:t"))
t.check("the start screen is gone", #start_bufs() == 0)
t.check("the top bar is back", vim.o.showtabline ~= 0)

vim.cmd("NimbleStart")
buf = vim.api.nvim_get_current_buf()
t.keys("3")
t.check("3 opens the third file", vim.fn.expand("%:t") == "README.md", vim.fn.expand("%:t"))

-- Files opened within one second (Neovim's own list keeps times to the second): newest first.
vim.cmd("edit app/Services/CartService.php | edit routes/web.php | edit README.md")
vim.cmd("NimbleStart")
buf = vim.api.nvim_get_current_buf()
local order = {}
for _, l in ipairs(vim.api.nvim_buf_get_lines(buf, 0, -1, false)) do
  local n, name = l:match("^%s*([1-5])  %S+ (%S+)")
  if n then
    order[#order + 1] = name
  end
end
t.check(
  "files opened in one go: newest first",
  vim.deep_equal(order, { "README.md", "web.php", "CartService.php" }),
  vim.inspect(order)
)
t.keys("<leader>h")
local recent_prompt
t.wait(5000, function()
  recent_prompt = vim.iter(vim.api.nvim_list_bufs()):find(function(b)
    return vim.api.nvim_buf_is_valid(b) and vim.bo[b].filetype == "TelescopePrompt"
  end)
  return recent_prompt
end)
local listed = {}
if recent_prompt then
  local picker = require("telescope.actions.state").get_current_picker(recent_prompt)
  for i = 1, 3 do
    local entry = picker.finder.results[i]
    listed[i] = entry and vim.fs.basename(entry.value)
  end
  t.check("space h is Recent files", picker.prompt_title == "Recent files", picker.prompt_title)
  require("telescope.actions").close(recent_prompt)
end
t.check("space h lists them newest first too", vim.deep_equal(listed, { "README.md", "web.php", "CartService.php" }), vim.inspect(listed))

-- A smaller screen lays it out again.
vim.cmd("NimbleStart")
buf = vim.api.nvim_get_current_buf()
vim.o.lines = 19
t.check(
  "resized: laid out again, the leaf gone",
  t.wait(2000, function()
    return vim.api.nvim_buf_line_count(buf) == vim.api.nvim_win_get_height(0)
  end) and text():find("Quit", 1, true) and not text():find("▟", 1, true),
  text()
)
vim.o.lines = 42
t.wait(2000, function()
  return vim.api.nvim_buf_line_count(buf) == vim.api.nvim_win_get_height(0)
end)

-- t opens a terminal.
t.keys("t")
local term = t.wait(5000, function()
  return vim.iter(vim.api.nvim_list_wins()):any(function(w)
    return vim.bo[vim.api.nvim_win_get_buf(w)].buftype == "terminal"
  end)
end)
t.check("t opens the terminal", term)
local shell = require("nimblevim.util.terminal").buf()
require("nimblevim.util.terminal").hide()
vim.fn.jobstop(vim.b[shell].terminal_job_id)
t.wait(1000, function()
  return vim.bo.filetype == "nimblestart"
end)

-- An empty folder, not in git.
local empty = root .. "/empty"
vim.fn.mkdir(empty, "p")
vim.fn.chdir(empty)
vim.cmd("enew")
vim.cmd("NimbleStart")
buf = vim.api.nvim_get_current_buf()
screen = text()
t.check("empty: not a git repository", screen:find("empty  not a git repository", 1, true), screen)
t.check("empty: the message", screen:find("Nothing opened in this folder yet.", 1, true), screen)
t.check("empty: the hint", screen:find("Press f to find a file, or n to start a new one.", 1, true), screen)
local hr, hc = row_of("Press f")
local f = cell(hr, hc + 6)
t.check("empty: f in the key colour", f.char == "f" and f.fg == p.type and f.bold, vim.inspect(f))
local before = vim.v.errmsg
t.keys("s")
t.check("empty: s does nothing", vim.bo.filetype == "nimblestart" and vim.v.errmsg == before)
t.keys("n")
t.check("n starts a new file", vim.bo.filetype == "" and vim.bo.buftype == "" and #start_bufs() == 0, vim.bo.filetype)
vim.cmd("stopinsert")

-- With a saved session it offers it.
vim.fn.chdir(shop)
vim.fn.mkdir(vim.fs.dirname(session.file()), "p")
vim.fn.writefile({ "" }, session.file())
vim.cmd("NimbleStart")
buf = vim.api.nvim_get_current_buf()
t.check("a saved session: s Last session", text():find(" s  " .. glyph("ui.recent") .. " Last session", 1, true), text())

-- f over it at 120 x 34, where the key row is wider than the finder: the rows the finder covers
-- are left out, so nothing of them shows beside it; closed, they come back.
vim.o.columns, vim.o.lines = 120, 34
t.wait(2000, function()
  return vim.api.nvim_buf_line_count(buf) == vim.api.nvim_win_get_height(0)
end)
-- The finder's frame: the float with a border in the frame's colours, border included.
local function finder_frame()
  for _, w in ipairs(vim.api.nvim_list_wins()) do
    local c = vim.api.nvim_win_get_config(w)
    if c.relative ~= "" and c.border and c.border ~= "none" and vim.wo[w].winhighlight:find("NormalFloat:NimbleFrame", 1, true) then
      local pos = vim.api.nvim_win_get_position(w)
      return { row = pos[1], col = pos[2], width = c.width + 2, height = c.height + 2 }
    end
  end
end
local function prompt_buf()
  return vim.iter(vim.api.nvim_list_bufs()):find(function(b)
    return vim.api.nvim_buf_is_valid(b) and vim.bo[b].filetype == "TelescopePrompt"
  end)
end
local kr_wide = row_of("Quit")
t.keys("f")
t.check("f opens the finder", t.wait(5000, function()
  return prompt_buf() and finder_frame()
end))
local o = finder_frame()
local top = vim.api.nvim_win_get_position(vim.fn.bufwinid(buf))[1]
t.check("the key row is under the finder", kr_wide + top >= o.row and kr_wide + top < o.row + o.height, kr_wide)
local function rows_under()
  local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
  local shown = {}
  for row = o.row, o.row + o.height - 1 do
    local l = lines[row - top + 1]
    if l and l:find("%S") then
      shown[#shown + 1] = row .. ": " .. l
    end
  end
  return shown
end
t.check(
  "nothing of the start screen on the rows the finder covers",
  t.wait(2000, function()
    return #rows_under() == 0
  end),
  table.concat(rows_under(), "\n")
)
local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
t.check(
  "the leaf above it and the version below stay",
  table.concat(vim.list_slice(lines, 1, o.row - top), ""):find("%S")
    and table.concat(vim.list_slice(lines, o.row + o.height - top + 1), ""):find(require("nimblevim").version, 1, true),
  text()
)
require("telescope.actions").close(prompt_buf())
t.check(
  "closed, the rows come back",
  t.wait(2000, function()
    return not finder_frame() and row_of("Quit") == kr_wide
  end),
  text()
)
vim.o.columns, vim.o.lines = 150, 42
vim.fn.delete(session.file())
vim.cmd("enew")

t.done()
