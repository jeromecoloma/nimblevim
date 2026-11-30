local t = require("e2e.helper")

local root = vim.fs.normalize(t.root)
local home = vim.fs.normalize(vim.env.HOME)
local function inside(path)
  path = vim.fs.normalize(path)
  return vim.startswith(path, root .. "/"), path
end

for _, kind in ipairs({ "config", "data", "state", "cache" }) do
  local ok, path = inside(vim.fn.stdpath(kind))
  t.check("stdpath " .. kind .. " is under the e2e root", ok, path)
end
t.check("not the real config", vim.fn.stdpath("config") ~= home .. "/.config/nimble", vim.fn.stdpath("config"))
t.check("not the real data", vim.fn.stdpath("data") ~= home .. "/.local/share/nimble", vim.fn.stdpath("data"))
t.check("not the real state", vim.fn.stdpath("state") ~= home .. "/.local/state/nimble", vim.fn.stdpath("state"))
t.check("config is the copied starter", vim.fn.filereadable(vim.fn.stdpath("config") .. "/init.lua") == 1)
t.check("nimble.json is the copy's", inside(require("nimblevim.state").path()), require("nimblevim.state").path())

local ok, pending = t.wait_lazy()
t.check("lazy.nvim has nothing left to install", ok, pending)
local lazy = require("lazy.core.config")
t.check("lazy.nvim runs from the e2e root", inside(lazy.me or ""), lazy.me)

local plugin = lazy.plugins.nimblevim
t.check("nimblevim is a lazy plugin", plugin ~= nil)
t.check("nimblevim is loaded", plugin._.loaded ~= nil and package.loaded.nimblevim ~= nil)
t.check("nimblevim comes from this checkout", vim.fs.normalize(plugin.dir) == vim.fs.normalize(t.repo), plugin.dir)
t.check("Nimble commands exist", vim.fn.exists(":NimbleOn") == 2 and vim.fn.exists(":NimbleKeys") == 2)
t.check("VeryLazy has fired", vim.g.did_very_lazy == true)

-- :edit of a file that does not exist yet loads nvim-lspconfig on BufNewFile, before its filetype
-- is detected. A text file, so that no language server starts.
local new = vim.fn.stdpath("cache") .. "/smoke-new.txt"
vim.fn.delete(new)
t.check("nvim-lspconfig is not loaded yet", lazy.plugins["nvim-lspconfig"]._.loaded == nil)
t.edit(new)
t.check(
  "a new file gets its filetype",
  t.wait(2000, function()
    return vim.bo.filetype == "text"
  end),
  vim.bo.filetype
)

local file = vim.fn.stdpath("cache") .. "/smoke.txt"
vim.fn.writefile({ "one" }, file)
t.edit(file)
t.keys("yyp")
t.check("keys run as typed", vim.deep_equal(vim.api.nvim_buf_get_lines(0, 0, -1, false), { "one", "one" }))
t.keys(",v")
t.check("core key works", vim.api.nvim_buf_line_count(0) == 3, vim.api.nvim_buf_line_count(0))
