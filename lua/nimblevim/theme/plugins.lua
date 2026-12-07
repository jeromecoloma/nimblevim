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

  -- Finder, in the shared frame (ui/picker.lua): the field on the deep background, the list and the
  -- preview on the editor's. Borders and titles are not drawn.
  g["telescope.nvim"] = {
    TelescopeNormal = { fg = p.fg, bg = p.bg },
    TelescopeBorder = { fg = p.bg, bg = p.bg },
    TelescopeTitle = { fg = p.bg, bg = p.bg },
    TelescopeResultsTitle = "TelescopeTitle",
    TelescopePreviewTitle = "TelescopeTitle",
    TelescopePromptNormal = { fg = p.fg, bg = p.bg_deep },
    TelescopePromptBorder = { fg = p.bg_deep, bg = p.bg_deep },
    TelescopePromptTitle = { fg = p.fg_bright, bg = p.bg, bold = true },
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
    NimbleFinderSelText = { fg = p.fg_bright, bg = p.selection, nocombine = true },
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
    NeoTreeCursorLine = { bg = p.selection },
    NeoTreeStatusLine = "StatusLine",
    NeoTreeStatusLineNC = "StatusLineNC",
    NeoTreeRootName = { fg = p.fg_bright, bold = true },
    NeoTreeDirectoryName = { fg = p.func },
    NeoTreeDirectoryIcon = { fg = p.func },
    NeoTreeFileName = { fg = p.fg },
    NeoTreeFileIcon = { fg = p.muted },
    NeoTreeFileNameOpened = { fg = p.constant },
    NeoTreeSymbolicLinkTarget = { fg = p.type },
    NeoTreeIndentMarker = { fg = p.line },
    NeoTreeExpander = { fg = p.muted },
    NeoTreeDimText = { fg = p.muted3 },
    NeoTreeDotfile = { fg = p.fg },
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
    NeoTreeGitUntracked = { fg = p.git_add },
    NeoTreeGitIgnored = { fg = p.muted3 },
  }

  -- The command line's box (modules/ui/messages.lua): border, title and icon in the key colour, a
  -- search's in the colour of search matches.
  g["noice.nvim"] = {
    NoiceCmdlinePopup = { fg = p.fg, bg = p.bg },
    NoiceCmdlinePopupBorder = { fg = p.type, bg = p.bg },
    NoiceCmdlinePopupTitle = { fg = p.type, bg = p.bg },
    NoiceCmdlineIcon = { fg = p.type },
    NoiceCmdlinePopupBorderSearch = { fg = p.number, bg = p.bg },
    NoiceCmdlineIconSearch = { fg = p.number },
  }

  -- Completion menu
  local cmp = {
    CmpItemAbbr = { fg = p.fg },
    CmpItemAbbrMatch = { fg = p.func, bold = true },
    CmpItemAbbrMatchFuzzy = { fg = p.func },
    CmpItemAbbrDeprecated = { fg = p.muted, strikethrough = true },
    CmpItemMenu = { fg = p.muted },
    CmpItemKind = { fg = p.muted },
    CmpItemSelected = { fg = p.fg_bright },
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
    GitSignsCurrentLineBlame = { fg = p.muted, italic = true },
    GitSignsDiffStaged = { fg = p.muted },
    -- Its own previews, the inline one too, as the change preview (gp): the text in its colour.
    GitSignsAddPreview = "NimbleHunkAdd",
    GitSignsDeletePreview = "NimbleHunkDelete",
    GitSignsDeleteVirtLn = "NimbleHunkDelete",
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

  -- Diff viewer: every changed line is on the deep background, its text red on the left and green
  -- on the right (git.diffview maps the diff groups per side and colours the text), filler hatched
  -- in the rule colour, a rule between the sides.
  g["diffview-plus.nvim"] = {
    DiffviewDiffAdd = { bg = p.diff_add },
    DiffviewDiffDeleteDim = { fg = p.rule, bg = p.bg },
    DiffviewWinSeparator = { fg = p.rule, bg = p.bg },
    DiffviewFilePanelTitle = { fg = p.fg_bright, bold = true },
    DiffviewFilePanelCounter = { fg = p.muted },
    DiffviewFilePanelFileName = { fg = p.fg },
    DiffviewFilePanelSelected = { fg = p.fg_bright, bold = true },
    DiffviewFilePanelInsertions = { fg = p.git_add },
    DiffviewFilePanelDeletions = { fg = p.git_delete },
    DiffviewFolderName = { fg = p.func },
    DiffviewNonText = { fg = p.muted },
    DiffviewStatusModified = { fg = p.git_change },
  }

  -- The guide on the current block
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
    DropBarIconUISeparator = "NimbleCrumb",
  }

  -- Markdown rendering: each heading's icon and text in its level's colour (the board kit's for
  -- levels 1 to 3), code on the deep background, the table's lines in the frame line colour.
  local md = {
    RenderMarkdownCode = { bg = p.bg_deep },
    RenderMarkdownCodeInfo = { fg = p.muted },
    RenderMarkdownCodeInline = { fg = p.fg, bg = p.bg_deep },
    RenderMarkdownBullet = { fg = p.keyword },
    RenderMarkdownDash = { fg = p.line },
    RenderMarkdownTableHead = { fg = p.border },
    RenderMarkdownTableRow = { fg = p.border },
  }
  local levels = { p.func, p.type, p.property, p.leaf, p.number, p.constant }
  for i = 1, 6 do
    md["RenderMarkdownH" .. i .. "Bg"] = { bg = t["h" .. i .. "_bg"] }
    md["RenderMarkdownH" .. i] = { fg = levels[i], bold = true }
    md["@markup.heading." .. i .. ".markdown"] = { fg = levels[i], bold = true }
  end
  g["render-markdown.nvim"] = md

  -- Diagnostics list: a bottom bar on the deep background, the previewed range as a selection.
  g["trouble.nvim"] = {
    TroubleNormal = { fg = p.fg, bg = p.bg_deep },
    TroubleNormalNC = "TroubleNormal",
    TroubleText = { fg = p.fg },
    TroubleCount = "NimbleListMeta",
    TroublePreview = { bg = p.selection },
    TroubleNimbleSelected = { fg = p.fg_bright },
  }

  -- Git status: muted labels and counts, bright headings and refs, the status letters as changes.
  g["vim-fugitive"] = {
    fugitiveHeader = { fg = p.muted },
    fugitiveHelpHeader = "fugitiveHeader",
    fugitiveHelpTag = { fg = p.type, bold = true },
    fugitiveSymbolicRef = { fg = p.fg_bright },
    fugitiveHash = { fg = p.fg_bright },
    fugitiveHeading = { fg = p.fg_bright, bold = true },
    fugitiveUntrackedHeading = "fugitiveHeading",
    fugitiveUnstagedHeading = "fugitiveHeading",
    fugitiveStagedHeading = "fugitiveHeading",
    fugitiveCount = { fg = p.muted },
    fugitiveModifier = { fg = p.git_change },
    fugitiveUntrackedModifier = { fg = p.git_add },
    fugitiveUnstagedModifier = "fugitiveModifier",
    fugitiveStagedModifier = "fugitiveModifier",
    FugitiveNimbleSelected = { fg = p.fg_bright },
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
    LazyNormal = { fg = p.fg, bg = p.bg },
    LazyBackdrop = { bg = p.bg },
    LazyH1 = { fg = p.bg_deep, bg = p.leaf, bold = true },
    LazyH2 = { fg = p.fg_bright, bold = true },
    LazyButton = { fg = p.fg, bg = p.bg_deep },
    LazyButtonActive = { fg = p.bg_deep, bg = p.leaf, bold = true },
    NimbleLazyButton = { fg = p.fg, bg = p.bg_deep, nocombine = true },
    LazySpecial = { fg = p.type },
    LazyComment = { fg = p.muted },
    LazyReasonEvent = { fg = p.keyword },
    LazyReasonStart = { fg = p.property },
    LazyReasonPlugin = { fg = p.func },
    LazyReasonFt = { fg = p.param },
    LazyReasonCmd = { fg = p.number },
    LazyReasonSource = { fg = p.type },
    LazyProgressDone = { fg = p.func },
    LazyProgressTodo = { fg = p.line },
  }
  g["mason.nvim"] = {
    MasonNormal = { fg = p.fg, bg = p.bg },
    MasonBackdrop = { bg = p.bg },
    MasonHeader = { fg = p.fg_bright, bg = p.selection, bold = true },
    MasonHeaderSecondary = { fg = p.fg_bright, bg = p.selection, bold = true },
    MasonHeading = { fg = p.fg_bright, bold = true },
    MasonHighlight = { fg = p.type, bold = true },
    MasonHighlightBlock = { fg = p.bg_deep, bg = p.type },
    MasonHighlightBlockBold = { fg = p.bg_deep, bg = p.func, bold = true },
    MasonHighlightSecondary = { fg = p.type, bold = true },
    MasonHighlightBlockSecondary = { fg = p.bg_deep, bg = p.func },
    MasonHighlightBlockBoldSecondary = { fg = p.bg_deep, bg = p.leaf, bold = true },
    MasonLink = { fg = p.func, underline = true },
    MasonMuted = { fg = p.muted },
    MasonMutedBlock = { fg = p.muted, bg = p.bg_deep },
    MasonMutedBlockBold = { fg = p.muted, bg = p.bg_deep, bold = true },
  }

  -- Crate popup (Cargo.toml): enabled features in the added colour, ones another feature turns on
  -- in blue, the version pills on the selection colour like the tool installer's. Versions, features
  -- and dependencies are plain text (the plugin links them to None).
  g["crates.nvim"] = {
    CratesNvimPopupVersion = { fg = p.fg },
    CratesNvimPopupFeature = { fg = p.fg },
    CratesNvimPopupDependency = { fg = p.fg },
    CratesNvimPopupEnabled = { fg = p.ok },
    CratesNvimPopupTransitive = { fg = p.info },
    CratesNvimPopupPillText = { fg = p.fg_bright, bg = p.selection },
    CratesNvimPopupPillBorder = { fg = p.selection },
  }

  -- Jump on screen: the window's text muted on the editor's background, over any block, what was
  -- typed bright in each match, the labels dark on a peach block (f and t mark their stops so too).
  g["flash.nvim"] = {
    FlashBackdrop = { fg = p.muted, bg = p.bg, nocombine = true },
    FlashMatch = { fg = p.fg_bright, bold = true, nocombine = true },
    FlashCurrent = "FlashMatch",
    FlashLabel = { fg = p.bg_deep, bg = p.param, bold = true, nocombine = true },
  }

  -- AI: Copilot's suggestion text, in the comment colour and italic.
  g["copilot.vim"] = {
    CopilotSuggestion = { fg = p.muted, italic = true },
    CopilotAnnotation = { fg = p.muted3 },
  }

  -- The scrollbar: the thumb on the selection colour. Its public group is set too, with no
  -- blend, so the 1% of the window below that show_through mixes into it does not shift the colour.
  g["nvim-scrollbar"] = {
    NimbleScrollThumb = { bg = p.selection },
    ScrollbarThumb = { bg = p.selection, blend = 0 },
  }

  -- Multi-cursor: every selection on the selection colour, its last character a cursor cell
  -- (ui/multicursor.lua), solid on the main one.
  g["multicursors.nvim"] = {
    MultiCursor = { bg = p.selection },
    MultiCursorMain = { bg = p.selection },
    MultiCursorCursor = { fg = p.bg, bg = p.muted },
    MultiCursorMainCursor = { fg = p.bg, bg = p.fg },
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

  -- The window picker of the file tree, as a key cap.
  g.nimblevim = {
    NimbleWindowPick = { fg = p.type, bg = p.selection, bold = true },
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

-- A plugin that copies our groups into its own does so at setup and on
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

return M
