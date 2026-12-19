local t = require("e2e.helper")
local p = require("nimblevim.theme.palette")
local icons = require("nimblevim.ui.icons")
local function glyph(name)
  return icons.get(name).glyph
end

local ok, pending = t.wait_lazy()
t.check("plugins installed", ok, pending)

local project = vim.fn.stdpath("cache") .. "/tree-test"
vim.fn.delete(project, "rf")
for path, lines in pairs({
  ["src/alpha.lua"] = { "return 1" },
  ["README.md"] = { "# Project" },
  [".env"] = { "KEY=1" },
  ["docs/guide.md"] = { "# Guide" },
}) do
  vim.fn.mkdir(vim.fs.dirname(project .. "/" .. path), "p")
  vim.fn.writefile(lines, project .. "/" .. path)
end
-- A repository on main: README.md changed since the commit, .env never added.
local function git(...)
  return vim.system({ "git", "-c", "user.name=t", "-c", "user.email=t@t", ... }, { cwd = project }):wait()
end
git("init", "-q", "-b", "main")
vim.fn.mkdir(project .. "/empty", "p")
git("add", "src/alpha.lua", "README.md", "docs/guide.md")
git("commit", "-q", "-m", "start")
vim.fn.writefile({ "# Project", "more" }, project .. "/README.md")
vim.cmd.cd(vim.fn.fnameescape(project))
local file = t.edit(project .. "/src/alpha.lua")

local function tree_win()
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if vim.bo[vim.api.nvim_win_get_buf(win)].filetype == "neo-tree" then
      return win
    end
  end
end

local function tree_text()
  local win = tree_win()
  return win and table.concat(vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(win), 0, -1, false), "\n") or ""
end

for _, key in ipairs({ "<leader>e", ",e" }) do
  vim.api.nvim_set_current_win(vim.fn.bufwinid(file))
  t.keys(key)
  t.check(
    key .. " opens the tree",
    t.wait(5000, function()
      return tree_win() ~= nil and tree_text():find("alpha.lua", 1, true) ~= nil
    end),
    tree_text()
  )
  local win = tree_win()
  t.check(
    key .. " reveals the current file",
    t.wait(3000, function()
      local line =
        vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(win), vim.api.nvim_win_get_cursor(win)[1] - 1, -1, false)[1]
      return line:find("alpha.lua", 1, true) ~= nil
    end)
  )
  local text = tree_text()
  t.check("dotfiles are shown", text:find(".env", 1, true) ~= nil, text)
  t.check(".git is hidden", text:find(".git", 1, true) == nil, text)
  vim.api.nvim_set_current_win(vim.fn.bufwinid(file))
  t.keys(key)
  t.check(
    key .. " closes the tree again",
    t.wait(3000, function()
      return tree_win() == nil
    end)
  )
end

-- The drawn look: a header row with the open folder icon, the folder and its branch, chevrons and
-- folder icons on folders, file-type icons, the leaf bar on the file in the editor, git state as an
-- icon on the right, blank rows, and the key row while the tree has focus.
vim.api.nvim_set_current_win(vim.fn.bufwinid(file))
t.keys("<leader>e")
local function line_of(name)
  local win = tree_win()
  for i, line in ipairs(win and vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(win), 0, -1, false) or {}) do
    if line:find(name, 1, true) then
      return i, line
    end
  end
end
local modified = glyph("git.modified")
t.check(
  "git icons show on the right",
  t.wait(10000, function()
    return vim.endswith(select(2, line_of("README.md")) or "", modified)
  end),
  tree_text()
)
local win = tree_win()
local tbuf = vim.api.nvim_win_get_buf(win)
local lines = vim.api.nvim_buf_get_lines(tbuf, 0, -1, false)
t.check(
  "39 columns, and the separator makes 40",
  vim.api.nvim_win_get_width(win) == 39,
  vim.api.nvim_win_get_width(win)
)
t.check("a blank row above the header", vim.wo[win].winbar == " ")
t.check(
  "the header has the open folder, the folder, and the branch with its icon",
  lines[1]:match("^   " .. glyph("folder.open") .. " tree%-test +" .. glyph("git.branch") .. " main$") ~= nil,
  lines[1]
)
local function icon_at(lnum, col, name, what)
  local c = t.text_cell(win, lnum, col)
  local role = icons.get(name)
  t.check(what, c.char == role.glyph and c.fg == t.hex(role.hl), vim.inspect(c))
end
icon_at(1, 3, "folder.open", "the header's folder icon is bright")
t.check("the folder name is bright and bold", t.text_cell(win, 1, 5).fg == p.fg_bright and t.text_cell(win, 1, 5).bold)
icon_at(1, 31, "git.branch", "the branch icon is muted")
t.check("the branch is muted", t.text_cell(win, 1, 33).fg == p.muted, vim.inspect(t.text_cell(win, 1, 33)))
local src, src_line = line_of(" src")
t.check(
  "an open folder has the open chevron and the open folder icon",
  src_line == "   " .. glyph("chevron.open") .. " " .. glyph("folder.open") .. " src",
  src_line
)
icon_at(src, 3, "chevron.open", "the chevron is muted")
icon_at(src, 5, "folder.open", "the open folder icon is bright")
t.check("and the name in the folder colour", t.text_cell(win, src, 7).fg == p.func, vim.inspect(t.text_cell(win, src, 7)))
local docs, docs_line = line_of(" docs")
t.check(
  "a closed folder has the closed chevron and the closed folder icon",
  docs_line == "   " .. glyph("chevron.closed") .. " " .. glyph("folder.closed") .. " docs",
  docs_line
)
icon_at(docs, 5, "folder.closed", "the closed folder icon is muted")
local here, here_line = line_of("alpha.lua")
t.check(
  "a file has its type icon, under its folder's icon column",
  here_line == "▎      " .. glyph("file.lua") .. " alpha.lua",
  here_line
)
local bar = t.text_cell(win, here, 0)
t.check("the file in the editor has the leaf bar", bar.char == "▎" and bar.fg == p.leaf, vim.inspect(bar))
icon_at(here, 7, "file.lua", "the Lua icon in its type colour")
local name = t.text_cell(win, here, 9)
t.check("and its name is bright and bold", name.fg == p.fg_bright and name.bold, vim.inspect(name))
local readme, readme_line = line_of("README.md")
t.check(
  "root files sit under the folders, the git state an icon only",
  readme_line:match("^     " .. glyph("file.markdown") .. " README%.md +" .. modified .. "$") ~= nil,
  readme_line
)
icon_at(readme, 36, "git.modified", "a changed file has the modified icon")
local env, env_line = line_of(".env")
t.check(
  "a new file has the untracked icon",
  vim.endswith(env_line, glyph("git.untracked")) and env_line:find(glyph("file.env"), 1, true) ~= nil,
  env_line
)
icon_at(env, 36, "git.untracked", "in the untracked colour")
t.check(
  "no git letters",
  vim.iter(lines):all(function(line)
    return not line:match(" [MAUDR!]$")
  end),
  table.concat(lines, "\n")
)
local gaps = {}
for _, m in
  ipairs(vim.api.nvim_buf_get_extmarks(tbuf, require("nimblevim.ui.plugin_list").ns, 0, -1, { details = true }))
do
  if m[4].virt_lines then
    gaps[#gaps + 1] = m[2] + 1
  end
end
local first_file = math.min(env, readme)
t.check(
  "blank rows under the header and between folders and files",
  vim.deep_equal(gaps, { 1, first_file - 1 }),
  vim.inspect({ gaps = gaps, first_file = first_file })
)
vim.api.nvim_set_current_win(win)
vim.api.nvim_win_set_cursor(win, { (line_of(" empty")), 0 })
t.keys("<CR>")
t.check(
  "an opened folder with nothing in it has the empty folder icon",
  t.wait(3000, function()
    return (select(2, line_of(" empty")) or ""):find(glyph("folder.empty") .. " empty", 1, true) ~= nil
  end),
  select(2, line_of(" empty"))
)
icon_at((line_of(" empty")), 5, "folder.empty", "muted")
local sidebar = require("nimblevim.ui.sidebar")
vim.api.nvim_set_current_win(win)
t.check(
  "the key row shows while the tree has focus",
  t.wait(2000, function()
    return sidebar.current() == "tree"
  end),
  sidebar.current()
)
local keyrow = sidebar.text() or ""
t.check(
  "with the drawn keys",
  keyrow:match("^   File tree    enter open    a add    r rename    d delete +%? all keys   $") ~= nil,
  keyrow
)
vim.api.nvim_set_current_win(vim.fn.bufwinid(file))
t.check(
  "and goes when it has not",
  t.wait(2000, function()
    return sidebar.current() ~= "tree"
  end),
  sidebar.current()
)

-- The cursor row's band runs on over the separator, the 40th column, right up to the editor, as
-- drawn. The file shown in the editor keeps its leaf bar and no band while the cursor is elsewhere.
local edge = require("nimblevim.ui.band_edge")
local function screen_row(lnum)
  return vim.fn.screenpos(win, lnum, 1).row - 1
end
-- The cell over the separator at row as drawn, or nil. Read from the cell window, not t.cell():
-- headless, the file's scrollbar float (no track, it shows what is under it) can land on this
-- column, and t.cell() reads the highest float.
local function edge_at(row)
  local cell = edge.cell(win)
  if not cell or vim.api.nvim_win_get_position(cell)[1] ~= row or vim.api.nvim_win_get_position(cell)[2] ~= 39 then
    return nil
  end
  local hl = vim.wo[cell].winhighlight:match("^Normal:([^,]+)")
  return { char = vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(cell), 0, 1, false)[1], bg = t.hex(hl, "bg") }
end
local function edge_on(lnum)
  local cell = edge_at(screen_row(lnum))
  return cell ~= nil and vim.trim(cell.char) == "" and cell.bg == p.selection and t.text_cell(win, lnum, 38).bg == p.selection
end
vim.api.nvim_set_current_win(win)
vim.api.nvim_win_set_cursor(win, { readme, 0 })
t.check(
  "the band runs over the separator on the cursor row",
  t.wait(2000, function()
    vim.cmd.redraw()
    return edge_on(readme)
  end),
  vim.inspect(edge_at(screen_row(readme)))
)
local here_row = line_of("alpha.lua")
t.check("not on other rows", edge_at(screen_row(here_row)) == nil)
t.check(
  "the file in the editor keeps its leaf bar and no band",
  t.text_cell(win, here_row, 0).char == "▎" and t.text_cell(win, here_row, 1).bg == p.bg_deep,
  vim.inspect(t.text_cell(win, here_row, 1))
)
t.keys("k")
t.check(
  "it follows the cursor",
  t.wait(2000, function()
    vim.cmd.redraw()
    return edge_on(readme - 1) and edge_at(screen_row(readme)) == nil
  end),
  vim.inspect(edge_at(screen_row(readme - 1)))
)
vim.api.nvim_set_current_win(vim.fn.bufwinid(file))
vim.cmd.redraw()
t.check("and stays with the focus in the editor", edge_on(readme - 1))
t.check("it is no window to go to", vim.api.nvim_win_get_config(edge.cell(win)).focusable == false)
vim.cmd.tabnew()
vim.cmd.redraw()
t.check(
  "not in another tab page",
  t.wait(2000, function()
    return edge.cell(win) == nil
  end)
)
vim.cmd.tabclose()
t.check(
  "back again",
  t.wait(2000, function()
    vim.cmd.redraw()
    return edge_on(readme - 1)
  end)
)
local cell = edge.cell(win)
t.keys("<leader>e")
t.wait(3000, function()
  return tree_win() == nil
end)
t.check(
  "it goes with the tree",
  t.wait(2000, function()
    return not vim.api.nvim_win_is_valid(cell)
  end)
)

-- Enter opens a file in a window picked by its letter (F, J, D... from the left) when more than one
-- window could take it, and straight away when only one can.
local function floats()
  return vim.tbl_filter(function(w)
    return vim.wo[w].winhighlight:find("NimbleWindowPick", 1, true) ~= nil
  end, vim.api.nvim_tabpage_list_wins(0))
end
local function name_in(w)
  return vim.fn.fnamemodify(vim.api.nvim_buf_get_name(vim.api.nvim_win_get_buf(w)), ":t")
end
local function enter_on(name, keys)
  if not tree_win() then
    t.keys("<leader>e")
    t.wait(5000, function()
      return tree_win() ~= nil and tree_text():find(name, 1, true) ~= nil
    end)
  end
  local win = tree_win()
  vim.api.nvim_set_current_win(win)
  local rows = vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(win), 0, -1, false)
  for i, line in ipairs(rows) do
    if line:find(name, 1, true) then
      vim.api.nvim_win_set_cursor(win, { i, 0 })
    end
  end
  t.keys("<CR>" .. (keys or ""))
end

vim.cmd("silent! only")
local left = vim.api.nvim_get_current_win()
t.keys("<leader>e")
t.wait(5000, function()
  return tree_win() ~= nil and tree_text():find("README.md", 1, true) ~= nil
end)
enter_on("README.md")
t.check("with one file window, Enter opens there", name_in(left) == "README.md", name_in(left))
t.check("without asking", #floats() == 0, #floats())
t.check(
  "the tree closes once the file is open",
  t.wait(10000, function()
    return tree_win() == nil
  end)
)
t.check("and the file has the cursor", vim.api.nvim_get_current_win() == left)

-- A refresh of the tree (on a git or file event) still running when a file opens draws the tree
-- when it ends: the tree stays closed.
t.keys("<leader>e")
t.wait(5000, function()
  return tree_win() ~= nil and tree_text():find("alpha.lua", 1, true) ~= nil
end)
require("neo-tree.sources.manager").refresh("filesystem")
require("neo-tree.sources.manager").refresh("filesystem")
enter_on("alpha.lua")
t.check(
  "the tree closes with a refresh running",
  t.wait(10000, function()
    return tree_win() == nil
  end)
)
t.check(
  "and the refresh does not open it again",
  not t.wait(1000, function()
    return tree_win() ~= nil
  end)
)
t.check("the file keeps the cursor", name_in(vim.api.nvim_get_current_win()) == "alpha.lua")

vim.api.nvim_set_current_win(left)
vim.cmd.edit(vim.fn.fnameescape(project .. "/src/alpha.lua"))
vim.cmd("rightbelow vsplit")
local right = vim.api.nvim_get_current_win()
vim.cmd.edit(vim.fn.fnameescape(project .. "/.env"))
local getcharstr, letters = vim.fn.getcharstr, nil
vim.fn.getcharstr = function()
  letters = {}
  for _, w in ipairs(floats()) do
    local over = vim.api.nvim_win_get_config(w).win
    letters[vim.trim(vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(w), 0, 1, false)[1])] = over
  end
  return "J"
end
enter_on("README.md")
vim.fn.getcharstr = getcharstr
t.check(
  "each file window shows its letter, from the left",
  vim.deep_equal(letters, { F = left, J = right }),
  vim.inspect(letters)
)
t.check("with two, J picks the second window", name_in(right) == "README.md", name_in(right))
t.check("the first keeps its file", name_in(left) == "alpha.lua", name_in(left))
t.check("the picked window has the cursor", vim.api.nvim_get_current_win() == right)
t.check("the letters are gone", #floats() == 0, #floats())
t.check(
  "the tree closes after a picked window too",
  t.wait(10000, function()
    return tree_win() == nil
  end)
)
enter_on(".env", "f")
t.check("f, in lower case, picks the first", name_in(left) == ".env", name_in(left))
t.wait(10000, function()
  return tree_win() == nil
end)
enter_on("README.md", "<Esc>")
t.check("Esc opens nothing", name_in(left) == ".env" and name_in(right) == "README.md")
t.check("and leaves no letters", #floats() == 0, #floats())
vim.wait(300)
t.check("a cancelled pick leaves the tree open", tree_win() ~= nil)

-- a: the add-a-file input under the cursor's row over a faded editor, starting with the folder the
-- file goes in, its title icon and its key row inside, the folder marked in the tree while it is open.
local function input_win()
  for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if vim.bo[vim.api.nvim_win_get_buf(w)].filetype == "nimbleinput" then
      return w
    end
  end
end
local function frame_win()
  for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if vim.bo[vim.api.nvim_win_get_buf(w)].filetype == "nimbleinputframe" then
      return w
    end
  end
end
local function on_row(name)
  local w = tree_win()
  vim.api.nvim_set_current_win(w)
  for i, line in ipairs(vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(w), 0, -1, false)) do
    if line:find(name, 1, true) then
      vim.api.nvim_win_set_cursor(w, { i, 0 })
      return i
    end
  end
end
local function target_marks()
  local marks = vim.api.nvim_buf_get_extmarks(
    vim.api.nvim_win_get_buf(tree_win()),
    require("nimblevim.ui.plugin_list").ns,
    0,
    -1,
    { details = true }
  )
  return #vim.tbl_filter(function(m)
    return (m[4].hl_group or ""):find("^NimbleTreeTarget") ~= nil
  end, marks)
end

local src_row = on_row(" src")
local tw = tree_win()
local screen_row = vim.fn.screenpos(tw, src_row, 1).row - 1
t.keys("a")
t.check("a opens the input", t.wait(2000, input_win))
local iw = input_win()
t.check(
  "it starts with the folder",
  vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(iw), 0, -1, false)[1] == "src/",
  vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(iw), 0, -1, false)[1]
)
local fw = frame_win()
local cfg = vim.api.nvim_win_get_config(fw)
local left = vim.fn.getwininfo(tw)[1].wincol - 1
t.check("right under the row", cfg.row == screen_row + 1, ("%d vs %d"):format(cfg.row, screen_row + 1))
t.check("4 cells in from the tree's edge, 56 wide", cfg.col == left + 4 and cfg.width + 2 == 56, vim.inspect(cfg))
local frame_text = vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(fw), 0, -1, false)
t.check(
  "titled Add file, after the new file icon",
  vim.trim(frame_text[1]) == glyph("ui.new_file") .. " Add file",
  vim.inspect(frame_text)
)
t.check("with the folder hint", vim.trim(frame_text[5] or "") == "End with / to add a folder", vim.inspect(frame_text))
t.check(
  "a blank row under it, then the rule and the keys",
  #frame_text == 8 and vim.trim(frame_text[6]) == "" and frame_text[7]:gsub("─", "") == "",
  vim.inspect(frame_text)
)
t.check(
  "with the drawn keys",
  frame_text[8]:match("^  enter add    Ctrl%-w delete a word +esc cancel  $") ~= nil,
  frame_text[8]
)
local dims = vim.tbl_filter(function(w)
  return vim.wo[w].winhighlight:find("NimbleBackdrop", 1, true) ~= nil
end, vim.api.nvim_tabpage_list_wins(0))
t.check("the editor behind fades", #dims == 1, #dims)
local c = t.cell(cfg.row + 1, cfg.col + 3)
t.check("the title icon muted", c.char == glyph("ui.new_file") and c.fg == t.hex("NimbleIconMuted"), vim.inspect(c))
c = t.cell(cfg.row + 1, cfg.col + 5)
t.check("the title bold and bright", c.char == "A" and c.fg == p.fg_bright and c.bold, vim.inspect(c))
c = t.cell(cfg.row + 3, cfg.col + 5)
t.check("the field text 2 cells into the field", c.char == "s" and c.bg == t.hex("NimbleField", "bg"), vim.inspect(c))
c = t.cell(cfg.row + 5, cfg.col + 3)
t.check("the hint muted", c.char == "E" and c.fg == p.muted, vim.inspect(c))
t.check("no key row at the bottom", sidebar.current() ~= "input", sidebar.current())
t.check("the folder is marked", target_marks() == 1, target_marks())
-- t.cell() does not count the tree's blank virtual rows: read the buffer cell.
c = t.text_cell(tw, src_row, 7)
t.check(
  "its name bold, with no band on its row",
  c.char == "s" and c.bold and c.fg == p.func and c.bg ~= p.selection and c.bg ~= p.band,
  vim.inspect(c)
)
t.check("in place of the cursor row", not vim.wo[tw].cursorline)
-- The tree's key row stays, faded with the rest behind the input: above the backdrop, in the
-- colours the backdrop gives what is under it.
local function blended(fg)
  local base = t.hex("NimbleBackdrop", "bg")
  local out = {}
  for i = 2, 6, 2 do
    local x, y = tonumber(fg:sub(i, i + 1), 16), tonumber(base:sub(i, i + 1), 16)
    out[#out + 1] = ("%02x"):format(math.floor((x * 20 + y * 80) / 100))
  end
  return "#" .. table.concat(out)
end
t.check("the tree's key row stays", sidebar.current() == "tree" and sidebar.text():find("File tree", 1, true) ~= nil)
t.check(
  "over the input's backdrop",
  t.wait(2000, function()
    return vim.api.nvim_win_get_config(sidebar.win()).zindex > vim.api.nvim_win_get_config(dims[1]).zindex
  end),
  vim.api.nvim_win_get_config(sidebar.win()).zindex
)
c = t.cell(vim.o.lines - 1, 3)
t.check(
  "faded as the backdrop fades",
  c.char == "F" and c.fg == blended(t.hex("NimbleKeyTitle")) and c.bg == blended(t.hex("NimbleKeyRow", "bg")),
  vim.inspect({ c, blended(t.hex("NimbleKeyTitle")) })
)
-- Typed keys run before the pending startinsert in a test: A stands in for it.
t.keys("Abeta.lua<CR>")
t.check(
  "enter adds the file",
  t.wait(3000, function()
    return vim.fn.filereadable(project .. "/src/beta.lua") == 1
  end)
)
t.check(
  "the tree shows it",
  t.wait(3000, function()
    return tree_text():find("beta.lua", 1, true) ~= nil
  end),
  tree_text()
)
t.check("the input is gone", input_win() == nil and frame_win() == nil)
t.check("the mark too", target_marks() == 0 and vim.wo[tw].cursorline, target_marks())
t.check(
  "the tree's key row is back",
  t.wait(2000, function()
    return vim.api.nvim_get_current_win() == tree_win() and sidebar.current() == "tree"
  end),
  sidebar.current()
)
t.check(
  "in its own colours, under windows over the editor",
  t.wait(2000, function()
    c = t.cell(vim.o.lines - 1, 3)
    return c.char == "F"
      and c.fg == t.hex("NimbleKeyTitle")
      and vim.api.nvim_win_get_config(sidebar.win()).zindex == sidebar.zindex
  end),
  vim.inspect(c)
)

on_row("alpha.lua")
t.keys("a")
t.check("on a file, the input starts with its folder", t.wait(2000, input_win))
local field = vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(input_win()), 0, -1, false)[1]
t.check("its folder", field == "src/", field)
t.keys("Adocs/<CR>")
t.check(
  "a name ending in / adds a folder",
  t.wait(3000, function()
    return vim.fn.isdirectory(project .. "/src/docs") == 1
  end)
)

t.wait(2000, function()
  return vim.api.nvim_get_current_win() == tree_win()
end)
on_row("alpha.lua")
t.keys("a")
t.wait(2000, input_win)
t.keys("Agamma.lua<Esc>")
t.check(
  "esc cancels",
  t.wait(2000, function()
    return input_win() == nil and frame_win() == nil
  end)
)
vim.wait(300)
t.check("and adds nothing", vim.fn.filereadable(project .. "/src/gamma.lua") == 0)
t.check("back in the tree", vim.api.nvim_get_current_win() == tree_win())

-- Beside the focused tree the file's window looks as drawn: its band and leaf number, its last
-- crumb plain in the path row and its indent guide. The tree hides the terminal cursor, and the
-- name on its cursor row is bright.
local block = project .. "/src/block.lua"
vim.fn.writefile({ "local function f()", "  local a = 1", "  return a", "end", "return f" }, block)
vim.cmd("Neotree close")
vim.cmd("only")
local bbuf = t.edit(block)
local fw = vim.api.nvim_get_current_win()
vim.api.nvim_win_set_cursor(fw, { 3, 2 })
t.keys("<leader>e")
t.check(
  "the tree opens with focus",
  t.wait(5000, function()
    return tree_win() ~= nil and vim.api.nvim_get_current_win() == tree_win()
  end)
)
t.check(
  "the terminal cursor is hidden while the tree has focus",
  t.wait(2000, function()
    return vim.o.guicursor:find("n-v:block-NimbleCursorHidden", 1, true) ~= nil
  end),
  vim.o.guicursor
)
local guicursor = vim.o.guicursor
vim.cmd("Nimble")
t.check(
  "the panel opened from the tree hides the cursor by itself",
  t.wait(2000, function()
    return vim.o.guicursor:find("NimbleCursorHidden", 1, true) == nil
      and vim.endswith(vim.o.guicursor, ",n-v:block-NimblePanelCursor")
  end),
  vim.o.guicursor
)
t.keys("q")
t.check(
  "and closed, the tree's cursor is as it was",
  t.wait(2000, function()
    return vim.api.nvim_get_current_win() == tree_win() and vim.o.guicursor == guicursor
  end),
  vim.o.guicursor
)
t.check("the file's window keeps its band", vim.wo[fw].cursorline)
t.check("and its leaf number", t.gutter(3, fw).at(5) == "CursorLineNr", t.gutter(3, fw).at(5))
local kept = vim.api.nvim_buf_get_extmarks(bbuf, vim.api.nvim_create_namespace("nimblevim.indent.kept"), 0, -1, {})
t.check("and its indent guide", #kept == 2, #kept)
t.check(
  "its last crumb is plain: the tree makes no split",
  t.wait(2000, function()
    local b = t.winbar(fw)
    local lead = require("nimblevim.ui.gutter").cells(fw)
    return b.at(lead + vim.api.nvim_strwidth(vim.trim(b.text)) - 1) == "NimbleCrumbLast"
  end),
  t.winbar(fw).text
)
t.wait(3000, function()
  return tree_text():find("README.md", 1, true) ~= nil
end)
local readme_row = on_row("README.md")
vim.cmd.redraw()
local readme_text = vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(tree_win()), readme_row - 1, readme_row, false)[1]
local pos = vim.fn.screenpos(tree_win(), readme_row, (readme_text:find("README", 1, true)))
local drawn = vim.api.nvim__inspect_cell(1, pos.row - 1, pos.col - 1)
t.check(
  "the name on the tree's cursor row is bright",
  drawn[1] == "R" and drawn[2].foreground == tonumber(p.fg_bright:sub(2), 16),
  vim.inspect(drawn)
)

-- A: the same input for a folder.
on_row(" src")
t.keys("A")
t.check("A opens the input", t.wait(2000, input_win))
local folder_text = vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(frame_win()), 0, -1, false)
t.check(
  "titled Add folder, after the new folder icon",
  vim.trim(folder_text[1]) == glyph("ui.new_folder") .. " Add folder",
  vim.inspect(folder_text)
)
t.check("with no hint", not table.concat(folder_text, "\n"):find("End with", 1, true), vim.inspect(folder_text))
t.keys("Abin<CR>")
t.check(
  "enter adds the folder",
  t.wait(3000, function()
    return vim.fn.isdirectory(project .. "/src/bin") == 1
  end)
)
t.check(
  "focus goes back to the tree",
  t.wait(2000, function()
    return vim.api.nvim_get_current_win() == tree_win()
  end)
)
vim.api.nvim_set_current_win(fw)
t.check(
  "the cursor shows again in the file",
  t.wait(2000, function()
    return vim.o.guicursor:find("NimbleCursorHidden", 1, true) == nil
  end),
  vim.o.guicursor
)
