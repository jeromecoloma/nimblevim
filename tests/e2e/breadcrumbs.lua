-- The breadcrumb bar (dropbar) stays off buffers that are not files: diffview's and fugitive's
-- panes, terminals. A real file keeps it, except as a side of the diff viewer, which labels it.
local t = require("e2e.helper")

vim.o.swapfile = false
-- The path row keeps 13 cells of padding: give the panes of a diff the drawn screen width.
vim.o.columns, vim.o.lines = 150, 42
local ok, pending = t.wait_lazy(300000)
t.check("lazy.nvim has nothing left to install", ok, pending)

local function winbar(win)
  local bar = vim.wo[win].winbar
  return bar ~= "" and vim.api.nvim_eval_statusline(bar, { winid = win, use_winbar = true }).str or ""
end
local function name(win)
  return vim.api.nvim_buf_get_name(vim.api.nvim_win_get_buf(win))
end
local function settle()
  vim.wait(500)
end

local dir = vim.fs.joinpath(vim.fn.stdpath("cache"), t.name)
vim.fn.delete(dir, "rf")
vim.fn.mkdir(dir, "p")
local repo = vim.uv.fs_realpath(dir)
local function git(...)
  local cmd = { "git", "-C", repo, "-c", "user.name=Nimble Test", "-c", "user.email=nimble@localhost" }
  local out = vim.system(vim.list_extend(cmd, { ... }), { text = true }):wait()
  t.check("git " .. table.concat({ ... }, " "), out.code == 0, out.stderr)
end
local file = repo .. "/sample.lua"
vim.fn.writefile({ "local M = {}", "function M.one()", "  return 1", "end", "return M" }, file)
git("init", "-q")
git("add", ".")
git("-c", "commit.gpgsign=false", "commit", "-q", "-m", "first commit")
vim.fn.writefile({ "local M = {}", "function M.one()", "  return 2", "end", "return M" }, file)
vim.cmd.cd(repo)

local win = vim.api.nvim_get_current_win()
t.edit(file)
t.check(
  "a Lua file gets the breadcrumb bar",
  t.wait(5000, function()
    return winbar(win):find("sample.lua", 1, true)
  end),
  winbar(win)
)

vim.cmd("DiffviewOpen")
local panes
t.check(
  "diffview shows the change side by side",
  t.wait(10000, function()
    panes = vim.tbl_filter(function(w)
      return vim.wo[w].diff
    end, vim.api.nvim_tabpage_list_wins(0))
    return #panes == 2
  end),
  panes and #panes
)
settle()
for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
  local n = name(w)
  -- The Diff drawing: the file panel has a blank row on top, each side its label (the branch, the
  -- working copy) in place of the breadcrumbs.
  local crumbs = vim.wo[w].winbar:find("dropbar", 1, true) or winbar(w):find("›", 1, true)
  if n:match("^diffview://") then
    t.check("no breadcrumbs on the diffview pane " .. vim.fn.fnamemodify(n, ":t"), not crumbs, winbar(w))
  elseif n == file then
    t.check(
      "the working file in the diff shows its label, not breadcrumbs",
      not crumbs and vim.trim(winbar(w)) == require("nimblevim.ui.icons").chunk("git.modified")[1] .. "working copy",
      winbar(w)
    )
  end
end
vim.cmd("DiffviewClose")

vim.cmd("Gvdiffsplit")
settle()
local fugitive = vim.iter(vim.api.nvim_tabpage_list_wins(0)):find(function(w)
  return name(w):match("^fugitive://")
end)
t.check("fugitive opens the index version", fugitive ~= nil)
t.check("no breadcrumbs on the fugitive pane", winbar(fugitive) == "", winbar(fugitive))
vim.cmd("diffoff!")
vim.cmd("only")

vim.cmd("botright split | terminal")
local term = vim.api.nvim_get_current_win()
settle()
t.check("no breadcrumbs on a terminal", winbar(term) == "", winbar(term))
