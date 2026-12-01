-- Run with: nvim --headless --clean -l tests/tools.lua
-- The Mason tool list editor.lsp installs, and the plugin specs of editor.lsp, editor.format and
-- editor.completion, without starting any plugin.
vim.opt.rtp:prepend(vim.fn.getcwd())
vim.g.mapleader = " "

local function check(name, ok, detail)
  if not ok then
    io.stderr:write("FAIL " .. name .. (detail and (": " .. tostring(detail)) or "") .. "\n")
    os.exit(1)
  end
  io.stdout:write("ok   " .. name .. "\n")
end

local dir = vim.fn.tempname()
vim.fn.mkdir(dir, "p")
vim.g.nimblevim_state_path = dir .. "/nimble.json"
vim.fn.writefile({ vim.json.encode({ modules = { ["test.off"] = false } }) }, vim.g.nimblevim_state_path)

local modules = require("nimblevim.modules")
local mason = require("nimblevim.util.mason")

local before = mason.wanted()
local expected = {}
for _, mod in ipairs(modules.enabled()) do
  for _, name in ipairs(mod.tools or {}) do
    expected[name] = true
  end
end
check(
  "every on module's tools are wanted",
  vim.deep_equal(
    expected,
    vim.iter(before):fold({}, function(acc, name)
      acc[name] = true
      return acc
    end)
  ),
  vim.inspect(before)
)

local function fake(id, default, tools)
  table.insert(modules.all(), { id = id, name = id, group = "Test", default = default, tools = tools })
end
fake("test.one", true, { "fake-one", "fake-shared" })
fake("test.two", true, { "fake-shared", "fake-two" })
fake("test.off", true, { "off-tool" })
fake("test.default-off", false, { "default-off-tool" })

local wanted = mason.wanted()
local tail = vim.list_slice(wanted, #before + 1)
check(
  "tools of on modules, each once, in module order",
  vim.deep_equal(tail, { "fake-one", "fake-shared", "fake-two" }),
  vim.inspect(tail)
)
check("no tools from modules switched off", not vim.list_contains(wanted, "off-tool"))
check("no tools from modules off by default", not vim.list_contains(wanted, "default-off-tool"))

local function specs(id)
  local list = modules.get(id).plugins({})
  local by = {}
  for _, s in ipairs(list) do
    by[s[1]] = s
  end
  return by
end

local lsp = specs("editor.lsp")
local lspconfig = lsp["neovim/nvim-lspconfig"]
check("editor.lsp owns the nvim-lspconfig config", lspconfig and type(lspconfig.config) == "function")
check("editor.lsp starts with no servers", lspconfig and vim.deep_equal(lspconfig.opts, { servers = {} }))
check("nvim-lspconfig loads on a file", lspconfig and vim.list_contains(lspconfig.event, "BufReadPre"))
check("<leader>lr has its command", lspconfig and vim.list_contains(lspconfig.cmd, "LspRestart"))
check("mason.nvim from mason-org", lsp["mason-org/mason.nvim"] ~= nil)
check("no mason-lspconfig", lsp["mason-org/mason-lspconfig.nvim"] == nil)

local conform = specs("editor.format")["stevearc/conform.nvim"]
check("editor.format owns the conform config", conform and type(conform.config) == "function")
check(
  "format on save is a setting, off by default",
  conform
    and type(conform.opts.format_on_save) == "function"
    and conform.opts.format_on_save(0) == nil
    and conform.opts.format_after_save == nil
)
check("falls back to the language server", conform and conform.opts.default_format_opts.lsp_format == "fallback")

local completion = specs("editor.completion")
check("nvim-cmp loads in Insert mode", completion["hrsh7th/nvim-cmp"].event == "InsertEnter")
check("LuaSnip is a dependency", vim.list_contains(completion["hrsh7th/nvim-cmp"].dependencies, "L3MON4D3/LuaSnip"))
check(
  "no icons in the menu",
  not vim.list_contains(completion["hrsh7th/nvim-cmp"].dependencies, "onsails/lspkind.nvim")
)
check("capabilities only when editor.lsp is on", completion["neovim/nvim-lspconfig"].optional == true)

for _, id in ipairs({ "editor.lsp", "editor.format" }) do
  for _, key in ipairs(modules.get(id).keys) do
    check(id .. " " .. key[2] .. " has an action", key[3] ~= nil)
  end
end

local snippets = vim.fn.glob(vim.fn.getcwd() .. "/snippets/*.snippets", true, true)
check("seven snippet files", #snippets == 7, #snippets)

vim.fn.delete(dir, "rf")
