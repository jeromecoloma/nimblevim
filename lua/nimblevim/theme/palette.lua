-- The Nimble colours, by role. The drawn ones are exact values from the design; the few tones that
-- are not drawn are mixed from them, so the set stays one family. require("nimblevim.theme").color
-- reads a role under either scheme.
local function hex(c)
  return tonumber(c:sub(2, 3), 16), tonumber(c:sub(4, 5), 16), tonumber(c:sub(6, 7), 16)
end

-- a over b: amount 1 is a, 0 is b.
local function mix(a, b, amount)
  local ar, ag, ab = hex(a)
  local br, bg, bb = hex(b)
  local function ch(x, y)
    return math.floor(x * amount + y * (1 - amount) + 0.5)
  end
  return ("#%02x%02x%02x"):format(ch(ar, br), ch(ag, bg), ch(ab, bb))
end

local p = {
  -- Backgrounds
  bg = "#19212f", -- editor, window bar, the current tab
  bg_deep = "#141b27", -- top bar, split bands, command line, side bars, input fields, diff lines
  bg_raised = "#212b3c", -- the popup menu, inline code, folded lines
  band = "#1f2838", -- the current line, gutter included
  selection = "#2a3a52", -- Visual, the selected row of any list, search matches
  backdrop = "#0e131c", -- float shadows

  -- Lines
  border = "#55627a", -- border of windows over the editor and the panel
  rule = "#35425a", -- rules above key rows, dividers
  guide = "#4a5a78", -- the indent guide

  -- Text
  fg = "#d6deeb", -- text
  fg_bright = "#e2e8f1", -- titles, the current tab, selected rows
  muted = "#8c99ae", -- comments, quiet text that still carries meaning
  gutter = "#7d8a9f", -- line numbers
  operator = "#b5bfd0", -- operators and punctuation

  -- Accents and syntax
  leaf = "#8fd694", -- strings, the leaf: where you are, added
  func = "#7fb4ff", -- functions and methods
  keyword = "#b69cff", -- keywords
  type = "#6fd7e3", -- types, modules, key names
  key_bright = "#9be5ee", -- key names on a selected row
  param = "#ebc3b5", -- parameters, jump labels
  property = "#7fd7bc", -- fields and properties
  number = "#ffd479", -- numbers, warnings, changed, the text of search matches
  error = "#ff7a85", -- errors, deleted
  constant = "#ffa77f", -- constants, builtins, things to look at
}

-- Old names kept where the meaning holds.
p.cursor_line = p.band
p.line = p.rule -- separators, dividers
p.add_bg = p.bg_deep -- an added line, its text in the added colour
p.delete_bg = p.bg_deep -- a deleted line, its text in the deleted colour
p.diff_add = p.add_bg
p.diff_delete = p.delete_bg
p.search = p.selection

-- Quieter text, mixed on the editor background.
p.muted2 = mix(p.muted, p.bg, 0.85) -- secondary labels, table rows (4:1)
p.muted3 = mix(p.muted, p.bg, 0.75) -- inlay hints, unused code (3:1)
p.faint = mix(p.muted, p.bg, 0.4) -- not text: list chars, non-text, fold fillers

-- Diagnostics.
p.warn = p.number
p.info = p.func
p.hint = p.type
p.ok = p.leaf
p.error_dim = mix(p.error, p.bg, 0.45) -- spelling squiggle
p.error_faded = mix(p.error, p.bg, 0.7) -- error text drawn at 70% opacity
p.error_bg = mix(p.error, p.bg, 0.1)
p.warn_bg = mix(p.warn, p.bg, 0.1)
p.info_bg = mix(p.info, p.bg, 0.1)
p.hint_bg = mix(p.hint, p.bg, 0.1)
p.ok_bg = mix(p.ok, p.bg, 0.1)

-- Git: marks; a changed line is on the deep background as an added one, the changed text in it on
-- a tint no drawing shows.
p.git_add = p.leaf
p.git_change = p.number
p.git_delete = p.error
p.diff_change = p.bg_deep
p.diff_text = mix(p.git_change, p.bg, 0.15)

-- More backgrounds that are not drawn.
p.reference = mix(p.selection, p.bg, 0.6) -- other uses of the word under the cursor
p.backdrop_dim = mix(p.backdrop, p.bg, 0.6) -- the editor seen through backdrop at 0.6
p.backdrop_deep = mix(p.backdrop, p.bg, 0.88) -- the same at 0.88
p.gutter_bg = p.bg_deep -- the line-number gutter, in the bar colour
p.gutter_edge = mix(p.rule, p.bg, 0.1) -- its right-edge rule, one shade over the editor (#1c2433)

-- p.mix(a, b, amount) for a shade of your own; kept out of pairs(p), which holds only colours.
return setmetatable(p, { __index = { mix = mix } })
