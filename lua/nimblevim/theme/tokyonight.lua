-- tokyonight (moon) with the user's tweaks: the "tokyonight" choice of the theme setting.
local M = {}

M.colorscheme = "tokyonight"

local function on_colors(colors)
  colors.gitSigns = {
    add = colors.teal,
    change = colors.purple,
    delete = colors.red,
  }
end

local function on_highlights(hl, c)
  local util = require("tokyonight.util")
  local prompt = "#2d3149"
  local darkest = util.darken(c.bg_dark, 0.85, "#000000")

  hl.BufferlineInactive = {
    bg = c.bg_dark,
  }
  hl.BufferlineActiveSeparator = {
    bg = c.bg,
    fg = darkest,
  }
  hl.BufferlineInactiveSeparator = {
    bg = c.bg_dark,
    fg = darkest,
  }

  hl.NeoTreeFileNameOpened = {
    fg = c.orange,
  }

  hl.GitSignsCurrentLineBlame = {
    fg = c.fg_gutter,
  }

  -- Tabs
  hl.TabActive = {
    bg = c.bg,
  }
  hl.TabActiveSeparator = {
    bg = c.bg,
    fg = darkest,
  }
  hl.TabInactive = {
    bg = c.bg_dark,
  }
  hl.TabInactiveSeparator = {
    bg = c.bg_dark,
    fg = darkest,
  }

  hl.SidebarTabActive = {
    bg = c.bg_dark,
  }
  hl.SidebarTabActiveSeparator = {
    bg = c.bg_dark,
    fg = darkest,
  }
  hl.SidebarTabInactive = {
    bg = util.darken(c.bg_dark, 0.75, "#000000"),
    fg = c.comment,
  }
  hl.SidebarTabInactiveSeparator = {
    bg = util.darken(c.bg_dark, 0.75, "#000000"),
    fg = darkest,
  }

  hl.StatusLine = {
    bg = darkest,
    fg = c.fg_dark,
  }
  hl.StatusLineComment = {
    bg = darkest,
    fg = c.comment,
  }

  hl.LineNrAbove = {
    fg = c.fg_gutter,
  }
  hl.LineNr = {
    fg = util.lighten(c.fg_gutter, 0.7),
  }
  hl.LineNrBelow = {
    fg = c.fg_gutter,
  }

  hl.MsgArea = {
    bg = darkest,
  }

  -- Spelling
  hl.SpellBad = {
    undercurl = true,
    sp = "#7F3A43",
  }

  -- Telescope
  hl.TelescopeNormal = {
    bg = c.bg_dark,
    fg = c.fg_dark,
  }
  hl.TelescopeBorder = {
    bg = c.bg_dark,
    fg = c.bg_dark,
  }
  hl.TelescopePromptNormal = {
    bg = prompt,
  }
  hl.TelescopePromptBorder = {
    bg = prompt,
    fg = prompt,
  }
  hl.TelescopePromptTitle = {
    bg = c.bg,
    fg = c.fg_dark,
  }
  hl.TelescopePreviewTitle = {
    bg = c.bg_dark,
    fg = c.bg_dark,
  }
  hl.TelescopeResultsTitle = {
    bg = c.bg_dark,
    fg = c.bg_dark,
  }

  -- The floating terminal's box
  hl.NimbleTerm = {
    bg = prompt,
  }

  -- Window borders (ui/frame.lua): the line, on the colour behind the window, which is the editor
  -- or the editor through the backdrop (NimbleBackdrop, NormalFloat at the frame's blend).
  local frame = require("nimblevim.ui.frame")
  local function behind(blend)
    return util.blend(c.bg_float, 1 - blend / 100, c.bg)
  end
  hl.NimbleFrameBorder = { fg = c.border_highlight, bg = c.bg }
  hl.NimbleFrameBorderDim = { fg = c.border_highlight, bg = behind(frame.blend) }
  hl.NimbleFrameBorderDeep = { fg = c.border_highlight, bg = behind(frame.dialog_blend) }
  hl.NimblePanelBorder = { fg = c.border_highlight, bg = c.bg }

  -- Copilot
  hl.CopilotSuggestion = {
    fg = c.comment,
  }

  -- The scrollbar, as the completion menu's.
  hl.NimbleScrollTrack = { link = "PmenuSbar" }
  hl.NimbleScrollThumb = { link = "PmenuThumb" }

  -- Multi-cursor and its menu's key heads; tokyonight has none of its own.
  hl.MultiCursor = {
    fg = c.fg,
    bg = c.bg_visual,
  }
  hl.MultiCursorMain = {
    fg = c.bg,
    bg = c.magenta,
    bold = true,
  }
  hl.MultiCursorCursor = {
    fg = c.bg,
    bg = c.comment,
  }
  hl.MultiCursorMainCursor = {
    fg = c.bg,
    bg = c.fg,
  }
  hl.HydraRed = { fg = c.red, bold = true }
  hl.HydraBlue = { fg = c.blue, bold = true }
  hl.HydraAmaranth = { fg = c.red1, bold = true }
  hl.HydraTeal = { fg = c.teal, bold = true }
  hl.HydraPink = { fg = c.magenta, bold = true }

  -- NvimTree
  hl.NvimTreeIndentMarker = {
    fg = c.bg_highlight,
  }
  hl.NvimTreeOpenedFile = {
    fg = c.fg,
    bold = true,
  }
  hl.NvimTreeNormal = {
    bg = darkest,
  }
  hl.NvimTreeNormalNC = {
    bg = darkest,
  }
  hl.NvimTreeWinSeparator = {
    fg = darkest,
    bg = darkest,
  }
end

-- Its priority is above nimblevim's, so it loads first and lua/user/options.lua can still pick another scheme.
function M.spec()
  return {
    "folke/tokyonight.nvim",
    lazy = false,
    priority = 20000,
    opts = {
      style = "moon",
      on_colors = on_colors,
      on_highlights = on_highlights,
    },
    config = function(_, opts)
      require("tokyonight").setup(opts)
      vim.cmd.colorscheme(M.colorscheme)
    end,
  }
end

return M
