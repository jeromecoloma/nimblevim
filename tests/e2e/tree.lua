local t = require("e2e.helper")
local p = require("nimblevim.theme.palette")

local ok, pending = t.wait_lazy()
t.check("plugins installed", ok, pending)

local project = vim.fn.stdpath("cache") .. "/tree-test"
vim.fn.delete(project, "rf")
for path, lines in pairs({
  ["src/alpha.lua"] = { "return 1" },
  ["README.md"] = { "# Project" },
  [".env"] = { "KEY=1" },
}) do
  vim.fn.mkdir(vim.fs.dirname(project .. "/" .. path), "p")
  vim.fn.writefile(lines, project .. "/" .. path)
end
-- A repository on main: README.md changed since the commit, .env never added.
local function git(...)
  return vim.system({ "git", "-c", "user.name=t", "-c", "user.email=t@t", ... }, { cwd = project }):wait()
end
git("init", "-q", "-b", "main")
git("add", "src/alpha.lua", "README.md")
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

-- The drawn look: a header row with the folder and its branch, arrows on folders, the leaf bar on
-- the file in the editor, git letters on the right, blank rows, no icons, and the key row while
-- the tree has focus.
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
t.check(
  "git letters show on the right",
  t.wait(10000, function()
    return (select(2, line_of("README.md")) or ""):match("M$") ~= nil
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
t.check("the header has the folder and the branch", lines[1]:match("^   tree%-test +main$") ~= nil, lines[1])
t.check("the folder name is bright and bold", t.text_cell(win, 1, 3).fg == p.fg_bright and t.text_cell(win, 1, 3).bold)
t.check("the branch is muted", t.text_cell(win, 1, 33).fg == p.muted, vim.inspect(t.text_cell(win, 1, 33)))
local src, src_line = line_of("src")
t.check("folders have an arrow", src_line == "   ▾ src", src_line)
t.check("in the muted colour", t.text_cell(win, src, 3).fg == p.muted)
t.check("and the folder colour", t.text_cell(win, src, 5).fg == p.func, vim.inspect(t.text_cell(win, src, 5)))
local here, here_line = line_of("alpha.lua")
t.check("the file in the editor has the leaf bar", here_line == "▎      alpha.lua", here_line)
local bar = t.text_cell(win, here, 0)
t.check("in the leaf colour", bar.char == "▎" and bar.fg == p.leaf, vim.inspect(bar))
local name = t.text_cell(win, here, 7)
t.check("and its name is bright and bold", name.fg == p.fg_bright and name.bold, vim.inspect(name))
local readme, readme_line = line_of("README.md")
t.check("root files sit under the folders", readme_line:match("^     README%.md +M$") ~= nil, readme_line)
t.check("a changed file is M", t.text_cell(win, readme, 36).fg == p.number, vim.inspect(t.text_cell(win, readme, 36)))
t.check("a new file is U", (select(2, line_of(".env")) or ""):match("U$") ~= nil, select(2, line_of(".env")))
local gaps = {}
for _, m in
  ipairs(vim.api.nvim_buf_get_extmarks(tbuf, require("nimblevim.ui.plugin_list").ns, 0, -1, { details = true }))
do
  if m[4].virt_lines then
    gaps[#gaps + 1] = m[2] + 1
  end
end
local first_file = math.min(line_of(".env"), readme)
t.check(
  "blank rows under the header and between folders and files",
  vim.deep_equal(gaps, { 1, first_file - 1 }),
  vim.inspect({ gaps = gaps, first_file = first_file })
)
local icons = vim.iter(lines):any(function(line)
  return vim.iter(vim.fn.str2list(line)):any(function(c)
    return c >= 0xE000 and c <= 0xF8FF or c >= 0xF0000
  end)
end)
t.check("no icon glyphs", not icons, table.concat(lines, "\n"))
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
t.keys("<leader>e")
t.wait(3000, function()
  return tree_win() == nil
end)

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
