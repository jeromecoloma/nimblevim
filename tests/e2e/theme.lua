local t = require("e2e.helper")

local ok, pending = t.wait_lazy()
t.check("lazy.nvim has nothing left to install", ok, pending)

t.check("colour scheme is tokyonight moon", vim.g.colors_name == "tokyonight-moon", vim.g.colors_name)
t.check("tokyonight loads before Nimble Vim", require("lazy.core.config").plugins["tokyonight.nvim"].priority > 10000)

local function hex(n)
  return n and ("#%06x"):format(n)
end
local spell = vim.api.nvim_get_hl(0, { name = "SpellBad" })
t.check("SpellBad keeps the tweaked undercurl", spell.undercurl and hex(spell.sp) == "#7f3a43", vim.inspect(spell))

local util = require("tokyonight.util")
local c = require("tokyonight.colors").setup({ style = "moon" })
local statusline = vim.api.nvim_get_hl(0, { name = "StatusLine" })
t.check(
  "StatusLine has the tweaked background",
  hex(statusline.bg) == util.darken(c.bg_dark, 0.85, "#000000") and hex(statusline.bg) == "#1a1b29",
  vim.inspect(statusline)
)
local inactive = vim.api.nvim_get_hl(0, { name = "BufferlineInactive" })
t.check("BufferlineInactive is defined for the tabs", hex(inactive.bg) == c.bg_dark, vim.inspect(inactive))
