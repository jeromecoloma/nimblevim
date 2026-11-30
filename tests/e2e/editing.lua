local t = require("e2e.helper")

local ok, pending = t.wait_lazy()
t.check("lazy.nvim has nothing left to install", ok, pending)

local dir = vim.fn.stdpath("cache") .. "/editing"
vim.fn.delete(dir, "rf")
vim.fn.mkdir(dir, "p")

local function sample(name, lines)
  local path = dir .. "/" .. name
  vim.fn.writefile(lines, path)
  local buf = t.edit(path)
  vim.api.nvim_win_set_cursor(0, { 1, 0 })
  return buf
end
local function lines()
  return vim.api.nvim_buf_get_lines(0, 0, -1, false)
end
local function same(want)
  return vim.deep_equal(lines(), want), vim.inspect(lines())
end

sample("comment.lua", { "local a = 1", "local b = 2", "", "local c = 3" })
t.keys("<C-/><C-/>")
t.check("<C-/><C-/> comments the line", same({ "-- local a = 1", "local b = 2", "", "local c = 3" }))
t.keys("<C-/><C-/>")
t.check("<C-/><C-/> again uncomments it", same({ "local a = 1", "local b = 2", "", "local c = 3" }))
t.keys("<C-_><C-_>")
t.check("<C-_><C-_> comments the line", same({ "-- local a = 1", "local b = 2", "", "local c = 3" }))
t.keys("u")
t.keys("Vj<C-/><C-/>")
t.check("<C-/><C-/> comments a selection", same({ "-- local a = 1", "-- local b = 2", "", "local c = 3" }))
t.keys("u")
t.keys("<C-/>s")
t.check("<C-/>s comments the sentence", same({ "-- local a = 1", "-- local b = 2", "", "local c = 3" }))
t.keys("u")

sample("function.lua", { "local function f()", "  return 1", "end", "local d = 4" })
vim.api.nvim_win_set_cursor(0, { 2, 2 })
if vim.fn.maparg("af", "o") == "" then
  t.check("<C-/>f not checked: editor.syntax has no af text object yet", true)
else
  t.keys("<C-/>f")
  t.check("<C-/>f comments the function", same({ "-- local function f()", "--   return 1", "-- end", "local d = 4" }))
end

t.check("ts-comments is loaded", require("lazy.core.config").plugins["ts-comments.nvim"]._.loaded ~= nil)

sample("surround.txt", { "hello world" })
t.keys('ysiw"')
t.check('ysiw" surrounds the word', same({ '"hello" world' }))
t.keys("cs\"'")
t.check("cs\"' changes the quotes", same({ "'hello' world" }))
t.keys("ds'")
t.check("ds' deletes them", same({ "hello world" }))
t.keys("yss)")
t.check("yss) surrounds the line", same({ "(hello world)" }))

sample("pairs.lua", { "" })
t.keys("i<Esc>")
t.keys("ilocal t = {<Esc>")
t.check("an opening brace gets its pair", same({ "local t = {}" }))
t.keys("o(x<Esc>")
t.check("an opening paren gets its pair", same({ "local t = {}", "(x)" }))

sample("split.lua", { "local t = { 1, 2, 3 }" })
vim.api.nvim_win_set_cursor(0, { 1, 10 })
t.keys("gS")
t.check(
  "gS splits the table",
  t.wait(2000, function()
    return #lines() == 5
  end),
  vim.inspect(lines())
)
t.check("split lines are right", same({ "local t = {", "  1,", "  2,", "  3,", "}" }))
vim.api.nvim_win_set_cursor(0, { 1, 10 })
t.keys("gS")
t.check(
  "gS joins it again",
  t.wait(2000, function()
    return #lines() == 1
  end),
  vim.inspect(lines())
)
t.check("joined line is right", same({ "local t = { 1, 2, 3 }" }))
