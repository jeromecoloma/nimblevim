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
local function virt_text(row)
  return vim.iter(vim.api.nvim_buf_get_extmarks(buf, -1, { row, 0 }, { row, -1 }, { details = true })):any(function(m)
    return m[4].virt_text ~= nil
  end)
end
local function float()
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    -- Not a one-cell join on a frame's border (ui/frame.lua).
    if vim.api.nvim_win_get_config(win).relative ~= "" and vim.api.nvim_win_get_width(win) > 1 then
      return win, table.concat(vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(win), 0, -1, false), "\n")
    end
  end
end
-- CursorMoved, which redraws the text, does not come by itself in a headless test.
t.keys("gg")
vim.api.nvim_exec_autocmds("CursorMoved", { buffer = buf })
t.check(
  "no diagnostic text beside another line",
  t.wait(2000, function()
    return not virt_text(8)
  end)
)
t.keys("9G")
vim.api.nvim_exec_autocmds("CursorMoved", { buffer = buf })
t.check(
  "the diagnostic's text beside the cursor's line",
  t.wait(2000, function()
    return virt_text(8)
  end)
)
t.keys("<leader>d")
local win, text = float()
t.check("space d: the popup names the severity and the source", text and text:find("Lua Diagnostics", 1, true), text)
t.check("with its keys", text and text:find("]d next", 1, true) and text:find("esc close", 1, true), text)
t.keys("<Esc>")
t.check("Esc closes it", float() == nil)
vim.api.nvim_win_set_cursor(0, { 1, 0 })
t.keys("]d")
win, text = float()
t.check("]d opens the popup of the next diagnostic", win and vim.api.nvim_win_get_cursor(0)[1] > 1, text)
t.keys("gg")
vim.api.nvim_exec_autocmds("CursorMoved", { buffer = buf })
t.check(
  "it closes when the cursor moves",
  t.wait(2000, function()
    return float() == nil
  end)
)

vim.api.nvim_win_set_cursor(0, { 5, 7 })
t.keys("K")
t.check(
  "K shows the hover box",
  t.wait(10000, function()
    local _, hover = float()
    return hover and hover:find("greet", 1, true)
  end)
)
win = float()
local pos = vim.api.nvim_win_get_position(win)
t.check(
  "under the line, its text lined up with the word",
  pos[1] == vim.fn.screenpos(0, 5, 1).row and pos[2] + 3 == vim.fn.screenpos(0, 5, 7).col - 1,
  vim.inspect(pos)
)
t.check("no fences or <?php in it", not select(2, float()):find("```", 1, true))
t.keys("K")
t.check("K again goes into it", vim.api.nvim_get_current_win() == win)
t.keys("<Esc>")
t.check("Esc closes it", float() == nil)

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
