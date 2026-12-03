-- The file tree and the diff viewer on a real screen. A Nimble Vim runs in a terminal of its own
-- (150 x 42), so Neovim draws it as it draws for a person: headless, it draws nothing and the
-- crash below cannot happen. Tab page 1 shows the file tree with focus and its key row; the diff
-- viewer in tab page 2 moves to its next file from there. diffview loads that file inside
-- nvim_win_call() on tab page 2, and its hook used to wait there on git for the side's label. A
-- callback run during that wait closed the tree's key row of tab page 1, and Neovim then crashed
-- on the next redraw (the float is freed but stays on its screen). tree_diff_screen.json starts
-- with git.diffview on.
local t = require("e2e.helper")

t.check("lazy.nvim has nothing left to install", t.wait_lazy(300000))

local dir = vim.fs.joinpath(vim.fn.stdpath("cache"), "tree-diff-screen")
vim.fn.delete(dir, "rf")
vim.fn.mkdir(dir .. "/app", "p")
dir = vim.uv.fs_realpath(dir)
local function git(...)
  return vim.system({ "git", "-c", "user.name=t", "-c", "user.email=t@t", ... }, { cwd = dir }):wait()
end
local files = { "app/Cart.php", "app/Order.php", "app/Price.php", "README.md" }
for _, f in ipairs(files) do
  vim.fn.writefile({ "one", "two" }, dir .. "/" .. f)
end
git("init", "-q", "-b", "main")
git("add", ".")
git("commit", "-q", "-m", "start")
for _, f in ipairs(files) do
  vim.fn.writefile({ "one", "two", "three" }, dir .. "/" .. f)
end

-- The editor in a terminal, listening on a socket this test drives it through.
local sock = vim.fs.joinpath(vim.fn.stdpath("cache"), "tree-diff-screen.sock")
vim.fn.delete(sock)
local exit_code
local job = vim.fn.jobstart({ vim.v.progpath, "--listen", sock, files[1] }, {
  cwd = dir,
  pty = true,
  width = 150,
  height = 42,
  env = { TERM = "xterm-256color", COLORTERM = "truecolor" },
  on_exit = function(_, code)
    exit_code = code
  end,
})
t.check("the editor starts in a terminal", job > 0, job)
local chan
t.check(
  "the test reaches it",
  t.wait(60000, function()
    if vim.uv.fs_stat(sock) then
      local ok, c = pcall(vim.fn.sockconnect, "pipe", sock, { rpc = true })
      chan = ok and c > 0 and c or nil
    end
    return chan ~= nil
  end, 200)
)

local function lua(code, ...)
  return vim.rpcrequest(chan, "nvim_exec_lua", code, { ... })
end
local function alive()
  return exit_code == nil and pcall(lua, "return 1")
end
local function pause(ms)
  t.wait(ms, function()
    return exit_code ~= nil
  end)
end

t.check(
  "it has loaded its plugins and has a screen",
  t.wait(60000, function()
    return pcall(lua, [[
      assert(package.loaded["neo-tree"] and #vim.api.nvim_list_uis() == 1)
    ]])
  end, 200)
)

-- Counts the waits on the event loop inside nvim_win_call() on a window of a tab page that is not
-- the current one: what let the callback in.
lua([[
  _G.nimble_test_waits = 0
  local call, wait, depth = vim.api.nvim_win_call, vim.wait, 0
  vim.api.nvim_win_call = function(win, fn)
    local ok, tab = pcall(vim.api.nvim_win_get_tabpage, win)
    if not (ok and tab ~= vim.api.nvim_get_current_tabpage()) then
      return call(win, fn)
    end
    depth = depth + 1
    local res = { pcall(call, win, fn) }
    depth = depth - 1
    if not res[1] then
      error(res[2], 0)
    end
    return unpack(res, 2)
  end
  vim.wait = function(...)
    if depth > 0 then
      _G.nimble_test_waits = _G.nimble_test_waits + 1
    end
    return wait(...)
  end
]])

lua([[vim.cmd("DiffviewOpen")]])
t.check(
  "the diff viewer opens in tab page 2",
  t.wait(15000, function()
    return lua([[
      local view = require("diffview.lib").views[1]
      return vim.fn.tabpagenr() == 2 and view ~= nil and view.panel.files ~= nil and #view.panel.files.working > 1
    ]])
  end, 200)
)
pause(1000)
lua([[
  vim.cmd("tabprevious")
  vim.api.nvim_input(",e")
]])
t.check(
  "tab page 1 shows the file tree with focus",
  t.wait(5000, function()
    return lua([[return vim.fn.tabpagenr() == 1 and vim.bo.filetype == "neo-tree"]])
  end, 100)
)
pause(800)

for round = 1, 10 do
  pcall(lua, [[require("diffview.lib").views[1]:next_file()]])
  pause(800)
  if not alive() then
    t.fail(("the editor is still running after the diff viewer's next file %d"):format(round), exit_code)
  end
end
t.check("the editor is still running after the diff viewer's next file 10 times", alive())
t.check(
  "the tree keeps its focus in tab page 1",
  lua([[return vim.fn.tabpagenr() == 1 and vim.bo.filetype == "neo-tree"]])
)
local waits = lua([[return _G.nimble_test_waits]])
t.check("nothing waits on the event loop inside nvim_win_call() on another tab page", waits == 0, waits)
lua([[vim.cmd("tabnext")]])
pause(1000)
local labels = lua([[
  local labels = {}
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if vim.wo[win].diff then
      labels[#labels + 1] = vim.wo[win].winbar
    end
  end
  return labels
]])
t.check(
  "each side has its label",
  #labels == 2 and labels[1]:find("%S") ~= nil and labels[2]:find("%S") ~= nil,
  vim.inspect(labels)
)

pcall(lua, [[vim.cmd("qall!")]])
t.wait(5000, function()
  return exit_code ~= nil
end)
vim.fn.jobstop(job)
