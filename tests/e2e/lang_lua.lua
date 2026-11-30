-- lang.lua alone: lua_ls reads Lua as Neovim runs it (vim.* known), stylua on <leader>f,
-- highlighting. A project with its own .luarc.json keeps its own settings.
local t = require("e2e.helper")

vim.o.swapfile = false

local function lines(buf)
  return vim.api.nvim_buf_get_lines(buf, 0, -1, false)
end

local function lua_ls(buf)
  return t.wait(60000, function()
    local c = vim.lsp.get_clients({ bufnr = buf, name = "lua_ls" })[1]
    return c and c.initialized
  end) and vim.lsp.get_clients({ bufnr = buf, name = "lua_ls" })[1]
end

t.check("lazy.nvim installed everything", t.wait_lazy(300000))
for _, name in ipairs({ "lua-language-server", "stylua" }) do
  t.check("Mason installed " .. name, t.wait_mason(name, 300000))
end
t.check(
  "the lua parsers and queries are installed",
  t.wait(300000, function()
    local ts = require("nvim-treesitter")
    return vim.iter({ "lua", "luadoc", "luap" }):all(function(lang)
      return vim.list_contains(ts.get_installed("parsers"), lang)
        and vim.list_contains(ts.get_installed("queries"), lang)
    end)
  end, 500)
)

local dir = vim.fn.stdpath("cache") .. "/lang-lua"
vim.fn.delete(dir, "rf")
vim.fn.mkdir(dir .. "/config/lua", "p")
vim.fn.mkdir(dir .. "/own", "p")
vim.fn.writefile({}, dir .. "/config/.git")
vim.fn.writefile({ "local  name=vim.api.nvim_buf_get_name(0)", "return {name}" }, dir .. "/config/lua/sample.lua")
vim.fn.writefile({ '{ "runtime.version": "Lua 5.4" }' }, dir .. "/own/.luarc.json")
vim.fn.writefile({ "return 1" }, dir .. "/own/init.lua")
vim.cmd.cd(dir .. "/config")

local buf = t.edit(dir .. "/config/lua/sample.lua")
t.check("a .lua file is lua", vim.bo[buf].filetype == "lua")
t.check(
  "Lua highlighting is on",
  t.wait(10000, function()
    return vim.treesitter.highlighter.active[buf] ~= nil
  end)
)

local client = lua_ls(buf)
t.check("lua_ls attaches", client)
t.check(
  "it runs LuaJIT with $VIMRUNTIME as a library",
  vim.tbl_get(client.settings, "Lua", "runtime", "version") == "LuaJIT"
    and vim.list_contains(vim.tbl_get(client.settings, "Lua", "workspace", "library") or {}, vim.env.VIMRUNTIME),
  vim.inspect(client.settings)
)
local hover
t.check(
  "hover on vim.api.nvim_buf_get_name shows its signature",
  t.wait(60000, function()
    local res = vim.lsp.buf_request_sync(buf, "textDocument/hover", {
      textDocument = { uri = vim.uri_from_bufnr(buf) },
      position = { line = 0, character = 24 },
    }, 5000)
    hover = vim.inspect(res)
    return hover:find("buffer", 1, true) and hover:find("nvim_buf_get_name", 1, true)
  end, 1000),
  hover
)

local names = vim.tbl_map(function(f)
  return f.name
end, require("conform").list_formatters_to_run(buf))
t.check("stylua is the Lua formatter", vim.deep_equal(names, { "stylua" }), vim.inspect(names))
t.keys("<leader>f")
t.check(
  "<leader>f formats with stylua",
  t.wait(20000, function()
    return vim.deep_equal(lines(buf), { "local name = vim.api.nvim_buf_get_name(0)", "return { name }" })
  end),
  vim.inspect(lines(buf))
)

local own = t.edit(dir .. "/own/init.lua")
local other = lua_ls(own)
t.check("lua_ls attaches in a project with .luarc.json", other)
t.check(
  "that project keeps its own settings",
  vim.tbl_get(other.settings, "Lua", "runtime", "version") == nil,
  vim.inspect(other.settings)
)
