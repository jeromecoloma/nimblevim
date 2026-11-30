-- editor.lsp with only the Nimble editor modules on. lua_ls comes from a module made for this test,
-- switched on live, as a language module would be: its server through nvim-lspconfig opts, the
-- binary through its tools field.
local t = require("e2e.helper")
local modules = require("nimblevim.modules")

table.insert(modules.all(), {
  id = "test.lua",
  name = "Lua for this test",
  group = "Test",
  default = true,
  tools = { "lua-language-server" },
  plugins = function()
    return {
      {
        "neovim/nvim-lspconfig",
        opts = { servers = { lua_ls = { settings = { Lua = { workspace = { checkThirdParty = false } } } } } },
      },
    }
  end,
})

t.check("lazy.nvim installed everything", t.wait_lazy())
local live, why = require("nimblevim.modules.live").add({ "test.lua" })
t.check("the test module comes on live", live, why)
t.check("nvim-lspconfig loaded", require("lazy.core.config").plugins["nvim-lspconfig"]._.loaded ~= nil)
t.check("lua_ls is enabled", vim.lsp.is_enabled("lua_ls"))

-- Opened before Mason is done on a fresh root, so the server also has to start once it is installed.
local dir = vim.fn.stdpath("cache") .. "/lsp-test"
vim.fn.delete(dir, "rf")
vim.fn.mkdir(dir, "p")
vim.fn.writefile({ "{}" }, dir .. "/.luarc.json")
vim.fn.writefile({
  "local function greet(name)",
  '  return "hi " .. name',
  "end",
  "",
  'print(greet("x"))',
  "G1 = 1",
  "G1 = 2",
  "print(G1)",
  "undefined_thing()",
}, dir .. "/main.lua")

local buf = t.edit(dir .. "/main.lua")
t.check("Mason installed lua-language-server from tools", t.wait_mason("lua-language-server"))
-- A restarted server's old client stays listed, stopped, until its process has exited.
local function client()
  return vim.iter(vim.lsp.get_clients({ bufnr = buf, name = "lua_ls" })):find(function(c)
    return not c:is_stopped()
  end)
end
t.check(
  "lua_ls attaches",
  t.wait(60000, function()
    return client() and client().initialized
  end)
)

t.check(
  "a diagnostic appears",
  t.wait(60000, function()
    return vim.iter(vim.diagnostic.get(buf)):any(function(d)
      return d.lnum == 8
    end)
  end)
)
t.check("no diagnostic text beside the line", vim.diagnostic.config().virtual_text == false)
local virt = vim.iter(vim.api.nvim_buf_get_extmarks(buf, -1, 0, -1, { details = true })):any(function(m)
  return m[4].virt_text ~= nil
end)
t.check("no virtual text in the buffer", not virt)
vim.api.nvim_win_set_cursor(0, { 9, 0 })
local _, float = vim.diagnostic.open_float()
local text = float and table.concat(vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(float), 0, -1, false), "\n")
t.check("the popup names the source", text and text:find("Lua Diagnostics", 1, true), text)
vim.api.nvim_win_close(float, true)

vim.api.nvim_win_set_cursor(0, { 5, 7 })
t.keys("gd")
t.check(
  "gd jumps to the definition",
  t.wait(10000, function()
    return vim.api.nvim_win_get_cursor(0)[1] == 1
  end),
  vim.inspect(vim.api.nvim_win_get_cursor(0))
)

vim.fn.setqflist({}, "r")
vim.api.nvim_win_set_cursor(0, { 8, 7 })
t.keys("gd")
t.check(
  "gd with several definitions fills the quickfix list",
  t.wait(10000, function()
    return #vim.fn.getqflist() == 2 and vim.fn.getqflist({ winid = 0 }).winid ~= 0
  end),
  vim.inspect(vim.fn.getqflist())
)
vim.cmd.cclose()
vim.api.nvim_set_current_buf(buf)

vim.ui.input = function(_, on_confirm)
  on_confirm("hello")
end
vim.api.nvim_win_set_cursor(0, { 1, 16 })
t.keys("<leader>rn")
t.check(
  "<leader>rn renames",
  t.wait(10000, function()
    local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
    return lines[1] == "local function hello(name)" and lines[5] == 'print(hello("x"))'
  end),
  vim.inspect(vim.api.nvim_buf_get_lines(buf, 0, 5, false))
)

vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "local  x   =  1", "print(x)" })
t.keys("<leader>f")
t.check(
  "<leader>f falls back to the language server",
  t.wait(10000, function()
    return vim.api.nvim_buf_get_lines(buf, 0, 1, false)[1] == "local x = 1"
  end),
  vim.api.nvim_buf_get_lines(buf, 0, 1, false)[1]
)

local before = client().id
t.keys("<leader>lr")
t.check(
  "<leader>lr restarts the server",
  t.wait(20000, function()
    return client() and client().id ~= before and client().initialized
  end)
)

local txt = dir .. "/plain.txt"
vim.fn.writefile({ "alpha beta", "beta" }, txt)
t.edit(txt)
vim.api.nvim_win_set_cursor(0, { 2, 0 })
t.keys("gd")
t.check("gd without a server is Vim's gd", vim.deep_equal(vim.api.nvim_win_get_cursor(0), { 1, 6 }))
