-- The Nimble colours for the plugins Nimble Vim brings. A plugin group that links to a standard
-- group the scheme already colours is left to the plugin; the rest is set here. Requiring this file
-- registers the groups with require("nimblevim.theme").add, so they follow every :colorscheme nimble.
-- tokyonight's own plugin colours, with the user's tweaks, stay in theme/tokyonight.lua.
--
-- A plugin's groups are set only once it has loaded (lazy.nvim's LazyLoad event), after it has
-- declared its own default links. Set before that, a group loses its default link for good, and a
-- later switch to tokyonight would leave it blank.
local M = {}

-- The shades mixed here, on top of the palette's.
function M.tones(p)
  local mix = p.mix
  return {
    indent = p.line,
    scope = mix(p.line, p.fg, 0.82),
    indentscope = p.guide,
    staged_add = mix(p.git_add, p.bg, 0.5),
    staged_change = mix(p.git_change, p.bg, 0.5),
    staged_delete = mix(p.git_delete, p.bg, 0.5),
    rose = mix(p.error, p.keyword, 0.55),
    h1_bg = mix(p.func, p.bg, 0.16),
    h2_bg = mix(p.keyword, p.bg, 0.16),
    h3_bg = mix(p.type, p.bg, 0.14),
    h4_bg = mix(p.leaf, p.bg, 0.14),
    h5_bg = mix(p.number, p.bg, 0.12),
    h6_bg = mix(p.constant, p.bg, 0.12),
    modified_dim = mix(p.number, p.bg, 0.7),
    tab = p.bg_deep,
    multicursor = mix(p.keyword, p.bg, 0.3),
  }
end

-- Completion item kinds by what they are.
local KINDS = {
  func = { "Function", "Method", "Constructor" },
  property = { "Field", "Property", "Reference" },
  fg = { "Variable" },
  type = { "Class", "Interface", "Struct", "Enum", "TypeParameter", "Module", "Color" },
  constant = { "Constant", "EnumMember", "Event" },
  number = { "Value", "Unit" },
  keyword = { "Keyword" },
  leaf = { "Snippet" },
  muted = { "Text" },
  operator = { "Operator" },
  directory = { "File", "Folder" },
}

-- The groups by lazy.nvim plugin name; "nimblevim" holds Nimble Vim's own.
function M.by_plugin(p)
  local t = M.tones(p)
  local g = {}

  -- Tabs: the current buffer on the editor background, the rest on a darker bar, so it stands out.
  g["mini.tabline"] = {
    MiniTablineCurrent = { fg = p.fg_bright, bg = p.bg, bold = true },
    MiniTablineVisible = { fg = p.fg, bg = p.bg_deep },
    MiniTablineHidden = { fg = p.muted, bg = t.tab },
    MiniTablineModifiedCurrent = { fg = p.number, bg = p.bg, bold = true },
    MiniTablineModifiedVisible = { fg = p.number, bg = p.bg_deep },
    MiniTablineModifiedHidden = { fg = t.modified_dim, bg = t.tab },
    MiniTablineFill = { bg = t.tab },
    MiniTablineTrunc = { fg = p.muted, bg = t.tab },
    MiniTablineTabpagesection = { fg = p.bg_deep, bg = p.func, bold = true },
  }

  -- Finder, in the shared frame (ui/picker.lua): the field on the deep background, the list on the
  -- frame, the preview on the editor's background. Borders and titles are not drawn.
  g["telescope.nvim"] = {
    TelescopeNormal = { fg = p.fg, bg = p.bg_raised },
    TelescopeBorder = { fg = p.bg_raised, bg = p.bg_raised },
    TelescopeTitle = { fg = p.bg_raised, bg = p.bg_raised },
    TelescopeResultsTitle = "TelescopeTitle",
    TelescopePreviewTitle = "TelescopeTitle",
    TelescopePromptNormal = { fg = p.fg, bg = p.bg_deep },
    TelescopePromptBorder = { fg = p.bg_deep, bg = p.bg_deep },
    TelescopePromptTitle = { fg = p.fg_bright, bg = p.bg_raised, bold = true },
    TelescopePromptPrefix = { fg = p.leaf, bg = p.bg_deep, bold = true },
    TelescopePromptCounter = { fg = p.muted, bg = p.bg_deep },
    TelescopePreviewNormal = { fg = p.fg, bg = p.bg },
    TelescopePreviewLine = { bg = p.band },
    TelescopePreviewMatch = { fg = p.number, bold = true },
    TelescopeSelection = { bg = p.selection },
    TelescopeSelectionCaret = { fg = p.leaf, bg = p.selection },
    TelescopeMatching = { fg = p.number, bold = true },
    TelescopeMultiSelection = { fg = p.keyword },
    TelescopeMultiIcon = { fg = p.keyword },
    TelescopeResultsComment = { fg = p.muted },
    TelescopeResultsLineNr = { fg = p.muted },
    TelescopeResultsMethod = "@function.method",
    TelescopeResultsStruct = "Structure",
    TelescopeResultsVariable = "@variable",
    TelescopeResultsField = "@variable.member",
    NimbleFinderSelPath = { fg = p.fg_bright, bg = p.selection, nocombine = true },
    NimbleFinderSelText = { fg = p.fg, bg = p.selection, nocombine = true },
    NimbleFinderSelNumber = { fg = p.fg_bright, bg = p.selection, bold = true, nocombine = true },
  }

  -- File tree: a side bar on the deep background, like the user's old tree.
  g["neo-tree.nvim"] = {
    NeoTreeNormal = { fg = p.fg, bg = p.bg_deep },
    NeoTreeNormalNC = "NeoTreeNormal",
    NeoTreeEndOfBuffer = { fg = p.bg_deep, bg = p.bg_deep },
    NeoTreeSignColumn = { fg = p.muted3, bg = p.bg_deep },
    NeoTreeWinSeparator = { fg = p.bg_deep, bg = p.bg_deep },
    NeoTreeVertSplit = "NeoTreeWinSeparator",
    NeoTreeCursorLine = { bg = p.bg_raised },
    NeoTreeStatusLine = "StatusLine",
    NeoTreeStatusLineNC = "StatusLineNC",
    NeoTreeRootName = { fg = p.fg_bright, bold = true },
    NeoTreeDirectoryName = { fg = p.fg },
    NeoTreeDirectoryIcon = { fg = p.func },
    NeoTreeFileName = { fg = p.fg },
    NeoTreeFileIcon = { fg = p.muted },
    NeoTreeFileNameOpened = { fg = p.constant },
    NeoTreeSymbolicLinkTarget = { fg = p.type },
    NeoTreeIndentMarker = { fg = p.line },
    NeoTreeExpander = { fg = p.muted3 },
    NeoTreeDimText = { fg = p.muted3 },
    NeoTreeDotfile = { fg = p.muted },
    NeoTreeHiddenByName = "NeoTreeDotfile",
    NeoTreeWindowsHidden = "NeoTreeDotfile",
    NeoTreeIgnored = { fg = p.muted3 },
    NeoTreeFadeText1 = { fg = p.muted },
    NeoTreeFadeText2 = { fg = p.muted3 },
    NeoTreeMessage = { fg = p.muted, italic = true },
    NeoTreeFileStats = { fg = p.muted },
    NeoTreeFileStatsHeader = { fg = p.muted, bold = true },
    NeoTreeModified = { fg = p.number },
    NeoTreeFilterTerm = { fg = p.func, bold = true },
    NeoTreeTitleBar = { fg = p.bg_deep, bg = p.func, bold = true },
    NeoTreeFloatTitle = "FloatTitle",
    NeoTreeTabActive = { fg = p.fg_bright, bg = p.bg_deep, bold = true },
    NeoTreeTabInactive = { fg = p.muted, bg = p.bg_deep },
    NeoTreeTabSeparatorActive = { fg = p.bg_deep, bg = p.bg_deep },
    NeoTreeTabSeparatorInactive = { fg = p.bg_deep, bg = p.bg_deep },
    NeoTreeGitAdded = { fg = p.git_add },
    NeoTreeGitStaged = { fg = p.git_add },
    NeoTreeGitModified = { fg = p.git_change },
    NeoTreeGitRenamed = { fg = p.git_change },
    NeoTreeGitDeleted = { fg = p.git_delete },
    NeoTreeGitConflict = { fg = p.error, bold = true },
    NeoTreeGitUnstaged = { fg = p.warn },
    NeoTreeGitUntracked = { fg = p.number },
    NeoTreeGitIgnored = { fg = p.muted3 },
  }

  -- Completion menu
  local cmp = {
    CmpItemAbbr = { fg = p.fg },
    CmpItemAbbrMatch = { fg = p.func, bold = true },
    CmpItemAbbrMatchFuzzy = { fg = p.func },
    CmpItemAbbrDeprecated = { fg = p.muted, strikethrough = true },
    CmpItemMenu = { fg = p.muted },
    CmpItemKind = { fg = p.type },
    CmpGhostText = { fg = p.muted3, italic = true },
    CmpItemKindCopilot = { fg = p.git_add },
  }
  for colour, kinds in pairs(KINDS) do
    local fg = colour == "directory" and p.func or p[colour]
    for _, kind in ipairs(kinds) do
      cmp["CmpItemKind" .. kind] = { fg = fg }
    end
  end
  g["nvim-cmp"] = cmp

  -- Git change markers; the base ones link to Added, Changed and Removed.
  local signs = {
    GitSignsCurrentLineBlame = { fg = p.muted3 },
    GitSignsDiffStaged = { fg = p.muted },
  }
  for kind, c in pairs({
    Add = t.staged_add,
    Change = t.staged_change,
    Changedelete = t.staged_change,
    Delete = t.staged_delete,
    Topdelete = t.staged_delete,
    Untracked = t.staged_add,
  }) do
    for _, suffix in ipairs({ "", "Nr", "Cul" }) do
      signs["GitSignsStaged" .. kind .. suffix] = { fg = c }
    end
  end
  g["gitsigns.nvim"] = signs

  -- Diff viewer: with enhanced_diff_hl, a line deleted on the left is on the delete tint, not DiffAdd.
  g["diffview-plus.nvim"] = {
    DiffviewDiffAddAsDelete = { bg = p.diff_delete },
  }

  -- Indent guides and the current scope
  g["indent-blankline.nvim"] = {
    IblIndent = { fg = t.indent, nocombine = true },
    IblWhitespace = { fg = t.indent, nocombine = true },
    IblScope = { fg = t.scope, nocombine = true },
  }
  g["mini.indentscope"] = {
    MiniIndentscopeSymbol = { fg = t.indentscope, nocombine = true },
    MiniIndentscopeSymbolOff = { fg = p.error_dim, nocombine = true },
  }

  -- Rainbow brackets: seven colours of the family. The outermost (Red) is a rose rather than the
  -- error red, so a plain bracket does not read as a mistake.
  g["rainbow-delimiters.nvim"] = {
    RainbowDelimiterRed = { fg = t.rose },
    RainbowDelimiterYellow = { fg = p.number },
    RainbowDelimiterBlue = { fg = p.func },
    RainbowDelimiterOrange = { fg = p.constant },
    RainbowDelimiterGreen = { fg = p.leaf },
    RainbowDelimiterViolet = { fg = p.keyword },
    RainbowDelimiterCyan = { fg = p.type },
  }

  -- Breadcrumbs: its Markdown icons link to Vim's markdown syntax groups, which tree-sitter buffers
  -- never define, and one kind links to itself.
  g["dropbar.nvim"] = {
    DropBarIconKindMarkdownH1 = "@markup.heading.1",
    DropBarIconKindMarkdownH2 = "@markup.heading.2",
    DropBarIconKindMarkdownH3 = "@markup.heading.3",
    DropBarIconKindMarkdownH4 = "@markup.heading.4",
    DropBarIconKindMarkdownH5 = "@markup.heading.5",
    DropBarIconKindMarkdownH6 = "@markup.heading.6",
    DropBarIconKindEnumMember = "@constant",
  }

  -- Floating terminal, as in the tokyonight tweaks: raised, with no visible border.
  g["vim-floaterm"] = {
    Floaterm = { fg = p.fg, bg = p.bg_raised },
    FloatermNC = "Floaterm",
    FloatermBorder = { fg = p.bg_raised, bg = p.bg_raised },
  }

  -- Markdown rendering: each heading on a tint of its own colour, code on the deep background.
  local md = {
    RenderMarkdownCode = { bg = p.bg_deep },
    RenderMarkdownCodeInline = { bg = p.bg_raised },
    RenderMarkdownBullet = { fg = p.keyword },
    RenderMarkdownDash = { fg = p.line },
    RenderMarkdownTableHead = { fg = p.func, bold = true },
    RenderMarkdownTableRow = { fg = p.muted2 },
  }
  for i = 1, 6 do
    md["RenderMarkdownH" .. i .. "Bg"] = { bg = t["h" .. i .. "_bg"] }
  end
  g["render-markdown.nvim"] = md

  -- Diagnostics list: a bottom bar on the deep background.
  g["trouble.nvim"] = {
    TroubleNormal = { fg = p.fg, bg = p.bg_deep },
    TroubleNormalNC = "TroubleNormal",
    TroubleText = "Normal",
    TroubleCount = "TabLineSel",
  }

  g["neotest"] = {
    NeotestPassed = { fg = p.ok },
    NeotestFailed = { fg = p.error },
    NeotestRunning = { fg = p.number },
    NeotestSkipped = { fg = p.muted },
    NeotestUnknown = { fg = p.muted },
    NeotestWatching = { fg = p.number },
    NeotestTest = { fg = p.fg },
    NeotestNamespace = { fg = p.keyword },
    NeotestFocused = { bold = true, underline = true },
    NeotestFile = { fg = p.type },
    NeotestDir = { fg = p.func },
    NeotestBorder = { fg = p.line },
    NeotestIndent = { fg = p.line },
    NeotestExpandMarker = { fg = p.muted3 },
    NeotestAdapterName = { fg = p.keyword, bold = true },
    NeotestWinSelect = { fg = p.type, bold = true },
    NeotestMarked = { fg = p.constant, bold = true },
    NeotestTarget = { fg = p.error },
  }

  -- Plugin manager and tool installer windows
  g["lazy.nvim"] = {
    LazyNormal = { fg = p.fg, bg = p.bg_raised },
    LazyBackdrop = { bg = p.backdrop },
    LazyH1 = { fg = p.bg_deep, bg = p.leaf, bold = true },
    LazyH2 = { fg = p.fg_bright, bold = true },
    LazyButton = { fg = p.fg, bg = p.bg_deep },
    LazyButtonActive = { fg = p.bg_deep, bg = p.leaf, bold = true },
    LazySpecial = { fg = p.type, bold = true },
    LazyComment = { fg = p.muted },
    LazyReasonEvent = { fg = p.keyword },
    LazyReasonStart = { fg = p.property },
    LazyReasonPlugin = { fg = p.func },
    LazyReasonFt = { fg = p.param },
    LazyReasonCmd = { fg = p.constant },
    LazyProgressDone = { fg = p.func },
    LazyProgressTodo = { fg = p.line },
  }
  g["mason.nvim"] = {
    MasonNormal = { fg = p.fg, bg = p.bg_raised },
    MasonBackdrop = { bg = p.backdrop },
    MasonHeader = { fg = p.fg_bright, bg = p.selection, bold = true },
    MasonHeaderSecondary = { fg = p.fg_bright, bg = p.selection, bold = true },
    MasonHeading = { fg = p.fg_bright, bold = true },
    MasonHighlight = { fg = p.type, bold = true },
    MasonHighlightBlock = { fg = p.bg_deep, bg = p.type },
    MasonHighlightBlockBold = { fg = p.bg_deep, bg = p.leaf, bold = true },
    MasonHighlightSecondary = { fg = p.type, bold = true },
    MasonHighlightBlockSecondary = { fg = p.bg_deep, bg = p.func },
    MasonHighlightBlockBoldSecondary = { fg = p.bg_deep, bg = p.leaf, bold = true },
    MasonLink = { fg = p.func, underline = true },
    MasonMuted = { fg = p.muted },
    MasonMutedBlock = { fg = p.muted, bg = p.bg_deep },
    MasonMutedBlockBold = { fg = p.muted, bg = p.bg_deep, bold = true },
  }

  -- Buffer switcher popup. It sets its groups once, from the scheme it starts under.
  g["cybu.nvim"] = {
    CybuBackground = "NormalFloat",
    CybuBorder = "FloatBorder",
    CybuInfobar = "StatusLine",
    CybuFocus = { fg = p.fg_bright, bg = p.selection },
    CybuAdjacent = { fg = p.muted },
  }

  -- Outline sidebar; it too sets its groups only once.
  g["outline.nvim"] = {
    OutlineCurrent = { fg = p.leaf, bg = p.cursor_line },
    OutlineGuides = { fg = p.muted3 },
    OutlineFoldMarker = { fg = p.muted },
    OutlineDetails = "Comment",
    OutlineLineno = "LineNr",
    OutlineJumpHighlight = "Visual",
    OutlineHelpTip = "Comment",
    OutlineKeymapHelpKey = "Special",
    OutlineKeymapHelpDisabled = "Comment",
    OutlineStatusFt = "Type",
    OutlineStatusProvider = "Special",
    OutlineStatusError = "ErrorMsg",
  }

  -- The REPL's last sent lines (tools.repl asks italic).
  g["iron.nvim"] = { IronLastSent = { italic = true } }

  -- AI: Copilot's suggestion text, as in the tokyonight tweaks (comment colour).
  g["copilot.vim"] = {
    CopilotSuggestion = { fg = p.muted },
    CopilotAnnotation = { fg = p.muted3 },
  }

  -- Multi-cursor: every cursor's text on a purple block, the main one solid.
  g["multicursors.nvim"] = {
    MultiCursor = { fg = p.fg_bright, bg = t.multicursor },
    MultiCursorMain = { fg = p.bg_deep, bg = p.keyword, bold = true },
  }
  -- The menu's key heads (multi-cursor uses hydra); its window keeps the float groups.
  g["hydra.nvim"] = {
    HydraRed = { fg = p.error, bold = true },
    HydraBlue = { fg = p.func, bold = true },
    HydraAmaranth = { fg = t.rose, bold = true },
    HydraTeal = { fg = p.type, bold = true },
    HydraPink = { fg = p.keyword, bold = true },
  }

  -- References to the word under the cursor: a block, like the LSP's own, not the plugin's underline.
  g["vim-illuminate"] = {
    IlluminatedWordText = "LspReferenceText",
    IlluminatedWordRead = "LspReferenceRead",
    IlluminatedWordWrite = "LspReferenceWrite",
  }

  -- The window picker of the file tree.
  g.nimblevim = {
    NimbleWindowPick = { fg = p.bg_deep, bg = p.keyword, bold = true },
  }
  return g
end

-- Every plugin's groups in one table.
function M.groups(p)
  local all = {}
  for _, groups in pairs(M.by_plugin(p)) do
    for name, spec in pairs(groups) do
      all[name] = spec
    end
  end
  return all
end

local function loaded(name)
  if name == "nimblevim" then
    return true
  end
  local ok, config = pcall(require, "lazy.core.config")
  local plugin = ok and config.plugins[name]
  return plugin and plugin._.loaded ~= nil or false
end

local place = require("nimblevim.theme").add(function(p)
  local out = {}
  for name, groups in pairs(M.by_plugin(p)) do
    if loaded(name) then
      for group, spec in pairs(groups) do
        out[group] = spec
      end
    end
  end
  return out
end)

-- cybu, outline and iron set plain colours once, at load, so a switch to another scheme clears them
-- for good. Under any scheme but Nimble, a cleared one gets back what the plugin itself would set.
local function refill()
  local function get(name)
    return vim.api.nvim_get_hl(0, { name = name, link = false })
  end
  local function empty(name)
    return vim.tbl_isempty(vim.api.nvim_get_hl(0, { name = name }))
  end
  local fill = {
    ["cybu.nvim"] = {
      CybuFocus = { fg = get("Normal").fg, bg = get("Visual").bg },
      CybuAdjacent = { fg = get("Comment").fg, bg = get("Comment").bg },
      CybuBackground = { link = "Normal" },
      CybuBorder = { link = "FloatBorder" },
      CybuInfobar = { link = "StatusLine" },
    },
    ["outline.nvim"] = {
      OutlineCurrent = { fg = get("String").fg, bg = get("CursorLine").bg },
      OutlineGuides = { fg = get("Comment").fg },
      OutlineFoldMarker = { fg = get("Normal").fg },
      OutlineDetails = { link = "Comment" },
      OutlineLineno = { link = "LineNr" },
      OutlineJumpHighlight = { link = "Visual" },
      OutlineHelpTip = { link = "Comment" },
      OutlineStatusFt = { link = "Type" },
      OutlineStatusProvider = { link = "Special" },
      OutlineStatusError = { link = "ErrorMsg" },
      OutlineKeymapHelpKey = { link = "Special" },
      OutlineKeymapHelpDisabled = { link = "Comment" },
    },
    ["iron.nvim"] = { IronLastSent = { italic = true } },
  }
  for plugin, groups in pairs(fill) do
    if loaded(plugin) then
      for name, spec in pairs(groups) do
        if empty(name) then
          vim.api.nvim_set_hl(0, name, spec)
        end
      end
    end
  end
end

-- A plugin that copies our groups into its own (indent-blankline) does so at setup and on
-- ColorScheme: run its ColorScheme handlers once more after its groups are set.
local function rerun_handlers(name)
  local dir = require("lazy.core.config").plugins[name].dir
  local groups = {}
  for _, au in ipairs(vim.api.nvim_get_autocmds({ event = "ColorScheme" })) do
    local info = au.callback and au.group and debug.getinfo(au.callback, "S")
    if info and vim.startswith(info.source, "@" .. dir .. "/") then
      groups[au.group] = true
    end
  end
  for id in pairs(groups) do
    vim.api.nvim_exec_autocmds("ColorScheme", { group = id, pattern = "nimble", modeline = false })
  end
end

local group = vim.api.nvim_create_augroup("nimblevim.theme.plugins", { clear = true })
vim.api.nvim_create_autocmd("User", {
  group = group,
  pattern = "LazyLoad",
  callback = function(ev)
    if vim.g.colors_name ~= "nimble" then
      return
    end
    local p = require("nimblevim.theme.palette")
    local groups = M.by_plugin(p)[ev.data]
    if groups then
      local set = require("nimblevim.theme.nimble").set
      set(groups)
      -- Additions made after this file's (the start screen's, lua/user's) still win.
      require("nimblevim.theme").apply_extras(set, p, place + 1)
      rerun_handlers(ev.data)
    end
  end,
})
vim.api.nvim_create_autocmd("ColorScheme", {
  group = group,
  callback = function()
    if vim.g.colors_name ~= "nimble" then
      refill()
    end
  end,
})

return M
