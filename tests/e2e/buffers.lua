local t = require("e2e.helper")

local ok, pending = t.wait_lazy()
t.check("lazy.nvim has nothing left to install", ok, pending)

local dir = vim.fn.stdpath("cache") .. "/buffers"
vim.fn.delete(dir, "rf")
vim.fn.mkdir(dir, "p")
local files = {}
for _, name in ipairs({ "one", "two", "three" }) do
  files[#files + 1] = dir .. "/" .. name .. ".txt"
  vim.fn.writefile({ name }, files[#files])
  t.edit(files[#files])
end
vim.cmd.redrawtabline()

local function current()
  return vim.fn.fnamemodify(vim.api.nvim_buf_get_name(0), ":t:r")
end
local function listed()
  return #vim.tbl_filter(function(b)
    return vim.bo[b].buflisted
  end, vim.api.nvim_list_bufs())
end

local function tabline()
  return vim.api.nvim_eval_statusline(vim.o.tabline, { use_tabline = true }).str
end
t.check("the tab line is always shown", vim.o.showtabline == 2, vim.o.showtabline)
local shown = tabline()
local a, b, c = shown:find("¹", 1, true), shown:find("²", 1, true), shown:find("³", 1, true)
t.check(
  "the tab line numbers the buffers in order",
  a and b and c and a < b and b < c and shown:find("one.txt", a, true) and shown:find("three.txt", c, true),
  shown
)
vim.api.nvim_buf_set_lines(0, 0, -1, false, { "changed" })
t.check("a changed buffer is marked", tabline():find("three.txt Δ", 1, true) ~= nil, tabline())
vim.cmd("silent write")
t.check("and unmarked once written", tabline():find("Δ", 1, true) == nil, tabline())
t.check("three buffers are open", listed() == 3, listed())

t.keys("<leader>2")
t.check("<leader>2 shows the second buffer", current() == "two", current())
t.keys("<leader>1")
t.check("<leader>1 shows the first buffer", current() == "one", current())
t.keys("<leader>0")
t.check("<leader>0 shows the last buffer", current() == "three", current())
t.keys("<leader>9")
t.check("<leader>9 past the end shows the last buffer", current() == "three", current())

t.keys("<leader>1")
t.keys("]b")
t.check("]b shows the next buffer", current() == "two", current())
t.keys("[b")
t.check("[b shows the previous buffer", current() == "one", current())
t.keys("[b")
t.check("[b wraps to the last buffer", current() == "three", current())

vim.cmd.vsplit()
local wins = #vim.api.nvim_tabpage_list_wins(0)
t.keys("<leader>2")
local two = vim.api.nvim_get_current_buf()
t.keys("<leader>q")
t.check("<leader>q closes the buffer", not vim.api.nvim_buf_is_valid(two) or not vim.bo[two].buflisted)
t.check("<leader>q keeps the windows", #vim.api.nvim_tabpage_list_wins(0) == wins, #vim.api.nvim_tabpage_list_wins(0))
t.check("two buffers are left", listed() == 2, listed())
shown = tabline()
t.check("the tab line numbers them again", shown:find("²", 1, true) < shown:find("three.txt", 1, true), shown)
t.keys("<leader>2")
t.check("<leader>2 follows the new numbers", current() == "three", current())

t.keys("<leader>Q")
t.check(
  "<leader>Q closes every file buffer",
  vim.iter(vim.api.nvim_list_bufs()):all(function(b)
    return not vim.bo[b].buflisted or vim.api.nvim_buf_get_name(b) == ""
  end)
)
t.check("<leader>Q keeps the windows", #vim.api.nvim_tabpage_list_wins(0) == wins, #vim.api.nvim_tabpage_list_wins(0))

local util = require("nimblevim.util.buffers")
for _, name in ipairs({ "go_to", "last", "prev", "next", "close", "close_all" }) do
  t.check("util.buffers." .. name .. " exists for the Option keys", type(util[name]) == "function")
end
