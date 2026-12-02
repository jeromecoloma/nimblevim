-- Run with: make test
-- The Nimble colour scheme under nvim --clean: it loads, covers Neovim's groups, keeps its contrast
-- rules, sets the terminal colours, and takes groups added with require("nimblevim.theme").add().
local root = vim.fn.getcwd()
vim.opt.rtp:prepend(root)

local function check(name, ok, detail)
  if not ok then
    io.stderr:write("FAIL " .. name .. (detail and (": " .. tostring(detail)) or "") .. "\n")
    os.exit(1)
  end
  io.stdout:write("ok   " .. name .. "\n")
end

local function hex(n)
  return n and ("#%06x"):format(n)
end
local function hl(name)
  return vim.api.nvim_get_hl(0, { name = name, link = false })
end

-- WCAG 2 contrast ratio of two "#rrggbb" colours.
local function luminance(c)
  local function ch(i)
    local v = tonumber(c:sub(i, i + 1), 16) / 255
    return v <= 0.03928 and v / 12.92 or ((v + 0.055) / 1.055) ^ 2.4
  end
  return 0.2126 * ch(2) + 0.7152 * ch(4) + 0.0722 * ch(6)
end
local function contrast(a, b)
  local la, lb = luminance(a), luminance(b)
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05)
end
check("contrast: white on black is 21", math.abs(contrast("#ffffff", "#000000") - 21) < 1e-9)

local defaults = vim.tbl_keys(vim.api.nvim_get_hl(0, {}))

local notes = {}
vim.notify = function(msg)
  notes[#notes + 1] = msg
end

local ok, err = pcall(vim.cmd.colorscheme, "nimble")
check(":colorscheme nimble loads", ok, err)
check("g:colors_name is nimble", vim.g.colors_name == "nimble", vim.g.colors_name)
check("background is dark", vim.o.background == "dark")
check("Normal has the editor background", hex(hl("Normal").bg) == "#19212f", vim.inspect(hl("Normal")))

local p = require("nimblevim.theme.palette")
-- Every colour the drawings use, by role.
local plan = {
  bg = "#19212f",
  bg_deep = "#141b27",
  bg_raised = "#212b3c",
  band = "#1f2838",
  selection = "#2a3a52",
  backdrop = "#0e131c",
  border = "#55627a",
  rule = "#35425a",
  guide = "#4a5a78",
  fg = "#d6deeb",
  fg_bright = "#e2e8f1",
  muted = "#8c99ae",
  gutter = "#7d8a9f",
  operator = "#b5bfd0",
  leaf = "#8fd694",
  func = "#7fb4ff",
  keyword = "#b69cff",
  type = "#6fd7e3",
  key_bright = "#9be5ee",
  param = "#ebc3b5",
  property = "#7fd7bc",
  number = "#ffd479",
  error = "#ff7a85",
  constant = "#ffa77f",
}
for role, colour in pairs(plan) do
  check("palette " .. role .. " is the drawn " .. colour, p[role] == colour, p[role])
end
local same = {
  cursor_line = "band",
  line = "rule",
  add_bg = "bg_deep",
  delete_bg = "bg_deep",
  diff_add = "add_bg",
  diff_delete = "delete_bg",
  diff_change = "bg_deep",
  search = "selection",
  warn = "number",
  git_add = "leaf",
  git_change = "number",
  git_delete = "error",
}
for old, role in pairs(same) do
  check("palette " .. old .. " is " .. role, p[old] == p[role], p[old])
end
check("the backdrop seen over the editor at 0.6", p.backdrop_dim == "#121924", p.backdrop_dim)
check("and through a dialog's at 0.88", p.backdrop_deep == "#0f151e", p.backdrop_deep)
check("error text at 0.7", p.error_faded == "#ba5f6b", p.error_faded)
local bad = {}
for role, colour in pairs(p) do
  if type(colour) ~= "string" or not colour:match("^#%x%x%x%x%x%x$") then
    bad[#bad + 1] = role
  end
end
check("every palette entry is a #rrggbb colour", #bad == 0, table.concat(bad, ", "))
check("p.mix mixes", p.mix("#000000", "#ffffff", 0.5) == "#808080", p.mix("#000000", "#ffffff", 0.5))

-- Every group Neovim defines is set by the scheme, apart from the command-line expression groups
-- that only link to standard ones.
local groups = require("nimblevim.theme.nimble").groups(p)
local missing = {}
for _, name in ipairs(defaults) do
  local d = vim.api.nvim_get_hl(0, { name = name, create = false })
  local skip = name:match("^Nvim") and d.link ~= nil
  if groups[name] == nil and not skip then
    missing[#missing + 1] = name
  end
end
table.sort(missing)
check("no Neovim group is left at its default", #missing == 0, table.concat(missing, ", "))

local unresolved = {}
for name, spec in pairs(groups) do
  if type(spec) == "string" and vim.tbl_isempty(vim.api.nvim_get_hl(0, { name = spec, create = false })) then
    unresolved[#unresolved + 1] = name .. " -> " .. spec
  end
end
check("every link points at a defined group", #unresolved == 0, table.concat(unresolved, ", "))

local function words(text)
  return vim.split(vim.trim(text), "%s+")
end
local function needs(attr, list)
  local out = {}
  for _, name in ipairs(list) do
    if hl(name)[attr] == nil then
      out[#out + 1] = name
    end
  end
  check("these have a " .. attr .. " colour: " .. table.concat(list, " "), #out == 0, table.concat(out, ", "))
end
needs(
  "fg",
  words([[
  Normal NormalFloat FloatBorder FloatTitle Comment String Character Number Boolean Float
  Constant Identifier Function Statement Conditional Repeat Keyword Exception Operator PreProc
  Include Macro Type StorageClass Special SpecialChar Tag Delimiter Todo Error Title Directory
  LineNr LineNrAbove LineNrBelow CursorLineNr SignColumn FoldColumn Folded NonText Whitespace
  Conceal MatchParen StatusLine StatusLineNC TabLine TabLineSel WinBar WinBarNC WinSeparator
  Pmenu PmenuMatch PmenuKind PmenuExtra ErrorMsg WarningMsg MoreMsg ModeMsg Question MsgArea
  CurSearch IncSearch Substitute Added Changed Removed DiagnosticError DiagnosticWarn
  DiagnosticInfo DiagnosticHint DiagnosticOk DiagnosticVirtualTextError DiagnosticSignWarn
  DiagnosticFloatingInfo DiagnosticUnnecessary LspInlayHint LspCodeLens @variable
  @variable.builtin @variable.parameter @variable.member @property @module @constructor
  @function.call @function.method.call @keyword.function @keyword.return @string.escape
  @punctuation.bracket @tag @tag.attribute @tag.delimiter @markup.heading @markup.heading.1
  @markup.link.url @markup.raw @markup.list @comment.todo @lsp.type.class @lsp.type.parameter
  @lsp.type.property @lsp.type.namespace @lsp.type.modifier @lsp.typemod.function.defaultLibrary
]])
)
needs(
  "bg",
  words([[
  Normal NormalFloat Pmenu PmenuSel Visual Search CurSearch CursorLine ColorColumn Folded
  StatusLine TabLine TabLineFill TabLineSel MsgArea DiffAdd DiffChange DiffDelete DiffText
  LspReferenceText QuickFixLine
]])
)
needs(
  "sp",
  words([[
  SpellBad SpellCap SpellLocal SpellRare DiagnosticUnderlineError DiagnosticUnderlineHint
]])
)
check(
  "diagnostic text beside the line at 0.7, no background",
  hl("DiagnosticVirtualTextError").bg == nil and hex(hl("DiagnosticVirtualTextError").fg) == p.error_faded
)
check("the error popup's title is red and bold", hex(hl("NimbleFrameError").fg) == p.error and hl("NimbleFrameError").bold)
check("comments are italic", hl("Comment").italic == true)
check(
  "PHP doc comment tags and types read as the comment",
  vim.iter({ "@attribute.phpdoc", "@type.phpdoc", "@variable.parameter.phpdoc" }):all(function(g)
    return vim.deep_equal(hl(g), hl("Comment"))
  end)
)
check(
  "search matches are amber on the selection colour, not bold",
  hex(hl("Search").fg) == p.number and hex(hl("Search").bg) == p.selection and not hl("Search").bold
)
check(
  "the current match is dark on amber, bold",
  hex(hl("CurSearch").fg) == p.bg_deep and hex(hl("CurSearch").bg) == p.number and hl("CurSearch").bold
)
check(
  "changed lines of a diff on the deep background, their text kept",
  vim.iter({ "DiffAdd", "DiffChange" }):all(function(g)
    return hex(hl(g).bg) == p.bg_deep and hl(g).fg == nil
  end)
)
check("a diff's filler in the rule colour on the editor's", hex(hl("DiffDelete").fg) == p.rule and hex(hl("DiffDelete").bg) == p.bg)
check(
  "the change preview's lines are coloured text, no background",
  hex(hl("NimbleHunkAdd").fg) == p.git_add
    and hex(hl("NimbleHunkDelete").fg) == p.git_delete
    and hl("NimbleHunkAdd").bg == nil
    and hl("NimbleHunkDelete").bg == nil
)
check("keywords are not italic", hl("@keyword").italic == nil)
check("titles are bold", hl("Title").bold == true)

-- Contrast rules.
local function at_least(min, fgs, bgs, what)
  local low = {}
  for _, f in ipairs(fgs) do
    for _, b in ipairs(bgs) do
      local r = contrast(p[f] or f, p[b] or b)
      if r < min then
        low[#low + 1] = ("%s on %s %.2f"):format(f, b, r)
      end
    end
  end
  check(what .. " at least " .. min .. ":1", #low == 0, table.concat(low, ", "))
end
local syntax = words([[
  leaf func keyword type key_bright number error constant param property operator warn info hint ok
  git_add git_change git_delete fg_bright
]])
local text = vim.list_extend({ "fg" }, syntax)
at_least(7, { "fg" }, { "bg" }, "text on the background")
at_least(4.5, syntax, { "bg", "bg_raised", "bg_deep", "band" }, "syntax colours on the backgrounds")
at_least(4.5, { "muted" }, { "bg", "bg_raised", "bg_deep", "band" }, "comments and muted text")
at_least(3, { "gutter", "muted2", "muted3" }, { "bg", "bg_raised", "bg_deep", "band" }, "line numbers, quieter text")
at_least(
  3,
  { "muted" },
  { "selection", "reference", "rule" },
  "comments on highlights"
)
at_least(
  4.5,
  text,
  { "selection", "band", "reference" },
  "text on highlights"
)
-- The rule colour is a line, not a background; only buttons put plain text on it.
at_least(4.5, { "fg", "fg_bright" }, { "rule" }, "text on buttons")
at_least(4.5, { "number" }, { "search" }, "search matches")
at_least(4.5, { "fg", "func", "leaf", "type", "number" }, { "diff_text" }, "text on changed text")
at_least(4.5, { "bg_deep" }, { "number" }, "dark text on the current search")
at_least(4.5, { "bg_deep" }, { "param" }, "dark text on jump labels")
at_least(
  4.5,
  { "bg_deep" },
  { "leaf", "func", "keyword", "type", "number", "constant", "error" },
  "dark text on mode blocks, todo, substitute"
)
local order = {}
for _, role in ipairs({ "fg", "muted", "gutter", "muted2", "muted3", "faint" }) do
  order[#order + 1] = contrast(p[role], p.bg)
end
check(
  "text levels get quieter in order",
  order[1] > order[2] and order[2] > order[3] and order[3] > order[4] and order[4] > order[5] and order[5] > order[6]
)

-- Roles that sit side by side in code must not look alike.
local function apart(a, b)
  local function rgb(c)
    return tonumber(c:sub(2, 3), 16), tonumber(c:sub(4, 5), 16), tonumber(c:sub(6, 7), 16)
  end
  local ar, ag, ab = rgb(p[a])
  local br, bg, bb = rgb(p[b])
  return math.sqrt((ar - br) ^ 2 + (ag - bg) ^ 2 + (ab - bb) ^ 2)
end
local close = {}
local roles = words([[
  fg leaf func keyword type number error constant param property operator muted
]])
for i = 1, #roles do
  for j = i + 1, #roles do
    if apart(roles[i], roles[j]) < 40 then
      close[#close + 1] = roles[i] .. "/" .. roles[j]
    end
  end
end
check("syntax roles are apart", #close == 0, table.concat(close, ", "))

local terms = {}
for i = 0, 15 do
  local c = vim.g["terminal_color_" .. i]
  if type(c) ~= "string" or not c:match("^#%x%x%x%x%x%x$") then
    terms[#terms + 1] = i
  end
end
check("terminal colours 0-15 are set", #terms == 0, table.concat(terms, ", "))
check("terminal red is the error colour", vim.g.terminal_color_1 == p.error)
at_least(3, { vim.g.terminal_color_8 }, { "bg" }, "terminal bright black")

-- add(): applied now while Nimble is loaded, again on every load, and not under another scheme.
local theme = require("nimblevim.theme")
theme.add(function(c)
  return { NimbleTestGroup = { fg = c.leaf }, NimbleTestLink = "Function" }
end)
check("add() applies at once", hex(hl("NimbleTestGroup").fg) == p.leaf, vim.inspect(hl("NimbleTestGroup")))
check("add() takes links", vim.api.nvim_get_hl(0, { name = "NimbleTestLink" }).link == "Function")
theme.add(function()
  error("broken addition")
end)
check(
  "a failing addition is reported, not raised",
  vim.iter(notes):any(function(m)
    return m:find("broken addition", 1, true) ~= nil
  end),
  vim.inspect(notes)
)

-- The shared Nimble groups and color(role) under Nimble.
local shared = require("nimblevim.theme.nimble").links
local unset = {}
for name in pairs(shared) do
  if groups[name] == nil or vim.tbl_isempty(hl(name)) then
    unset[#unset + 1] = name
  end
end
check("the shared Nimble groups are coloured", #unset == 0, table.concat(unset, ", "))
check(
  "NimbleSelect is the selected row",
  hex(hl("NimbleSelect").bg) == p.selection and hex(hl("NimbleSelect").fg) == p.fg_bright
)
check(
  "color(role) gives the palette's",
  theme.color("selection") == p.selection and theme.color("backdrop") == p.backdrop
)
check("color() refuses an unknown role", not pcall(theme.color, "no_such_role"))

ok, err = pcall(vim.cmd.colorscheme, "nimble")
check(":colorscheme nimble twice is fine", ok and vim.g.colors_name == "nimble", err)
check("Normal is unchanged", hex(hl("Normal").bg) == p.bg and hex(hl("Normal").fg) == p.fg)
check("added groups survive :colorscheme nimble", hex(hl("NimbleTestGroup").fg) == p.leaf)

vim.cmd.colorscheme("habamax")
check("another scheme clears the added group", hl("NimbleTestGroup").fg == nil)
theme.add(function()
  return { NimbleTestLater = { fg = "#123456" } }
end)
check("add() under another scheme waits", hl("NimbleTestLater").fg == nil)
local links = {}
for name, link in pairs(shared) do
  if vim.api.nvim_get_hl(0, { name = name }).link ~= link then
    links[#links + 1] = name
  end
end
check("under another scheme the shared groups fall back to their links", #links == 0, table.concat(links, ", "))
check(
  "and color(role) reads that scheme's groups",
  theme.color("bg") == hex(hl("Normal").bg) and theme.color("leaf") == hex(hl("String").fg),
  theme.color("bg") .. " " .. theme.color("leaf")
)
check("a role no group plays keeps the palette's", theme.color("backdrop") == p.backdrop)
vim.cmd.colorscheme("nimble")
check("back to nimble, Normal is its own again", hex(hl("Normal").bg) == p.bg)
check(
  "and the added groups are back",
  hex(hl("NimbleTestGroup").fg) == p.leaf and hex(hl("NimbleTestLater").fg) == "#123456"
)

-- The theme setting.
local dir = vim.fn.tempname()
vim.fn.mkdir(dir, "p")
vim.g.nimblevim_state_path = dir .. "/nimble.json"
local options = require("nimblevim.config.options")
local setting = options.settings.theme
check(
  "the theme setting: Colour theme, nimble or tokyonight, nimble by default, applied live",
  setting
    and setting.label == "Colour theme"
    and vim.deep_equal(setting.choices, { "nimble", "tokyonight" })
    and setting.default == "nimble"
    and type(setting.apply) == "function"
)
check("theme is nimble with nothing saved", theme.name() == "nimble")
check(
  "tokyonight is in the spec, disabled",
  theme.spec()[1] == "folke/tokyonight.nvim" and theme.spec().enabled == false
)
require("nimblevim.state").set_setting("core", "theme", "tokyonight", "nimble")
check("saved tokyonight enables it", theme.name() == "tokyonight" and theme.spec().enabled == true)
require("nimblevim.state").set_setting("core", "theme", "nord", "nimble")
check("an unknown theme gives nimble", theme.name() == "nimble")
vim.cmd.colorscheme("habamax")
setting.apply("nimble")
check("apply('nimble') switches now", vim.g.colors_name == "nimble")
check("without lazy.nvim, apply('tokyonight') errors", not pcall(setting.apply, "tokyonight"))
check("and the scheme stays nimble", vim.g.colors_name == "nimble")
vim.fn.delete(dir, "rf")
