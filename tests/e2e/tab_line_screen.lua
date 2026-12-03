-- The tab line on a real screen, with a float on another tab page. A Nimble Vim runs in a terminal
-- of its own (150 x 42), as tree_diff_screen.lua does: headless, Neovim draws nothing and the crash
-- below cannot happen. A buffer set in a window of tab page 2 from tab page 1 (as diffview does)
-- fires BufEnter with tab page 2 current for a moment. The tab line redrawn from there flushed the
-- screen, which put tab page 2's float on it; closed from tab page 1, the float stayed drawn after
-- it was freed, and Neovim crashed on the next redraw over it.
local t = require("e2e.helper")

t.check("lazy.nvim has nothing left to install", t.wait_lazy(300000))

local dir = vim.fs.joinpath(vim.fn.stdpath("cache"), "tab-line-screen")
vim.fn.delete(dir, "rf")
vim.fn.mkdir(dir, "p")
dir = vim.uv.fs_realpath(dir)
for _, f in ipairs({ "one.txt", "two.txt", "three.txt" }) do
  vim.fn.writefile({ f }, dir .. "/" .. f)
end

local sock = vim.fs.joinpath(vim.fn.stdpath("cache"), "tab-line-screen.sock")
vim.fn.delete(sock)
local exit_code
local job = vim.fn.jobstart({ vim.v.progpath, "--listen", sock, "one.txt" }, {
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
  "it has a screen and its tab line",
  t.wait(60000, function()
    return pcall(lua, [[
      assert(#vim.api.nvim_list_uis() == 1 and vim.o.tabline:find("nimblevim.ui.bar"))
    ]])
  end, 200)
)
pause(1000)

for round = 1, 5 do
  local ok, err = pcall(lua, [[
    local api = vim.api
    vim.cmd("tabnew two.txt")
    local other = api.nvim_get_current_win()
    local float = api.nvim_open_win(api.nvim_create_buf(false, true), false,
      { relative = "editor", row = 5, col = 10, width = 30, height = 6 })
    vim.cmd("redraw")
    vim.cmd("tabprevious")
    local over = api.nvim_open_win(api.nvim_create_buf(false, true), false,
      { relative = "editor", row = 4, col = 8, width = 34, height = 8 })
    vim.cmd("redraw")
    -- Changed from the tab page on screen, as nvim-scrollbar does with the bars of other tab pages.
    api.nvim_win_set_config(float, { relative = "editor", row = 6, col = 10 })
    api.nvim_win_set_buf(other, vim.fn.bufadd("three.txt"))
    api.nvim_win_close(float, true)
    -- Closing a float over the same place draws what is under it again.
    api.nvim_win_close(over, true)
    vim.cmd("redraw")
  ]])
  pause(300)
  if not alive() then
    pause(3000)
    t.fail(("the editor is still running after round %d"):format(round), exit_code and ("exit " .. exit_code))
  end
  t.check(("round %d runs"):format(round), ok, err)
  lua([[
    vim.cmd("tablast")
    vim.cmd("tabclose")
  ]])
end
t.check("the editor is still running after 5 rounds", alive())
pause(500)
t.check(
  "the tab line still follows the buffers",
  lua([[
    vim.cmd("edit two.txt")
    vim.cmd("redraw")
    return vim.api.nvim_eval_statusline(vim.o.tabline, { use_tabline = true }).str:find("two.txt", 1, true) ~= nil
  ]])
)

pcall(lua, [[vim.cmd("qall!")]])
t.wait(5000, function()
  return exit_code ~= nil
end)
vim.fn.jobstop(job)
