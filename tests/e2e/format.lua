-- editor.format with only the Nimble editor modules on. Formatters come from modules made for this
-- test, switched on live, as a language module would add them: through conform.nvim opts, and
-- stylua through the tools field.
local t = require("e2e.helper")
local modules = require("nimblevim.modules")
local live = require("nimblevim.modules.live")

local function add(mod)
  mod.name, mod.group, mod.default = mod.id, "Test", true
  table.insert(modules.all(), mod)
  return live.add({ mod.id })
end

local function lines(buf)
  return vim.api.nvim_buf_get_lines(buf, 0, -1, false)
end

t.check("lazy.nvim installed everything", t.wait_lazy())
t.check(
  "a module adds stylua live",
  add({
    id = "test.stylua",
    tools = { "stylua" },
    plugins = function()
      return { { "stevearc/conform.nvim", opts = { formatters_by_ft = { lua = { "stylua" } } } } }
    end,
  })
)
t.check("Mason installed stylua from tools", t.wait_mason("stylua"))

local dir = vim.fn.stdpath("cache") .. "/format-test"
vim.fn.delete(dir, "rf")
vim.fn.mkdir(dir, "p")
vim.fn.writefile({}, dir .. "/main.lua")
local buf = t.edit(dir .. "/main.lua")

local typed = { "local  a   =  {1,2}", "local  b   =  {3,4}", "-- end" }
vim.api.nvim_buf_set_lines(buf, 0, -1, false, typed)
vim.cmd("silent write")
vim.wait(500)
t.check("saving does not format the buffer", vim.deep_equal(lines(buf), typed), vim.inspect(lines(buf)))
t.check("the saved file is as typed", vim.deep_equal(vim.fn.readfile(dir .. "/main.lua"), typed))

-- conform hands stylua a range one byte short of the last line, so the selection runs on to "-- end".
vim.api.nvim_win_set_cursor(0, { 2, 0 })
t.keys("Vj<leader>f")
t.check(
  "<leader>f on a selection formats only that",
  t.wait(10000, function()
    return lines(buf)[2] == "local b = { 3, 4 }"
  end),
  vim.inspect(lines(buf))
)
t.check("the line outside the selection is left alone", lines(buf)[1] == "local  a   =  {1,2}", lines(buf)[1])
t.keys("<Esc>")

vim.api.nvim_win_set_cursor(0, { 1, 0 })
t.keys("<leader>f")
t.check(
  "<leader>f formats the buffer",
  t.wait(10000, function()
    return vim.deep_equal(lines(buf), { "local a = { 1, 2 }", "local b = { 3, 4 }", "-- end" })
  end),
  vim.inspect(lines(buf))
)
t.check("conform is loaded", package.loaded.conform ~= nil)

t.check(
  "a module adds a formatter after conform has loaded",
  add({
    id = "test.upper",
    plugins = function()
      return {
        {
          "stevearc/conform.nvim",
          opts = {
            formatters_by_ft = { text = { "upper" } },
            formatters = { upper = { command = "tr", args = { "a-z", "A-Z" } } },
          },
        },
      }
    end,
  })
)
vim.fn.writefile({ "shout" }, dir .. "/plain.txt")
local txt = t.edit(dir .. "/plain.txt")
t.keys("<leader>f")
t.check(
  "that formatter is used without a restart",
  t.wait(10000, function()
    return lines(txt)[1] == "SHOUT"
  end),
  lines(txt)[1]
)
t.check("stylua is still set for Lua", vim.deep_equal(require("conform").formatters_by_ft.lua, { "stylua" }))
