local t = require("e2e.helper")

local ok, pending = t.wait_lazy()
t.check("lazy.nvim has nothing left to install", ok, pending)

local dir = vim.fn.stdpath("cache") .. "/git-signs"
vim.fn.delete(dir, "rf")
vim.fn.mkdir(dir, "p")
local function git(...)
  local cmd = { "git", "-C", dir, "-c", "user.name=Nimble Test", "-c", "user.email=nimble@localhost" }
  local out = vim.system(vim.list_extend(cmd, { ... }), { text = true }):wait()
  t.check("git " .. table.concat({ ... }, " "), out.code == 0, out.stderr)
end
local file = dir .. "/sample.txt"
vim.fn.writefile({ "one", "two", "three", "four", "five", "six" }, file)
git("init", "-q")
git("add", ".")
git("-c", "commit.gpgsign=false", "commit", "-q", "-m", "first")
vim.fn.writefile({ "one", "two", "three", "FOUR", "five", "six" }, file)

local buf = t.edit(file)
t.check(
  "gitsigns attaches",
  t.wait(10000, function()
    return vim.b[buf].gitsigns_status_dict ~= nil and #require("gitsigns").get_hunks(buf) == 1
  end),
  vim.inspect(vim.b[buf].gitsigns_status_dict)
)

local function signs()
  local out = {}
  for _, mark in ipairs(vim.api.nvim_buf_get_extmarks(buf, -1, 0, -1, { details = true, type = "sign" })) do
    if mark[4].sign_text then
      out[#out + 1] = { row = mark[2] + 1, text = vim.trim(mark[4].sign_text) }
    end
  end
  return out
end
t.check(
  "a change marker sits on the changed line",
  t.wait(5000, function()
    local s = signs()
    return #s == 1 and s[1].row == 4 and s[1].text == "▎"
  end),
  vim.inspect(signs())
)
vim.api.nvim_win_set_cursor(0, { 1, 0 })
local gutter = t.gutter(4)
t.check("the gutter draws it after the number", gutter.text == "     3 ▎  ", ("%q"):format(gutter.text))
t.check("in the change colour", gutter.at(7) == "GitSignsChange", gutter.at(7))

vim.api.nvim_win_set_cursor(0, { 1, 0 })
t.keys("]h")
t.check(
  "]h moves to the change",
  t.wait(5000, function()
    return vim.api.nvim_win_get_cursor(0)[1] == 4
  end),
  vim.api.nvim_win_get_cursor(0)[1]
)
vim.api.nvim_win_set_cursor(0, { 6, 0 })
t.keys("[h")
t.check(
  "[h moves back to the change",
  t.wait(5000, function()
    return vim.api.nvim_win_get_cursor(0)[1] == 4
  end),
  vim.api.nvim_win_get_cursor(0)[1]
)

local main = vim.api.nvim_get_current_win()
local function float_text()
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    if vim.api.nvim_win_get_config(win).relative ~= "" then
      return table.concat(vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(win), 0, -1, false), "\n")
    end
  end
end
local function close_floats()
  vim.api.nvim_set_current_win(main)
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    if vim.api.nvim_win_get_config(win).relative ~= "" then
      vim.api.nvim_win_close(win, true)
    end
  end
end

vim.api.nvim_win_set_cursor(0, { 4, 0 })
t.keys("gp")
t.check(
  "gp previews the change",
  t.wait(5000, function()
    local text = float_text()
    return text and text:find("-four", 1, true) and text:find("+FOUR", 1, true)
  end),
  float_text()
)
close_floats()

vim.api.nvim_win_set_cursor(0, { 2, 0 })
t.keys("gb")
t.check(
  "gb shows who wrote the line",
  t.wait(5000, function()
    local text = float_text()
    return text and text:find("Nimble Test", 1, true) and text:find("first", 1, true)
  end),
  float_text()
)
close_floats()
