-- The file tree and the diff viewer together. Closing the diff viewer from the tree, opened in the
-- diff viewer's tab page, used to quit the whole editor: neo-tree's close_if_last_window saw the
-- tree left alone in the closing tab page and ran ":q!" later, from the tab page left.
-- tree_diff.json starts with git.diffview on.
local t = require("e2e.helper")

t.check("lazy.nvim has nothing left to install", t.wait_lazy(300000))

local dir = vim.fs.joinpath(vim.fn.stdpath("cache"), "tree-diff")
vim.fn.delete(dir, "rf")
vim.fn.mkdir(dir .. "/app", "p")
dir = vim.uv.fs_realpath(dir)
local function git(...)
  return vim.system({ "git", "-c", "user.name=t", "-c", "user.email=t@t", ... }, { cwd = dir }):wait()
end
vim.fn.writefile({ "one", "two" }, dir .. "/app/Cart.php")
vim.fn.writefile({ "a" }, dir .. "/README.md")
git("init", "-q", "-b", "main")
git("add", ".")
git("commit", "-q", "-m", "start")
vim.fn.writefile({ "one", "two", "three" }, dir .. "/app/Cart.php")
vim.fn.writefile({ "b" }, dir .. "/README.md")
vim.cmd.cd(dir)
local file = t.edit(dir .. "/app/Cart.php")
local first = vim.api.nvim_get_current_tabpage()

local function has(ft)
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if vim.bo[vim.api.nvim_win_get_buf(win)].filetype == ft then
      return win
    end
  end
end

local function settle()
  t.wait(400, function()
    return false
  end)
end

local function diff_open()
  vim.cmd("DiffviewOpen")
  return t.wait(10000, function()
    return has("DiffviewFiles") ~= nil
  end)
end

for round = 1, 3 do
  t.check(("round %d: the diff viewer opens in its own tab page"):format(round), diff_open())
  local diff_tab = vim.api.nvim_get_current_tabpage()
  -- ,e from the diff viewer's panel.
  t.keys(",e")
  t.check(
    ("round %d: the tree opens beside it, with no question"):format(round),
    t.wait(5000, function()
      return vim.bo.filetype == "neo-tree"
    end),
    vim.bo.filetype
  )
  settle()
  local state = require("neo-tree.sources.manager").get_state("filesystem")
  t.check(
    ("round %d: the tree and the editor stay in the project folder"):format(round),
    vim.fn.getcwd() == dir and state.path == dir,
    vim.inspect({ vim.fn.getcwd(), state.path })
  )
  -- Tab switches in between, as in the editor.
  vim.cmd("tabprevious")
  settle()
  vim.api.nvim_set_current_tabpage(diff_tab)
  settle()
  t.check(("round %d: back in the tree"):format(round), vim.bo.filetype == "neo-tree", vim.bo.filetype)
  vim.cmd("DiffviewClose")
  settle()
  t.check(
    ("round %d: closing the diff viewer keeps the editor, back on the file"):format(round),
    vim.api.nvim_tabpage_is_valid(first)
      and #vim.api.nvim_list_tabpages() == 1
      and vim.api.nvim_get_current_buf() == file,
    vim.inspect({ tabs = #vim.api.nvim_list_tabpages(), buf = vim.api.nvim_buf_get_name(0) })
  )
end

-- What close_if_last_window is for still happens: a tab page left with only the tree closes.
vim.cmd("tabnew")
local second = vim.api.nvim_get_current_tabpage()
t.edit(dir .. "/README.md")
vim.cmd("Neotree show")
t.wait(5000, function()
  return has("neo-tree") ~= nil
end)
for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
  if vim.bo[vim.api.nvim_win_get_buf(win)].filetype ~= "neo-tree" and vim.api.nvim_win_get_config(win).relative == "" then
    vim.api.nvim_set_current_win(win)
  end
end
vim.cmd("quit")
t.check(
  "a tab page left with only the tree closes",
  t.wait(2000, function()
    return not vim.api.nvim_tabpage_is_valid(second)
  end)
)
t.check("the editor stays, on the first tab page", vim.api.nvim_get_current_tabpage() == first)
