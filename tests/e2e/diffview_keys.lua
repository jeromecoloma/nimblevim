-- Space e and space b in the diff viewer. diffview's own <leader>e (focus the file panel) and
-- <leader>b (toggle it) are buffer-local in its panel and in both sides, so they beat Nimble's file
-- tree and buffers finder there. diffview_keys.json starts with git.diffview on.
local t = require("e2e.helper")

t.check("lazy.nvim has nothing left to install", t.wait_lazy(300000))

local dir = vim.fs.joinpath(vim.fn.stdpath("cache"), "diffview-keys")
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
t.edit(dir .. "/app/Cart.php")

-- Any question asked on the way (neo-tree's change of folder among them) is recorded, not shown.
local asked = {}
vim.ui.select = function(items, opts)
  asked[#asked + 1] = (opts and opts.prompt) or vim.inspect(items)
end
vim.ui.input = function(opts)
  asked[#asked + 1] = (opts and opts.prompt) or "input"
end
local confirm = vim.fn.confirm
vim.fn.confirm = function(msg, ...)
  asked[#asked + 1] = msg
  return confirm(msg, ...)
end

local function win_of(ft)
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if vim.bo[vim.api.nvim_win_get_buf(win)].filetype == ft then
      return win
    end
  end
end

local function side()
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if vim.wo[win].diff then
      return win
    end
  end
end

local function prompt_buf()
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    local buf = vim.api.nvim_win_get_buf(win)
    if vim.bo[buf].filetype == "TelescopePrompt" then
      return buf
    end
  end
end

local function picker()
  local buf = prompt_buf()
  return buf and require("telescope.actions.state").get_current_picker(buf)
end

vim.cmd("DiffviewOpen")
t.check(
  "the diff viewer opens with its panel and both sides",
  t.wait(10000, function()
    return win_of("DiffviewFiles") ~= nil and side() ~= nil
  end)
)
local diff_tab = vim.api.nvim_get_current_tabpage()

local places = {
  { "the file panel", function()
    return win_of("DiffviewFiles")
  end },
  { "a diff side", side },
}

for _, place in ipairs(places) do
  local name, find = place[1], place[2]
  vim.api.nvim_set_current_tabpage(diff_tab)
  vim.api.nvim_set_current_win(find())

  t.keys("<leader>e")
  local tree = t.wait(5000, function()
    return vim.bo.filetype == "neo-tree"
  end)
  t.check(("space e from %s opens the file tree"):format(name), tree, vim.bo.filetype)
  local state = require("neo-tree.sources.manager").get_state("filesystem")
  t.check(
    ("space e from %s keeps the project folder, with no question"):format(name),
    #asked == 0 and vim.fn.getcwd() == dir and state.path == dir,
    vim.inspect({ asked = asked, cwd = vim.fn.getcwd(), tree = state.path })
  )
  t.check(("space e from %s leaves the diff viewer's panel open"):format(name), win_of("DiffviewFiles") ~= nil)
  vim.cmd("Neotree close")
  t.wait(2000, function()
    return win_of("neo-tree") == nil
  end)

  vim.api.nvim_set_current_win(find())
  t.keys("<leader>b")
  local opened = t.wait(5000, function()
    return picker() and picker().prompt_title == "Open buffers"
  end)
  local p = picker()
  t.check(("space b from %s opens the buffers finder"):format(name), opened, p and p.prompt_title or "no picker")
  t.keys("<Ignore>")
  t.check(("space b from %s leaves the diff viewer's panel open"):format(name), win_of("DiffviewFiles") ~= nil)
  require("telescope.actions").close(prompt_buf())
  t.wait(2000, function()
    return prompt_buf() == nil
  end)
end

vim.cmd("DiffviewClose")
t.check(
  "the diff viewer closes",
  t.wait(5000, function()
    return #vim.api.nvim_list_tabpages() == 1
  end)
)
