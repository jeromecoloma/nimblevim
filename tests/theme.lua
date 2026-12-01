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
check("Normal has the editor background", hex(hl("Normal").bg) == "#222436", vim.inspect(hl("Normal")))

local p = require("nimblevim.theme.palette")
local plan = {
  bg = "#222436",
  bg_deep = "#1e2030",
  bg_raised = "#2a2e45",
  line = "#333955",
  fg = "#d6deeb",
  muted = "#8c99ae",
  leaf = "#8fd694",
  func = "#7fb4ff",
  keyword = "#b69cff",
  type = "#6fd7e3",
  number = "#ffd479",
  error = "#ff7a85",
}
for role, colour in pairs(plan) do
  check("palette " .. role .. " is the plan's " .. colour, p[role] == colour, p[role])
end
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
  Search CurSearch IncSearch Substitute Added Changed Removed DiagnosticError DiagnosticWarn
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
  LspReferenceText QuickFixLine DiagnosticVirtualTextWarn
]])
)
needs(
  "sp",
  words([[
  SpellBad SpellCap SpellLocal SpellRare DiagnosticUnderlineError DiagnosticUnderlineHint
]])
)
check("comments are italic", hl("Comment").italic == true)
check("keywords are italic", hl("@keyword").italic == true)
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
  leaf func keyword type number error constant param property operator warn info hint ok git_add
  git_change git_delete fg_bright
]])
local text = vim.list_extend({ "fg" }, syntax)
at_least(7, { "fg" }, { "bg" }, "text on the background")
at_least(4.5, syntax, { "bg", "bg_raised", "bg_deep" }, "syntax colours on the backgrounds")
at_least(4.5, { "muted" }, { "bg", "bg_raised", "bg_deep", "cursor_line" }, "comments and muted text")
at_least(3, { "muted2", "muted3" }, { "bg", "bg_raised", "bg_deep" }, "quieter text")
at_least(3, { "muted" }, { "selection", "line", "diff_add", "diff_change", "diff_delete" }, "comments on highlights")
at_least(
  4.5,
  text,
  { "selection", "cursor_line", "line", "diff_add", "diff_change", "diff_delete" },
  "text on highlights"
)
at_least(4.5, { "fg_bright" }, { "search" }, "text on search")
at_least(4.5, { "fg", "func", "leaf", "type", "number" }, { "diff_text" }, "text on changed text")
at_least(4.5, { "bg_deep" }, { "number", "constant", "error" }, "dark text on current search, substitute, todo")
local order = {}
for _, role in ipairs({ "fg", "muted", "muted2", "muted3", "gutter", "faint" }) do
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

ok, err = pcall(vim.cmd.colorscheme, "nimble")
check(":colorscheme nimble twice is fine", ok and vim.g.colors_name == "nimble", err)
check("Normal is unchanged", hex(hl("Normal").bg) == "#222436" and hex(hl("Normal").fg) == p.fg)
check("added groups survive :colorscheme nimble", hex(hl("NimbleTestGroup").fg) == p.leaf)

vim.cmd.colorscheme("habamax")
check("another scheme clears the added group", hl("NimbleTestGroup").fg == nil)
theme.add(function()
  return { NimbleTestLater = { fg = "#123456" } }
end)
check("add() under another scheme waits", hl("NimbleTestLater").fg == nil)
vim.cmd.colorscheme("nimble")
check("back to nimble, Normal is its own again", hex(hl("Normal").bg) == "#222436")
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
