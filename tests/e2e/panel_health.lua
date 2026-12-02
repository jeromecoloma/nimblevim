-- The Health tab in a real session: real tools, real plugin clones, lazy.nvim's own update check.
local t = require("e2e.helper")

t.check("lazy.nvim has nothing left to install", t.wait_lazy(300000))
vim.o.columns, vim.o.lines = 160, 45
local health = require("nimblevim.health")
local panel = require("nimblevim.panel")
local wanted = require("nimblevim.util.mason").wanted()
t.check("running modules want tools", #wanted > 0)
for _, name in ipairs(wanted) do
  t.check("Mason has installed " .. name, t.wait_mason(name))
end

local icons = require("nimblevim.ui.icons")
-- The tab's lines with the icons that carry meaning as plain marks, the others left out.
local MARKS = {
  ["chevron.closed"] = "▸",
  ["chevron.open"] = "▾",
  ["mark.present"] = "●",
  ["mark.absent"] = "○",
  ["diagnostic.warning"] = "!",
}
local function plain(line)
  for name, m in pairs(MARKS) do
    line = line:gsub(vim.pesc(icons.get(name).glyph), m)
  end
  return (line:gsub("[\238\239\243][\128-\191]+ ", ""))
end
local function lines()
  return vim.tbl_map(plain, panel.lines())
end
local function find(pattern)
  for i, line in ipairs(lines()) do
    if line:find(pattern) then
      return i, line
    end
  end
end
local function text()
  return table.concat(lines(), "\n")
end
local function footer()
  return panel.footer()
end
-- Every category open, so its rows show.
local function open_all()
  for i, l in ipairs(lines()) do
    if vim.startswith(l, "  ▸ ") then
      vim.api.nvim_win_set_cursor(panel.info().win, { i, 0 })
      panel.press("<CR>")
      return open_all()
    end
  end
end
-- The details of the row at i, as the pane beside the list shows them.
local function details_at(i)
  vim.api.nvim_win_set_cursor(panel.info().win, { i, 0 })
  vim.api.nvim_exec_autocmds("CursorMoved", { buffer = panel.info().buf })
  return table.concat(panel.details(), "\n")
end

local checks = 0
local commands = require("lazy.view.commands").commands
local real_check = require("lazy.manage").check
require("lazy.manage").check = function(...)
  checks = checks + 1
  return real_check(...)
end

t.keys(",m")
t.keys("5")
t.check(",m then 5 opens Health", panel.is_open() and panel.info().tab == "health")
open_all()
for _, name in ipairs(wanted) do
  t.check(name .. " is all good, under Tools", find("^      ● " .. vim.pesc(name) .. "$") ~= nil, text())
end
-- i on a missing tool installs it: prettier is uninstalled through Mason first.
local registry = require("mason-registry")
local gone = false
registry.get_package("prettier"):uninstall({}, function()
  gone = true
end)
t.check(
  "prettier is uninstalled",
  t.wait(30000, function()
    return gone and not registry.is_installed("prettier")
  end)
)
t.keys("r")
local row = find("^    prettier%s+! missing$")
t.check("a removed tool reads missing", row ~= nil, text())
t.check("its details say i installs it", details_at(row):find("i installs it", 1, true), details_at(row))
vim.api.nvim_win_set_cursor(panel.info().win, { row, 0 })
t.keys("i")
t.check("i starts Mason", (panel.info().message or ""):find("Installing prettier", 1, true), panel.info().message)
t.check("Mason installs it", t.wait_mason("prettier"))
t.check(
  "the row and the message follow",
  t.wait(5000, function()
    return find("^      ● prettier$") ~= nil and panel.info().message == "prettier is installed"
  end),
  (panel.info().message or "") .. "\n" .. text()
)
t.check("git is found on PATH", find("^      ● git$") ~= nil, text())
local cc = find("^      ● C compiler$")
t.check(
  "the C compiler is checked for the syntax module",
  cc and details_at(cc):find("Syntax and text objects", 1, true),
  cc and details_at(cc)
)

t.check(
  "the plugins' history is read in the background",
  t.wait(30000, function()
    return not health.scanning()
      and (find("Plugins gone qui%S*%s+!? ?%d+ of %d+") ~= nil or find("Plugins gone qui%S*%s+!? ?none of") ~= nil)
  end),
  text()
)
open_all()
local quiet = { "bufferline.nvim", "noice.nvim", "nvim-notify", "nvim-window-picker", "nvim-emmet" }
local Config = require("lazy.core.config")
for _, name in ipairs(quiet) do
  if Config.plugins[name] then
    local row = find("^      %S+ " .. vim.pesc(name) .. "%s+%d%d%d%d%-%d%d%-%d%d$")
    t.check(name .. " is listed as quiet, with its date", row ~= nil, text())
  end
end
-- Which quiet plugins are left depends on the modules; check the first one that is.
local listed = vim.iter(quiet):find(function(name)
  return Config.plugins[name] ~= nil
end)
local owner = ({ ["bufferline.nvim"] = "editor.buffers", ["noice.nvim"] = "ui.messages" })[listed]
if owner then
  local bl = details_at((find("^      %S+ " .. vim.pesc(listed) .. " ")))
  local mod_name = require("nimblevim.modules").get(owner).name
  t.check(listed .. " names the module that brings it in", bl:find(mod_name, 1, true), bl)
end
if Config.plugins["nvim-window-picker"] then
  local wp = details_at((find("^      %S+ nvim%-window%-picker ")))
  t.check("a dependency names its parent's module", wp:find("File tree", 1, true), wp)
end

local upd = find("^    Plugin updates%s+! not checked$")
t.check("updates are not checked on open", upd and details_at(upd):find("u checks now", 1, true), text())
t.check("nothing was fetched on open", checks == 0)
t.keys("gg")
t.check("footer offers u", footer():find("u check updates", 1, true), footer())

t.keys("u")
t.check("u starts lazy.nvim's check", checks == 1 and health.updates_state().state == "running")
t.check("the row reads checking", find("^    Plugin updates%s+checking$") ~= nil, text())
t.check(
  "the check finishes",
  t.wait(180000, function()
    return health.updates_state().state == "done"
  end, 200)
)
t.check(
  "the tab shows the result",
  t.wait(2000, function()
    return find("^    Plugin updates%s+!? ?%d+ updates?$") ~= nil or find("^    Plugin updates%s+up to date$") ~= nil
  end),
  text()
)
local count = #health.updates_state().names
if count > 0 then
  t.keys("gg")
  t.check("footer offers U", footer():find("U update all", 1, true), footer())
end

-- U opens :Lazy update; stubbed so the test does not change the plugins.
local real_update = commands.update
local asked
commands.update = function(opts)
  asked = opts or {}
end
t.keys("U")
commands.update = real_update
t.check("U runs :Lazy update", asked ~= nil)
t.check("and closes the panel", not panel.is_open())

vim.cmd("silent checkhealth nimblevim")
local report = table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), "\n")
for _, want in ipairs({
  "Nimble Vim",
  "Tools",
  "Programs on your PATH",
  "Plugin updates",
  "Gone quiet",
  listed,
}) do
  t.check(":checkhealth nimblevim shows " .. want, report:find(want, 1, true), report)
end
t.check(":checkhealth lists the installed tools", report:find("intelephense: installed", 1, true), report)
