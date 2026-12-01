-- The theme setting in a real session: Nimble by default, with tokyonight neither downloaded nor
-- loaded; the Settings tab switches to tokyonight (its tweaks intact) and back, live, and each
-- choice is the only scheme the next start sets before VimEnter.
local t = require("e2e.helper")

local ok, pending = t.wait_lazy(300000)
t.check("lazy.nvim has nothing left to install", ok, pending)
local Config = require("lazy.core.config")
local panel = require("nimblevim.panel")
local state = require("nimblevim.state")

local function hex(n)
  return n and ("#%06x"):format(n)
end
local function hl(name)
  return vim.api.nvim_get_hl(0, { name = name, link = false })
end

t.check("the default scheme is nimble", vim.g.colors_name == "nimble", vim.g.colors_name)
t.check("Normal has the editor background", hex(hl("Normal").bg) == "#19212f", vim.inspect(hl("Normal")))
t.check("tokyonight is not in the plugin list", Config.plugins["tokyonight.nvim"] == nil)
t.check("tokyonight is not loaded", package.loaded["tokyonight"] == nil)

local function row(label)
  for i, line in ipairs(panel.lines()) do
    if line:match("^   " .. vim.pesc(label) .. "  ") then
      return i, line
    end
  end
end
local function press(label, keys)
  local i = row(label)
  t.check("the " .. label .. " row is shown", i ~= nil, vim.inspect(panel.lines()))
  vim.api.nvim_win_set_cursor(panel.info().win, { i, 0 })
  t.keys(keys)
  local _, line = row(label)
  return line
end
local function message()
  return (panel.info() or {}).message or ""
end

-- Starts Nimble Vim again on this root and returns what it saw: the schemes set before VimEnter.
local function next_start(name)
  local dir = vim.fn.stdpath("cache") .. "/theme"
  vim.fn.mkdir(dir, "p")
  local result = dir .. "/" .. name .. ".json"
  vim.fn.delete(result)
  local probe = dir .. "/probe.lua"
  vim.fn.writefile({
    "vim.fn.writefile({ vim.json.encode({",
    "  schemes = vim.g.theme_probe_schemes or {},",
    "  at_vimenter = vim.g.theme_probe_at_vimenter,",
    "  colors_name = vim.g.colors_name,",
    "  tokyonight_loaded = package.loaded['tokyonight'] ~= nil,",
    "  statusline_bg = ('#%06x'):format(vim.api.nvim_get_hl(0, { name = 'StatusLine' }).bg or 0),",
    "}) }, " .. vim.inspect(result) .. ")",
    "vim.cmd('qall!')",
  }, probe)
  local res = vim
    .system({
      "nvim",
      "--headless",
      "--cmd",
      "let g:theme_probe_schemes = []",
      "--cmd",
      "autocmd ColorScheme * call add(g:theme_probe_schemes, expand('<amatch>'))",
      "--cmd",
      "autocmd VimEnter * ++once let g:theme_probe_at_vimenter = copy(g:theme_probe_schemes)"
        .. " | lua vim.schedule(function() dofile("
        .. vim.inspect(probe)
        .. ") end)",
    }, { stdin = false })
    :wait(120000)
  t.check(name .. ": the next start exits", res.code == 0, res.code .. " " .. (res.stderr or ""))
  local read_ok, got = pcall(function()
    return vim.json.decode(table.concat(vim.fn.readfile(result), "\n"))
  end)
  t.check(name .. ": the next start reports", read_ok, got)
  return got
end

local first = next_start("nimble")
t.check(
  "a start on the default sets only nimble, before VimEnter",
  vim.deep_equal(first.at_vimenter, { "nimble" }) and vim.deep_equal(first.schemes, { "nimble" }),
  vim.inspect(first)
)

-- Switch to tokyonight from the Settings tab.
t.keys(",m3")
t.check(",m then 3 shows Settings", panel.is_open() and panel.info().tab == "settings")
local _, line = row("Colour theme")
t.check("Colour theme shows nimble (default)", line and line:match("Colour theme%s+nimble$") ~= nil, line)
line = press("Colour theme", "<Space>")
t.check("Space makes it tokyonight, in use now", line and line:match("Colour theme%s+tokyonight$") ~= nil, line)
t.check("the message says so", message() == "Colour theme is tokyonight, in use now", message())
t.check("saved", vim.tbl_get(state.read(), "settings", "core", "theme") == "tokyonight", vim.inspect(state.read()))
t.check("the scheme is tokyonight moon", vim.g.colors_name == "tokyonight-moon", vim.g.colors_name)
t.check("tokyonight is installed", Config.plugins["tokyonight.nvim"] and Config.plugins["tokyonight.nvim"]._.installed)
t.check("tokyonight loads before Nimble Vim", Config.plugins["tokyonight.nvim"].priority > 10000)

local spell = hl("SpellBad")
t.check("SpellBad keeps the tweaked undercurl", spell.undercurl and hex(spell.sp) == "#7f3a43", vim.inspect(spell))
local util = require("tokyonight.util")
local c = require("tokyonight.colors").setup({ style = "moon" })
local statusline = hl("StatusLine")
t.check(
  "StatusLine has the tweaked background",
  hex(statusline.bg) == util.darken(c.bg_dark, 0.85, "#000000") and hex(statusline.bg) == "#1a1b29",
  vim.inspect(statusline)
)
t.check("BufferlineInactive is defined for the tabs", hex(hl("BufferlineInactive").bg) == c.bg_dark)
t.check("the panel keeps its colours", hl("NimblePanelKey").fg ~= nil, vim.inspect(hl("NimblePanelKey")))
local editor = hex(hl("Normal").bg)
local ok_border, bad_border = t.border(t.outer(panel.info().frame), c.border_highlight, editor)
t.check("the panel's border is tokyonight's line on the editor behind it", ok_border, bad_border)
t.check(
  "a frame's border on the editor seen through the backdrop",
  hex(hl("NimbleFrameBorderDim").bg) == util.blend(c.bg_float, 0.6, c.bg) and hex(hl("NimbleFrameBorder").bg) == editor,
  vim.inspect(hl("NimbleFrameBorderDim"))
)
t.keys("q")

local second = next_start("tokyonight")
t.check(
  "after a restart tokyonight is the only scheme, set before VimEnter",
  vim.deep_equal(second.at_vimenter, { "tokyonight" })
    and second.colors_name == "tokyonight-moon"
    and second.statusline_bg == "#1a1b29",
  vim.inspect(second)
)

-- And back.
t.keys(",m3")
line = press("Colour theme", "<Space>")
t.check("Space makes it nimble again, in use now", line and line:match("Colour theme%s+nimble$") ~= nil, line)
t.check("the scheme is nimble", vim.g.colors_name == "nimble", vim.g.colors_name)
t.check("Normal has the editor background again", hex(hl("Normal").bg) == "#19212f", vim.inspect(hl("Normal")))
t.check("nothing is saved for the default", vim.tbl_get(state.read(), "settings", "core", "theme") == nil)
t.keys("q")

local third = next_start("back")
t.check(
  "after a restart nimble is the only scheme and tokyonight is not loaded",
  vim.deep_equal(third.at_vimenter, { "nimble" }) and not third.tokyonight_loaded,
  vim.inspect(third)
)

-- A user's addition (the README's example, from lua/user/options.lua) wins over the plugins'
-- Nimble colours, also when a plugin loads after it, and after :colorscheme nimble.
require("nimblevim.theme").add(function(p)
  return { Comment = { fg = p.muted }, NeoTreeNormal = "Normal" }
end)
local function user_wins()
  return not hl("Comment").italic and vim.api.nvim_get_hl(0, { name = "NeoTreeNormal" }).link == "Normal"
end
t.check("a user's addition applies at once", user_wins(), vim.inspect(hl("Comment")))
vim.api.nvim_exec_autocmds("User", { pattern = "LazyLoad", modeline = false, data = "neo-tree.nvim" })
t.check("and stays when the plugin it colours loads", user_wins(), vim.inspect(hl("NeoTreeNormal")))
vim.cmd.colorscheme("nimble")
t.check("and after :colorscheme nimble", user_wins())
