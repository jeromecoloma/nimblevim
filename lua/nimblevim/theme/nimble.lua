-- The Nimble colour scheme: editor, syntax, tree-sitter, LSP and diagnostic groups, and the 16
-- terminal colours. A string is a link. colors/nimble.lua calls load().
local M = {}

function M.groups(p)
  local mix = p.mix
  local g = {
    -- Editor
    Normal = { fg = p.fg, bg = p.bg },
    NormalNC = "Normal",
    NormalFloat = { fg = p.fg, bg = p.bg_raised },
    FloatBorder = { fg = p.border, bg = p.bg_raised },
    FloatTitle = { fg = p.fg_bright, bg = p.bg_raised, bold = true },
    FloatFooter = { fg = p.muted, bg = p.bg_raised },
    FloatShadow = { bg = p.backdrop, blend = 80 },
    FloatShadowThrough = { bg = p.backdrop, blend = 100 },
    ColorColumn = { bg = p.bg_deep },
    Conceal = { fg = p.muted3 },
    Cursor = { fg = p.bg, bg = p.fg },
    lCursor = "Cursor",
    CursorIM = "Cursor",
    TermCursor = { reverse = true },
    CursorColumn = { bg = p.band },
    CursorLine = { bg = p.band },
    -- The band covers the gutter too.
    CursorLineNr = { fg = p.leaf, bg = p.band, bold = true },
    CursorLineFold = { fg = p.muted3, bg = p.band },
    CursorLineSign = { fg = p.muted3, bg = p.band },
    -- The cursor line's number in a window that is not the current one.
    NimbleGutterNrNC = { fg = p.fg, bg = p.band, nocombine = true },
    LineNr = { fg = p.gutter },
    LineNrAbove = { fg = p.gutter },
    LineNrBelow = { fg = p.gutter },
    SignColumn = { fg = p.muted3 },
    FoldColumn = { fg = p.muted3 },
    Folded = { fg = p.muted, bg = p.bg_raised },
    Directory = { fg = p.func },
    EndOfBuffer = { fg = p.bg },
    NonText = { fg = p.faint },
    Whitespace = { fg = p.faint },
    SpecialKey = { fg = p.faint },
    MatchParen = { fg = p.constant, bold = true },
    -- A blank band of the bar colour between windows.
    WinSeparator = { fg = p.bg_deep, bg = p.bg_deep },
    VertSplit = "WinSeparator",
    Visual = { bg = p.selection },
    VisualNOS = "Visual",
    Search = { bg = p.search },
    CurSearch = { fg = p.bg, bg = p.number, bold = true },
    NimbleSearchCount = { fg = p.muted },
    IncSearch = "CurSearch",
    Substitute = { fg = p.bg_deep, bg = p.error },
    QuickFixLine = { bg = p.selection, bold = true },
    SnippetTabstop = "Visual",
    Title = { fg = p.fg_bright, bold = true },
    Underlined = { underline = true },
    Ignore = "Normal",

    -- Messages; the message area sits on the deep background, like the status line.
    MsgArea = { fg = p.fg, bg = p.bg_deep },
    MsgSeparator = { fg = p.line, bg = p.bg_deep },
    ErrorMsg = { fg = p.error },
    WarningMsg = { fg = p.warn },
    MoreMsg = { fg = p.func },
    ModeMsg = { fg = p.muted, bold = true },
    Question = { fg = p.func },

    -- Popup menu
    Pmenu = { fg = p.fg, bg = p.bg_raised },
    PmenuSel = { bg = p.selection },
    PmenuMatch = { fg = p.func, bg = p.bg_raised, bold = true },
    PmenuMatchSel = { fg = p.func, bg = p.selection, bold = true },
    PmenuKind = { fg = p.type, bg = p.bg_raised },
    PmenuKindSel = { fg = p.type, bg = p.selection },
    PmenuExtra = { fg = p.muted, bg = p.bg_raised },
    PmenuExtraSel = { fg = p.muted, bg = p.selection },
    PmenuSbar = { bg = p.bg_raised },
    PmenuThumb = { bg = p.line },
    ComplMatchIns = { fg = p.muted },
    WildMenu = "PmenuSel",

    -- Status line, tab line, window bar
    StatusLine = { fg = p.muted, bg = p.bg_deep },
    StatusLineNC = { fg = p.muted, bg = p.bg_deep },
    StatusLineTerm = "StatusLine",
    StatusLineTermNC = "StatusLineNC",
    TabLine = { fg = p.muted, bg = p.bg_deep },
    TabLineFill = { bg = p.bg_deep },
    TabLineSel = { fg = p.fg_bright, bg = p.bg, bold = true },
    -- The top bar (ui/bar.lua)
    NimbleBar = { fg = p.muted, bg = p.bg_deep },
    NimbleBarModeNormal = { fg = p.bg_deep, bg = p.leaf, bold = true },
    NimbleBarModeInsert = { fg = p.bg_deep, bg = p.func, bold = true },
    NimbleBarModeVisual = { fg = p.bg_deep, bg = p.keyword, bold = true },
    NimbleBarModeCommand = { fg = p.bg_deep, bg = p.number, bold = true },
    NimbleBarModeReplace = { fg = p.bg_deep, bg = p.error, bold = true },
    NimbleBarModeTerminal = { fg = p.bg_deep, bg = p.type, bold = true },
    NimbleBarRecording = { fg = p.error, bg = p.bg_deep },
    NimbleBarTab = { fg = p.muted, bg = p.bg_deep },
    NimbleBarTabCurrent = { fg = p.fg_bright, bg = p.bg, bold = true },
    NimbleBarTabNumberCurrent = { fg = p.leaf, bg = p.bg, bold = true },
    NimbleBarModified = { fg = p.number, bg = p.bg_deep },
    NimbleBarModifiedCurrent = { fg = p.number, bg = p.bg, bold = true },
    NimbleBarMore = { fg = p.fg, bg = p.bg_deep },
    NimbleBarError = { fg = p.error, bg = p.bg_deep },
    NimbleBarWarn = { fg = p.warn, bg = p.bg_deep },
    NimbleBarBranch = { fg = p.muted, bg = p.bg_deep },
    NimbleBarAdd = { fg = p.git_add, bg = p.bg_deep },
    NimbleBarChange = { fg = p.git_change, bg = p.bg_deep },
    NimbleBarDelete = { fg = p.git_delete, bg = p.bg_deep },
    NimbleBarPos = { fg = p.fg, bg = p.bg_deep },
    WinBar = { fg = p.muted, bg = p.bg },
    WinBarNC = { fg = p.muted, bg = p.bg },
    -- The path row in the window bar: crumbs muted, the last one in text colour, bright in the
    -- current window of a split.
    NimbleCrumb = { fg = p.muted, bg = p.bg },
    NimbleCrumbLast = { fg = p.fg, bg = p.bg },
    NimbleCrumbActive = { fg = p.fg_bright, bg = p.bg, bold = true },

    -- Spelling: quiet squiggles
    SpellBad = { undercurl = true, sp = p.error_dim },
    SpellCap = { undercurl = true, sp = mix(p.warn, p.bg, 0.45) },
    SpellLocal = { undercurl = true, sp = mix(p.info, p.bg, 0.45) },
    SpellRare = { undercurl = true, sp = mix(p.hint, p.bg, 0.45) },

    -- Diff
    DiffAdd = { bg = p.diff_add },
    DiffChange = { bg = p.diff_change },
    DiffDelete = { bg = p.diff_delete },
    DiffText = { bg = p.diff_text },
    Added = { fg = p.git_add },
    Changed = { fg = p.git_change },
    Removed = { fg = p.git_delete },
    diffAdded = "Added",
    diffChanged = "Changed",
    diffRemoved = "Removed",
    diffFile = { fg = p.func, bold = true },
    diffOldFile = { fg = p.git_delete },
    diffNewFile = { fg = p.git_add },
    diffIndexLine = { fg = p.keyword },
    diffLine = { fg = p.muted },

    -- Syntax (:help group-name)
    Comment = { fg = p.muted, italic = true },
    Constant = { fg = p.constant },
    String = { fg = p.leaf },
    Character = { fg = p.leaf },
    Number = { fg = p.number },
    Boolean = { fg = p.number },
    Float = "Number",
    Identifier = { fg = p.fg },
    Function = { fg = p.func },
    Statement = { fg = p.keyword },
    Conditional = "Statement",
    Repeat = "Statement",
    Label = "Statement",
    Exception = "Statement",
    Keyword = { fg = p.keyword },
    Operator = { fg = p.operator },
    PreProc = { fg = p.keyword },
    Include = "PreProc",
    Define = "PreProc",
    PreCondit = "PreProc",
    Macro = { fg = p.constant },
    Type = { fg = p.type },
    StorageClass = "Keyword",
    Structure = "Type",
    Typedef = "Type",
    Special = { fg = p.type },
    SpecialChar = { fg = p.constant },
    Tag = { fg = p.keyword },
    Delimiter = { fg = p.operator },
    SpecialComment = { fg = p.muted, bold = true },
    Debug = { fg = p.constant },
    Error = { fg = p.error },
    Todo = { fg = p.bg_deep, bg = p.number, bold = true },
    qfFileName = { fg = p.func },
    qfLineNr = { fg = p.muted3 },
    healthError = "DiagnosticError",
    healthWarning = "DiagnosticWarn",
    healthSuccess = "DiagnosticOk",
    debugPC = { bg = p.bg_raised },
    debugBreakpoint = { fg = p.info, bg = p.info_bg },

    -- LSP
    LspReferenceText = { bg = p.reference },
    LspReferenceRead = "LspReferenceText",
    LspReferenceWrite = { bg = p.reference, underline = true, sp = p.muted },
    LspReferenceTarget = "LspReferenceText",
    LspSignatureActiveParameter = { fg = p.number, bold = true, underline = true },
    LspCodeLens = { fg = p.muted3 },
    LspCodeLensSeparator = { fg = p.faint },
    LspInlayHint = { fg = p.muted3 },

    -- Diagnostics
    DiagnosticDeprecated = { strikethrough = true, sp = p.muted },
    DiagnosticUnnecessary = { fg = p.muted3 },

    -- Neovim's own: the command-line expression colours link to the groups above, except these.
    NvimInternalError = { fg = p.bg_deep, bg = p.error },
    RedrawDebugNormal = { reverse = true },
    RedrawDebugClear = { bg = p.search },
    RedrawDebugComposed = { bg = p.diff_add },
    RedrawDebugRecompose = { bg = p.diff_delete },

    -- Nimble Vim's own, shared by its windows; M.links gives each one under another scheme.
    NimbleBackdrop = { bg = p.backdrop },
    NimbleFrame = { fg = p.fg, bg = p.bg_raised },
    NimbleFrameBorder = { fg = p.border, bg = p.bg },
    NimbleFrameBorderDim = { fg = p.border, bg = p.backdrop_dim },
    NimbleFrameTitle = { fg = p.fg_bright, bg = p.bg_raised, bold = true },
    NimbleFrameCount = { fg = p.muted, bg = p.bg_raised },
    NimbleFrameText = { fg = p.fg_bright, bg = p.bg_raised },
    NimbleRule = { fg = p.rule },
    NimbleKey = { fg = p.type, bold = true },
    NimbleKeyLabel = { fg = p.muted },
    NimbleSelect = { fg = p.fg_bright, bg = p.selection, bold = true },
    NimbleSelectBar = { fg = p.leaf, bg = p.selection },
    NimbleSelectLine = { bg = p.selection, bold = true },
    NimbleField = { fg = p.fg, bg = p.bg_deep },
    NimblePrompt = { fg = p.leaf, bold = true },
    NimbleMatch = { fg = p.number, bold = true },
    NimbleKeyRow = { fg = p.muted, bg = p.bg_deep },
    NimbleKeyTitle = { fg = p.fg_bright, bold = true },
    NimbleList = { fg = p.fg, bg = p.bg_deep },
    NimbleListTitle = { fg = p.fg_bright, bold = true },
    NimbleListMeta = { fg = p.muted },

    -- The Nimble panel; panel/ui.lua links each one under another scheme.
    NimblePanelNormal = { fg = p.fg, bg = p.bg_raised },
    NimblePanelBorder = { fg = p.border, bg = p.bg },
    NimblePanelRule = { fg = p.rule },
    NimblePanelBackdrop = { bg = p.bg },
    NimblePanelTitle = { fg = p.fg_bright, bold = true },
    NimblePanelTab = { fg = p.fg },
    NimblePanelTabActive = { fg = p.bg_deep, bg = p.func, bold = true },
    NimblePanelCursorLine = { bg = p.selection, bold = true },
    NimblePanelSel = { fg = p.fg_bright, bold = true },
    NimblePanelSelKey = { fg = p.key_bright, bold = true },
    NimblePanelHeading = { fg = p.fg_bright, bold = true },
    NimblePanelField = { fg = p.fg, bg = p.bg },
    NimblePanelKey = { fg = p.type },
    NimblePanelDim = { fg = p.muted },
    NimblePanelOff = { fg = p.muted },
    NimblePanelOn = { fg = p.leaf },
    NimblePanelLive = { fg = p.func },
    NimblePanelPending = { fg = p.constant },
    NimblePanelWarn = { fg = p.constant },
    NimblePanelValue = { fg = p.number },
    NimblePanelChosen = { fg = p.func },
    NimblePanelOpen = { bg = p.band },
    NimblePanelFilter = { fg = p.func },
    NimblePanelMessage = { fg = p.leaf },

    -- Tree-sitter (:help treesitter-highlight-groups)
    ["@variable"] = { fg = p.fg },
    ["@variable.builtin"] = { fg = p.keyword },
    ["@variable.parameter"] = { fg = p.param },
    ["@variable.parameter.builtin"] = "@variable.parameter",
    ["@variable.member"] = { fg = p.property },
    ["@constant"] = "Constant",
    ["@constant.builtin"] = "Constant",
    ["@constant.macro"] = "Macro",
    ["@module"] = { fg = p.type },
    ["@module.builtin"] = "Constant",
    ["@label"] = { fg = p.func },
    ["@string"] = "String",
    ["@string.documentation"] = "String",
    ["@string.regexp"] = { fg = p.constant },
    ["@string.escape"] = { fg = p.constant },
    ["@string.special"] = { fg = p.constant },
    ["@string.special.symbol"] = { fg = p.type },
    ["@string.special.path"] = { fg = p.func },
    ["@string.special.url"] = { fg = p.func, underline = true },
    ["@character"] = "Character",
    ["@character.special"] = "SpecialChar",
    ["@boolean"] = "Boolean",
    ["@number"] = "Number",
    ["@number.float"] = "Float",
    ["@type"] = "Type",
    ["@type.builtin"] = "Type",
    ["@type.definition"] = "Typedef",
    ["@attribute"] = { fg = p.constant },
    ["@attribute.builtin"] = "@attribute",
    ["@property"] = { fg = p.property },
    ["@function"] = "Function",
    ["@function.builtin"] = "Function",
    ["@function.call"] = "@function",
    ["@function.macro"] = "Macro",
    ["@function.method"] = "@function",
    ["@function.method.call"] = "@function.method",
    ["@constructor"] = { fg = p.type },
    ["@constructor.lua"] = "@punctuation.bracket",
    ["@operator"] = "Operator",
    ["@keyword"] = "Keyword",
    ["@keyword.coroutine"] = "@keyword",
    ["@keyword.function"] = "Statement",
    ["@keyword.operator"] = "Statement",
    ["@keyword.import"] = "@keyword",
    ["@keyword.type"] = "Statement",
    ["@keyword.modifier"] = "@keyword",
    ["@keyword.repeat"] = "Repeat",
    ["@keyword.return"] = "@keyword",
    ["@keyword.debug"] = "Debug",
    ["@keyword.exception"] = "Exception",
    ["@keyword.conditional"] = "Conditional",
    ["@keyword.conditional.ternary"] = "@operator",
    ["@keyword.directive"] = "PreProc",
    ["@keyword.directive.define"] = "Define",
    ["@punctuation"] = "Delimiter",
    ["@punctuation.delimiter"] = "Delimiter",
    ["@punctuation.bracket"] = { fg = p.operator },
    ["@punctuation.special"] = { fg = p.type },
    ["@comment"] = "Comment",
    ["@comment.documentation"] = "Comment",
    ["@comment.error"] = { fg = p.error, bold = true },
    ["@comment.warning"] = { fg = p.warn, bold = true },
    ["@comment.todo"] = { fg = p.number, bold = true },
    ["@comment.note"] = { fg = p.hint, bold = true },
    ["@markup"] = {},
    ["@markup.strong"] = { fg = p.fg_bright, bold = true },
    ["@markup.italic"] = { italic = true },
    ["@markup.strikethrough"] = { strikethrough = true },
    ["@markup.underline"] = { underline = true },
    ["@markup.heading"] = "Title",
    ["@markup.heading.1"] = { fg = p.func, bold = true },
    ["@markup.heading.2"] = { fg = p.keyword, bold = true },
    ["@markup.heading.3"] = { fg = p.type, bold = true },
    ["@markup.heading.4"] = { fg = p.leaf, bold = true },
    ["@markup.heading.5"] = { fg = p.number, bold = true },
    ["@markup.heading.6"] = { fg = p.constant, bold = true },
    ["@markup.heading.1.delimiter.vimdoc"] = {
      fg = p.bg,
      bg = p.bg,
      sp = p.muted3,
      underdouble = true,
      nocombine = true,
    },
    ["@markup.heading.2.delimiter.vimdoc"] = { fg = p.bg, bg = p.bg, sp = p.muted3, underline = true, nocombine = true },
    ["@markup.quote"] = { fg = p.muted, italic = true },
    ["@markup.math"] = { fg = p.type },
    ["@markup.link"] = { fg = p.func },
    ["@markup.link.label"] = { fg = p.func },
    ["@markup.link.url"] = { fg = p.type, underline = true },
    ["@markup.raw"] = { fg = p.leaf },
    ["@markup.raw.block"] = "@markup.raw",
    ["@markup.list"] = { fg = p.keyword },
    ["@markup.list.checked"] = { fg = p.ok },
    ["@markup.list.unchecked"] = { fg = p.muted },
    ["@diff.plus"] = "Added",
    ["@diff.minus"] = "Removed",
    ["@diff.delta"] = "Changed",
    ["@tag"] = "Tag",
    ["@tag.builtin"] = "Tag",
    ["@tag.attribute"] = { fg = p.type },
    ["@tag.delimiter"] = { fg = p.func },

    -- LSP semantic tokens (:help lsp-semantic-highlight). A plain variable keeps its tree-sitter colour.
    ["@lsp.type.boolean"] = "@boolean",
    ["@lsp.type.builtinType"] = "@type.builtin",
    ["@lsp.type.class"] = "@type",
    ["@lsp.type.comment"] = "@comment",
    ["@lsp.type.decorator"] = "@attribute",
    ["@lsp.type.enum"] = "@type",
    ["@lsp.type.enumMember"] = "@constant",
    ["@lsp.type.escapeSequence"] = "@string.escape",
    ["@lsp.type.event"] = "@type",
    ["@lsp.type.formatSpecifier"] = "@string.special",
    ["@lsp.type.function"] = "@function",
    ["@lsp.type.generic"] = "@variable",
    ["@lsp.type.interface"] = "@type",
    ["@lsp.type.keyword"] = "@keyword",
    ["@lsp.type.lifetime"] = "@keyword.modifier",
    ["@lsp.type.macro"] = "@constant.macro",
    ["@lsp.type.method"] = "@function.method",
    ["@lsp.type.modifier"] = "@keyword.modifier",
    ["@lsp.type.namespace"] = "@module",
    ["@lsp.type.number"] = "@number",
    ["@lsp.type.operator"] = "@operator",
    ["@lsp.type.parameter"] = "@variable.parameter",
    ["@lsp.type.property"] = "@property",
    ["@lsp.type.regexp"] = "@string.regexp",
    ["@lsp.type.selfKeyword"] = "@variable.builtin",
    ["@lsp.type.selfTypeKeyword"] = "@variable.builtin",
    ["@lsp.type.string"] = "@string",
    ["@lsp.type.struct"] = "@type",
    ["@lsp.type.type"] = "@type",
    ["@lsp.type.typeAlias"] = "@type.definition",
    ["@lsp.type.typeParameter"] = "@type.definition",
    ["@lsp.type.unresolvedReference"] = { undercurl = true, sp = p.error },
    ["@lsp.type.variable"] = {},
    ["@lsp.mod.deprecated"] = "DiagnosticDeprecated",
    ["@lsp.typemod.class.defaultLibrary"] = "@type.builtin",
    ["@lsp.typemod.enumMember.defaultLibrary"] = "@constant.builtin",
    ["@lsp.typemod.function.defaultLibrary"] = "@function.builtin",
    ["@lsp.typemod.method.defaultLibrary"] = "@function.builtin",
    ["@lsp.typemod.variable.defaultLibrary"] = "@variable.builtin",
    ["@lsp.typemod.variable.callable"] = "@function",
    ["@lsp.typemod.variable.static"] = "@constant",
  }

  for kind, c in pairs({ Error = p.error, Warn = p.warn, Info = p.info, Hint = p.hint, Ok = p.ok }) do
    g["Diagnostic" .. kind] = { fg = c }
    -- Beside the line at 0.7 opacity, as drawn: no background.
    g["DiagnosticVirtualText" .. kind] = { fg = p.mix(c, p.bg, 0.7) }
    g["DiagnosticVirtualLines" .. kind] = "Diagnostic" .. kind
    g["DiagnosticUnderline" .. kind] = { undercurl = true, sp = c }
    g["DiagnosticFloating" .. kind] = "Diagnostic" .. kind
    g["DiagnosticSign" .. kind] = "Diagnostic" .. kind
    g["NimbleFrame" .. kind] = { fg = c, bg = p.bg_raised, bold = true }
  end
  return g
end

-- vim.g.terminal_color_0 .. 15: black, red, green, yellow, blue, magenta, cyan, white, then bright.
function M.terminal(p)
  local mix = p.mix
  local base = { p.line, p.error, p.leaf, p.number, p.func, p.keyword, p.type, p.fg }
  local out = {}
  for i, c in ipairs(base) do
    out[i - 1] = c
    out[i + 7] = mix(c, p.fg_bright, 0.82)
  end
  out[8] = p.muted3
  out[15] = p.fg_bright
  return out
end

-- Default links for the shared groups above, so they still show under tokyonight. They are set
-- before the scheme's own colours: a default link given to a group that already has colours is lost.
M.links = {
  NimbleGutterNrNC = "LineNr",
  NimbleSearchCount = "Comment",
  NimbleBar = "TabLineFill",
  NimbleBarModeNormal = "Search",
  NimbleBarModeInsert = "PmenuSel",
  NimbleBarModeVisual = "Visual",
  NimbleBarModeCommand = "IncSearch",
  NimbleBarModeReplace = "Substitute",
  NimbleBarModeTerminal = "TabLineSel",
  NimbleBarRecording = "DiagnosticError",
  NimbleBarTab = "TabLine",
  NimbleBarTabCurrent = "TabLineSel",
  NimbleBarTabNumberCurrent = "TabLineSel",
  NimbleBarModified = "DiagnosticWarn",
  NimbleBarModifiedCurrent = "TabLineSel",
  NimbleBarMore = "TabLine",
  NimbleBarError = "DiagnosticError",
  NimbleBarWarn = "DiagnosticWarn",
  NimbleBarBranch = "TabLine",
  NimbleBarAdd = "Added",
  NimbleBarChange = "Changed",
  NimbleBarDelete = "Removed",
  NimbleBarPos = "TabLine",
  NimbleBackdrop = "NormalFloat",
  NimbleFrame = "NormalFloat",
  NimbleFrameBorder = "FloatBorder",
  NimbleFrameBorderDim = "FloatBorder",
  NimbleFrameTitle = "FloatTitle",
  NimbleFrameCount = "FloatFooter",
  NimbleFrameText = "NormalFloat",
  NimbleFrameError = "DiagnosticError",
  NimbleFrameWarn = "DiagnosticWarn",
  NimbleFrameInfo = "DiagnosticInfo",
  NimbleFrameHint = "DiagnosticHint",
  NimbleFrameOk = "DiagnosticOk",
  NimbleRule = "NonText",
  NimbleKey = "Special",
  NimbleKeyLabel = "Comment",
  NimbleSelect = "PmenuSel",
  NimbleSelectBar = "String",
  NimbleSelectLine = "Visual",
  NimbleField = "StatusLine",
  NimblePrompt = "String",
  NimbleMatch = "WarningMsg",
  NimbleKeyRow = "StatusLine",
  NimbleKeyTitle = "Title",
  NimbleList = "NormalFloat",
  NimbleListTitle = "Title",
  NimbleListMeta = "Comment",
  NimbleCrumb = "WinBar",
  NimbleCrumbLast = "WinBar",
  NimbleCrumbActive = "Title",
}

function M.defaults()
  for name, link in pairs(M.links) do
    vim.api.nvim_set_hl(0, name, { link = link, default = true })
  end
end

function M.set(groups)
  for name, spec in pairs(groups) do
    vim.api.nvim_set_hl(0, name, type(spec) == "string" and { link = spec } or spec)
  end
end

-- Applies the scheme, then the groups registered with require("nimblevim.theme").add().
function M.load()
  if vim.g.colors_name then
    vim.cmd("highlight clear")
  end
  vim.o.background = "dark"
  vim.g.colors_name = "nimble"
  local p = require("nimblevim.theme.palette")
  M.defaults()
  M.set(M.groups(p))
  for i, c in pairs(M.terminal(p)) do
    vim.g["terminal_color_" .. i] = c
  end
  require("nimblevim.theme").apply_extras(M.set, p)
end

return M
