-- The Nimble colours, by role. The first twelve are the plan's; every other tone is mixed from them,
-- so the set stays one family. The navy bg is read from the logo and does not change.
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
  bg = "#101a29", -- editor background, the logo navy
  bg_deep = "#0b1320", -- status line, message area, side bars
  bg_raised = "#172438", -- floats, popup menu, folds
  line = "#223250", -- separators, indent guides, borders
  fg = "#d6deeb", -- text
  muted = "#7c8ba3", -- comments, quiet text that still carries meaning
  leaf = "#8fd694", -- strings, the leaf
  func = "#7fb4ff", -- functions and methods
  keyword = "#b69cff", -- keywords
  type = "#6fd7e3", -- types, classes, specials
  number = "#ffd479", -- numbers, booleans
  error = "#ff7a85", -- errors
}

-- Text levels.
p.fg_bright = mix(p.fg, "#ffffff", 0.3) -- titles, emphasis
p.muted2 = mix(p.muted, p.bg, 0.85) -- quieter text: secondary labels, table rows (4:1)
p.muted3 = mix(p.muted, p.bg, 0.75) -- quietest text: inlay hints, unused code (3:1)
p.gutter = mix(p.muted, p.bg, 0.5) -- relative line numbers: dim, as in the tokyonight tweaks
p.faint = mix(p.muted, p.bg, 0.4) -- not text: list chars, non-text, fold fillers

-- More syntax.
p.constant = mix(p.number, p.error, 0.5) -- constants, builtins, escapes
p.param = mix(p.constant, p.fg, 0.5) -- parameters
p.property = mix(p.leaf, p.type, 0.5) -- fields and properties: teal
p.operator = mix(p.fg, p.muted, 0.55) -- operators and punctuation

-- Diagnostics.
p.warn = p.constant
p.info = p.func
p.hint = p.type
p.ok = p.leaf
p.error_dim = mix(p.error, p.bg, 0.45) -- spelling squiggle
p.error_bg = mix(p.error, p.bg, 0.1)
p.warn_bg = mix(p.warn, p.bg, 0.1)
p.info_bg = mix(p.info, p.bg, 0.1)
p.hint_bg = mix(p.hint, p.bg, 0.1)
p.ok_bg = mix(p.ok, p.bg, 0.1)

-- Git: signs, then diff backgrounds.
p.git_add = mix(p.leaf, p.type, 0.5) -- teal, as in the tokyonight tweaks
p.git_change = p.keyword
p.git_delete = p.error
p.diff_add = mix(p.git_add, p.bg, 0.15)
p.diff_change = mix(p.git_change, p.bg, 0.12)
p.diff_delete = mix(p.git_delete, p.bg, 0.15)
p.diff_text = mix(p.git_change, p.bg, 0.3)

-- Backgrounds that text sits on.
p.selection = mix(p.func, p.bg, 0.2)
p.search = mix(p.number, p.bg, 0.4)
p.cursor_line = mix(p.line, p.bg, 0.35)

-- p.mix(a, b, amount) for a shade of your own; kept out of pairs(p), which holds only colours.
return setmetatable(p, { __index = { mix = mix } })
