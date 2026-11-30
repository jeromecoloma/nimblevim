-- editor.lsp saved as off while the language modules, on by default, need it: it still runs, the
-- start says so once, and code that asks whether it runs looks at this session, not nimble.json.
local t = require("e2e.helper")

t.check("lazy.nvim has nothing left to install", t.wait_lazy(300000))
local modules = require("nimblevim.modules")
local messages = vim.api.nvim_exec2("messages", { output = true }).output
t.check(
  "the start says editor.lsp stays on",
  messages:find("editor.lsp is off in nimble.json but stays on: lang.", 1, true) ~= nil,
  messages
)
t.check("editor.lsp is saved as off", not modules.is_on("editor.lsp"))
t.check("but it runs", modules.running("editor.lsp"))
t.check("so mason.nvim is in the plugin list", require("lazy.core.config").plugins["mason.nvim"] ~= nil)

-- With the tree-sitter command missing, parsers wait for Mason to install it instead of giving up.
local ts = require("nimblevim.util.treesitter")
local nts = require("nvim-treesitter")
local cli, installed = ts.cli, nts.get_installed
local notes = {}
local notify = vim.notify
vim.notify = function(msg, ...)
  notes[#notes + 1] = msg
  return notify(msg, ...)
end
ts.cli = function()
  return false
end
nts.get_installed = function()
  return {}
end
ts.install({ "lua" })
vim.wait(300)
ts.cli, nts.get_installed, vim.notify = cli, installed, notify
t.check("parsers wait for Mason's tree-sitter-cli", not vim.iter(notes):any(function(msg)
  return msg:find("Switch on editor.lsp", 1, true) ~= nil
end), vim.inspect(notes))
