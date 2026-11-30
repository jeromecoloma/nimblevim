-- lang.php switched on mid-session with :NimbleOn. Its server, formatter and parsers reach
-- nvim-lspconfig, conform and nvim-treesitter, which are already loaded, without a restart.
-- live.json starts with lang.php off.
local t = require("e2e.helper")

vim.lsp.handlers["window/showMessageRequest"] = function()
  return vim.NIL
end
vim.o.swapfile = false

local messages = {}
local notify = vim.notify
vim.notify = function(msg, ...)
  messages[#messages + 1] = msg
  return notify(msg, ...)
end

local Config = require("lazy.core.config")
local modules = require("nimblevim.modules")

t.check("lazy.nvim has nothing left to install", t.wait_lazy(300000))
t.check("lang.php is off at start", not modules.is_on("lang.php"))
t.check("blade-nav is not known to lazy at start", Config.plugins["blade-nav.nvim"] == nil)

local dir = vim.fs.joinpath(vim.fn.stdpath("cache"), "live-php")
vim.fn.delete(dir, "rf")
vim.fn.mkdir(dir .. "/app", "p")
vim.fn.writefile({ '{ "name": "nimble/live", "require": {} }' }, dir .. "/composer.json")
vim.fn.writefile({ "notes" }, dir .. "/notes.txt")
local MESSY = {
  "<?php",
  "",
  "namespace App;",
  "",
  "class Hello",
  "{",
  "public function greet(string $name): string",
  "{",
  "return 'Hello '.$name;",
  "}",
  "}",
}
vim.fn.writefile(MESSY, dir .. "/app/Open.php")
vim.fn.writefile(MESSY, dir .. "/app/Later.php")

-- The owners load as they would in a session: a file read, a format.
t.edit(dir .. "/notes.txt")
require("conform")
for _, name in ipairs({ "nvim-lspconfig", "conform.nvim", "nvim-treesitter" }) do
  t.check(name .. " is loaded before the switch-on", Config.plugins[name]._.loaded ~= nil)
end
t.check("no PHP formatter before", require("conform").formatters_by_ft.php == nil)

local open = t.edit(dir .. "/app/Open.php")
t.check("an open PHP file has no server before", #vim.lsp.get_clients({ bufnr = open }) == 0)

local ts = require("nimblevim.util.treesitter")
local asked = {}
local install = ts.install
ts.install = function(langs)
  vim.list_extend(asked, langs or {})
  return install(langs)
end

vim.cmd("NimbleOn lang.php")
t.check(
  ":NimbleOn lang.php finishes live",
  vim.list_contains(messages, "Nimble Vim: lang.php is on"),
  vim.inspect(messages)
)
t.check("lang.php is on", modules.is_on("lang.php"))
t.check("blade-nav is loaded", (Config.plugins["blade-nav.nvim"] or { _ = {} })._.loaded ~= nil)
t.check("the php parser is asked for", vim.list_contains(asked, "php"), vim.inspect(asked))
t.check("the blade parser is asked for", vim.list_contains(asked, "blade"), vim.inspect(asked))
t.check(
  "Pint is the PHP formatter",
  vim.deep_equal(require("conform").formatters_by_ft.php, { "pint" }),
  vim.inspect(require("conform").formatters_by_ft.php)
)
t.check("Intelephense is enabled", vim.lsp.is_enabled("intelephense"))

for _, name in ipairs({ "intelephense", "pint" }) do
  t.check("Mason installs " .. name, t.wait_mason(name, 300000))
end
t.check(
  "the php parser is installed",
  t.wait(300000, function()
    return vim.list_contains(require("nvim-treesitter").get_installed("parsers"), "php")
  end, 500)
)

local function intelephense(buf)
  return t.wait(60000, function()
    local c = vim.lsp.get_clients({ bufnr = buf, name = "intelephense" })[1]
    return c and c.initialized and c
  end, 200) and vim.lsp.get_clients({ bufnr = buf, name = "intelephense" })[1]
end

local client = intelephense(open)
t.check("Intelephense attaches to the PHP file that was already open", client ~= nil)
t.check("its root is the composer.json folder", client and client.root_dir == dir, client and client.root_dir)

local later = t.edit(dir .. "/app/Later.php")
client = intelephense(later)
t.check("Intelephense attaches to a PHP file opened after", client ~= nil)
t.check(
  "PHP highlighting is on",
  t.wait(30000, function()
    return vim.treesitter.highlighter.active[later] ~= nil
  end)
)

local names = vim.tbl_map(function(f)
  return f.name
end, (require("conform").list_formatters_to_run(later)))
t.check("Pint runs on <leader>f", vim.deep_equal(names, { "pint" }), vim.inspect(names))
t.keys("<leader>f")
t.check(
  "<leader>f formats with Pint",
  t.wait(60000, function()
    return vim.api.nvim_buf_get_lines(later, 6, 7, false)[1] == "    public function greet(string $name): string"
  end, 200),
  table.concat(vim.api.nvim_buf_get_lines(later, 0, -1, false), "\n")
)
