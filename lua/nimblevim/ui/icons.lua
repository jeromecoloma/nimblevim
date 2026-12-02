-- Every icon Nimble Vim draws, from one map: the board kit's (.lavish icon kit, KIT.md "Icon map"),
-- glyph for glyph. A Nerd Font is required; there is no text fallback.
--
-- A role is { name = "git.modified", glyph = "", hl = "NimbleIconAmber", codepoint = 0xEADE }.
-- Names are the kit's roles, lower case, spaces as "_", under their kit group: file.*, folder.*
-- (closed, open, empty), chevron.* (closed, open), git.*, diagnostic.*, kind.*, mark.*, ui.*,
-- markdown.*, reason.* (lazy.nvim load reasons), heading.* (the kit's "Heading only").
-- The hl groups are the NimbleIcon<Colour> groups of the theme (theme/nimble.lua), fg only, so an
-- icon keeps the cell's background (a selected row, a bar).
--
--   icons.roles               every role, in the kit's order
--   icons.get(name)           a role by name, or nil
--   icons.file(path)          a file's role by name and extension; file.text for any other file
--   icons.folder(state?)      "closed" (default), "open" or "empty"
--   icons.kind(kind, completion?)  an LSP kind by name ("Method") or number: a SymbolKind, or a
--                             CompletionItemKind when completion is true; kind.text when unknown
--   icons.diagnostic(severity)  vim.diagnostic.severity number or name ("WARN", "warning", "Error")
--   icons.git(state)          added, modified, deleted, renamed, untracked, ignored, staged,
--                             conflict, or a git status letter (A M D R ? ! U); nil for clean
--   icons.heading(text)       the muted icon of a section heading (KIT.md "Heading icons"); nil
--                             when the heading has none
--   icons.filetype(name)      a filetype or code block language's file.* role; file.text when
--                             unknown
--   icons.chunk(role)         { glyph .. " ", hl }: the icon and its one space cell, for a row's
--                             chunk list; role is a role or a name
local M = {}

-- { name, codepoint, colour }, as KIT.md lists them.
local MAP = {
  -- File types
  { "file.php", 0xE608, "Purple" }, -- nf-seti-php
  { "file.blade", 0xE73F, "Peach" }, -- nf-dev-laravel
  { "file.js", 0xE60C, "Amber" }, -- nf-seti-javascript
  { "file.ts", 0xE628, "Blue" }, -- nf-seti-typescript
  { "file.vue", 0xE6A0, "Teal" }, -- nf-seti-vue
  { "file.css", 0xE614, "Cyan" }, -- nf-seti-css
  { "file.html", 0xE60E, "Peach" }, -- nf-seti-html
  { "file.json", 0xE60B, "Amber" }, -- nf-seti-json
  { "file.yaml", 0xE6A8, "Purple" }, -- nf-seti-yml
  { "file.markdown", 0xE73E, "Text" }, -- nf-dev-markdown
  { "file.lua", 0xE620, "Blue" }, -- nf-seti-lua
  { "file.python", 0xE606, "Amber" }, -- nf-seti-python
  { "file.rust", 0xE68B, "Peach" }, -- nf-seti-rust
  { "file.dart", 0xE64C, "Cyan" }, -- nf-seti-dart
  { "file.shell", 0xE691, "Teal" }, -- nf-seti-shell
  { "file.docker", 0xE650, "Blue" }, -- nf-seti-docker
  { "file.git", 0xE702, "Peach" }, -- nf-dev-git
  { "file.env", 0xF4EC, "Amber" }, -- nf-oct-key_asterisk
  { "file.lock", 0xE672, "Muted" }, -- nf-seti-lock
  { "file.image", 0xE60D, "Purple" }, -- nf-seti-image
  { "file.sql", 0xE64D, "Cyan" }, -- nf-seti-db
  { "file.toml", 0xE6B2, "Peach" }, -- nf-custom-toml
  { "file.text", 0xE64E, "Muted" }, -- nf-seti-text
  -- Folders, and the chevrons of a tree
  { "folder.closed", 0xE5FF, "Muted" }, -- nf-custom-folder
  { "folder.open", 0xE5FE, "Bright" }, -- nf-custom-folder_open
  { "folder.empty", 0xF114, "Muted" }, -- nf-fa-folder_o
  { "chevron.closed", 0xEAB6, "Muted" }, -- nf-cod-chevron_right
  { "chevron.open", 0xEAB4, "Muted" }, -- nf-cod-chevron_down
  -- Git
  { "git.branch", 0xEA68, "Muted" }, -- nf-cod-source_control
  { "git.added", 0xEADC, "Leaf" }, -- nf-cod-diff_added
  { "git.modified", 0xEADE, "Amber" }, -- nf-cod-diff_modified
  { "git.deleted", 0xEADF, "Red" }, -- nf-cod-diff_removed
  { "git.renamed", 0xEAE0, "Blue" }, -- nf-cod-diff_renamed
  { "git.untracked", 0xEB59, "Purple" }, -- nf-cod-star_full
  { "git.ignored", 0xEADD, "Num" }, -- nf-cod-diff_ignored
  { "git.staged", 0xEAB2, "Leaf" }, -- nf-cod-check
  { "git.conflict", 0xEAFE, "Red" }, -- nf-cod-git_merge
  { "git.commit", 0xEAFC, "Muted" }, -- nf-cod-git_commit
  { "git.author", 0xEB99, "Muted" }, -- nf-cod-account
  { "git.diff", 0xEAE1, "Muted" }, -- nf-cod-diff
  { "git.stash", 0xEA98, "Muted" }, -- nf-cod-archive
  -- Diagnostics
  { "diagnostic.error", 0xEA87, "Red" }, -- nf-cod-error
  { "diagnostic.warning", 0xEA6C, "Amber" }, -- nf-cod-warning
  { "diagnostic.info", 0xEA74, "Blue" }, -- nf-cod-info
  { "diagnostic.hint", 0xEA61, "Teal" }, -- nf-cod-lightbulb
  { "diagnostic.ok", 0xEBA4, "Leaf" }, -- nf-cod-pass
  { "diagnostic.diagnostics", 0xEAB3, "Muted" }, -- nf-cod-checklist
  -- Symbol kinds
  { "kind.class", 0xEB5B, "Cyan" }, -- nf-cod-symbol_class
  { "kind.interface", 0xEB61, "Cyan" }, -- nf-cod-symbol_interface
  { "kind.method", 0xEA8C, "Blue" }, -- nf-cod-symbol_method
  { "kind.function", 0xF0295, "Blue" }, -- nf-md-function
  { "kind.constructor", 0xF08EA, "Blue" }, -- nf-md-hammer
  { "kind.property", 0xEB65, "Teal" }, -- nf-cod-symbol_property
  { "kind.field", 0xEB5F, "Teal" }, -- nf-cod-symbol_field
  { "kind.variable", 0xEA88, "Peach" }, -- nf-cod-symbol_variable
  { "kind.constant", 0xEB5D, "Amber" }, -- nf-cod-symbol_constant
  { "kind.enum", 0xEA95, "Cyan" }, -- nf-cod-symbol_enum
  { "kind.enum_member", 0xEB5E, "Teal" }, -- nf-cod-symbol_enum_member
  { "kind.namespace", 0xEA8B, "Cyan" }, -- nf-cod-symbol_namespace
  { "kind.keyword", 0xEB62, "Purple" }, -- nf-cod-symbol_keyword
  { "kind.snippet", 0xEB66, "Muted" }, -- nf-cod-symbol_snippet
  { "kind.text", 0xEA93, "Muted" }, -- nf-cod-symbol_key
  { "kind.file", 0xEB60, "Muted" }, -- nf-cod-symbol_file
  { "kind.folder", 0xEA83, "Muted" }, -- nf-cod-folder
  -- Marks
  { "mark.on", 0xF0135, "Leaf" }, -- nf-md-checkbox_marked_outline
  { "mark.off", 0xF0131, "Muted" }, -- nf-md-checkbox_blank_outline
  { "mark.chosen", 0xF043E, "Blue" }, -- nf-md-radiobox_marked
  { "mark.not_chosen", 0xF0130, "Muted" }, -- nf-md-checkbox_blank_circle_outline
  { "mark.present", 0xEA71, "Leaf" }, -- nf-cod-circle_filled
  { "mark.absent", 0xEBB5, "Muted" }, -- nf-cod-circle_large
  { "mark.modified", 0xF444, "Amber" }, -- nf-oct-dot_fill
  { "mark.pending", 0xF43A, "Muted" }, -- nf-oct-clock
  { "mark.running", 0xF0772, "Blue" }, -- nf-md-loading
  { "mark.update", 0xEBFF, "Blue" }, -- nf-cod-arrow_circle_up
  { "mark.locked", 0xEA75, "Muted" }, -- nf-cod-lock
  { "mark.recording", 0xEBA7, "Red" }, -- nf-cod-record
  { "mark.pinned", 0xEBA0, "Muted" }, -- nf-cod-pinned
  { "mark.none", 0xEABD, "Muted" }, -- nf-cod-circle_slash
  { "mark.more_below", 0xEA9A, "Muted" }, -- nf-cod-arrow_down
  -- Interface
  { "ui.nimble_vim", 0xF032A, "Leaf" }, -- nf-md-leaf
  { "ui.module", 0xEAE6, "Muted" }, -- nf-cod-extensions
  { "ui.plugin", 0xEB29, "Muted" }, -- nf-cod-package
  { "ui.tools", 0xEB6D, "Muted" }, -- nf-cod-tools
  { "ui.keys", 0xEA65, "Muted" }, -- nf-cod-record_keys
  { "ui.settings", 0xEAF8, "Muted" }, -- nf-cod-gear
  { "ui.preset", 0xEBD2, "Muted" }, -- nf-cod-layers
  { "ui.health", 0xEB31, "Muted" }, -- nf-cod-pulse
  { "ui.search", 0xEA6D, "Muted" }, -- nf-cod-search
  { "ui.filter", 0xEAF1, "Muted" }, -- nf-cod-filter
  { "ui.terminal", 0xEA85, "Muted" }, -- nf-cod-terminal
  { "ui.repl", 0xF07B7, "Muted" }, -- nf-md-console_line
  { "ui.ai", 0xEC10, "Muted" }, -- nf-cod-sparkle
  { "ui.copilot", 0xEC1E, "Muted" }, -- nf-cod-copilot
  { "ui.chat", 0xEAC7, "Muted" }, -- nf-cod-comment_discussion
  { "ui.send", 0xEC0F, "Muted" }, -- nf-cod-send
  { "ui.test", 0xEA79, "Muted" }, -- nf-cod-beaker
  { "ui.test_output", 0xEB9D, "Muted" }, -- nf-cod-output
  { "ui.play", 0xEB2C, "Muted" }, -- nf-cod-play
  { "ui.outline", 0xEB86, "Muted" }, -- nf-cod-list_tree
  { "ui.buffers", 0xEAF0, "Muted" }, -- nf-cod-files
  { "ui.jump", 0xEBF8, "Muted" }, -- nf-cod-target
  { "ui.multi_cursor", 0xF05E7, "Muted" }, -- nf-md-cursor_text
  { "ui.rename", 0xF0455, "Muted" }, -- nf-md-rename_box
  { "ui.code_action", 0xEB13, "Muted" }, -- nf-cod-lightbulb_autofix
  { "ui.restart", 0xEAD2, "Muted" }, -- nf-cod-debug_restart
  { "ui.split_right", 0xEB56, "Muted" }, -- nf-cod-split_horizontal
  { "ui.split_below", 0xEB57, "Muted" }, -- nf-cod-split_vertical
  { "ui.recent", 0xEA82, "Muted" }, -- nf-cod-history
  { "ui.new_file", 0xEA7F, "Muted" }, -- nf-cod-new_file
  { "ui.new_folder", 0xEA80, "Muted" }, -- nf-cod-new_folder
  { "ui.quit", 0xEA6E, "Muted" }, -- nf-cod-sign_out
  { "ui.help", 0xEB32, "Muted" }, -- nf-cod-question
  { "ui.close", 0xEA76, "Muted" }, -- nf-cod-close
  -- Markdown
  { "markdown.heading_1", 0xF026B, "Blue" }, -- nf-md-format_header_1
  { "markdown.heading_2", 0xF026C, "Cyan" }, -- nf-md-format_header_2
  { "markdown.heading_3", 0xF026D, "Teal" }, -- nf-md-format_header_3
  { "markdown.bullet", 0xEB8A, "Muted" }, -- nf-cod-circle_small_filled
  { "markdown.bullet_2", 0xEC07, "Muted" }, -- nf-cod-circle_small
  { "markdown.link", 0xEB15, "Blue" }, -- nf-cod-link
  { "markdown.quote", 0xEB33, "Muted" }, -- nf-cod-quote
  { "markdown.swatch", 0xF0764, "Text" }, -- nf-md-square
  -- Load reasons
  { "reason.event", 0xEA86, "Purple" }, -- nf-cod-symbol_event
  { "reason.start", 0xEB44, "Teal" }, -- nf-cod-rocket
  { "reason.source", 0xEAE9, "Cyan" }, -- nf-cod-file_code
  { "reason.filetype", 0xEA7B, "Peach" }, -- nf-cod-file
  { "reason.command", 0xEBC4, "Amber" }, -- nf-cod-terminal_cmd
  { "reason.require", 0xF08B1, "Peach" }, -- nf-md-language_lua
  -- Heading only
  { "heading.needs", 0xEB2D, "Muted" }, -- nf-cod-plug
  { "heading.needed_by", 0xEB36, "Muted" }, -- nf-cod-references
  { "heading.mode", 0xE62B, "Muted" }, -- nf-custom-vim
  { "heading.choices", 0xEB85, "Muted" }, -- nf-cod-list_selection
  { "heading.value", 0xEA90, "Muted" }, -- nf-cod-symbol_numeric
  { "heading.takes_effect", 0xEA77, "Muted" }, -- nf-cod-sync
  { "heading.saved_in", 0xEB4B, "Muted" }, -- nf-cod-save
  { "heading.what_for", 0xEB26, "Muted" }, -- nf-cod-note
  { "heading.switches_on", 0xEA60, "Muted" }, -- nf-cod-add
  { "heading.switches_off", 0xEB3B, "Muted" }, -- nf-cod-remove
  { "heading.look_at", 0xEA70, "Muted" }, -- nf-cod-eye
  { "heading.gone_quiet", 0xF04B2, "Muted" }, -- nf-md-sleep
  { "heading.editor", 0xEA73, "Muted" }, -- nf-cod-edit
  { "heading.languages", 0xEAC4, "Muted" }, -- nf-cod-code
  { "heading.look", 0xEB5C, "Muted" }, -- nf-cod-symbol_color
}

M.roles = {}
local by_name = {}
for _, r in ipairs(MAP) do
  local role = { name = r[1], glyph = vim.fn.nr2char(r[2]), hl = "NimbleIcon" .. r[3], codepoint = r[2] }
  M.roles[#M.roles + 1] = role
  by_name[role.name] = role
end

---@return { name: string, glyph: string, hl: string, codepoint: integer }?
function M.get(name)
  return by_name[name]
end

local NAMES = {
  artisan = "shell",
  dockerfile = "docker",
  ["compose.yml"] = "docker",
  ["compose.yaml"] = "docker",
  ["docker-compose.yml"] = "docker",
  ["docker-compose.yaml"] = "docker",
  [".gitignore"] = "git",
  [".gitattributes"] = "git",
  [".gitmodules"] = "git",
  [".env"] = "env",
}

local EXTENSIONS = {
  php = "php",
  js = "js",
  mjs = "js",
  cjs = "js",
  ts = "ts",
  tsx = "ts",
  vue = "vue",
  css = "css",
  scss = "css",
  html = "html",
  json = "json",
  yml = "yaml",
  yaml = "yaml",
  md = "markdown",
  lua = "lua",
  py = "python",
  rs = "rust",
  dart = "dart",
  sh = "shell",
  zsh = "shell",
  bash = "shell",
  lock = "lock",
  png = "image",
  jpg = "image",
  jpeg = "image",
  gif = "image",
  svg = "image",
  webp = "image",
  sql = "sql",
  sqlite = "sql",
  toml = "toml",
  txt = "text",
}

function M.file(path)
  local name = vim.fs.basename(path or ""):lower()
  local role = NAMES[name]
  if not role and vim.startswith(name, ".env.") then
    role = "env"
  elseif not role and vim.endswith(name, ".blade.php") then
    role = "blade"
  end
  role = role or EXTENSIONS[name:match("%.([^.]+)$") or ""] or "text"
  return by_name["file." .. role]
end

function M.folder(state)
  return by_name["folder." .. (state or "closed")]
end

-- LSP kind names (both enums) to kit roles. Types are cyan, callables blue, members teal, variables
-- peach, constants amber, keywords purple; the rest falls back to kind.text.
local KINDS = {
  Text = "text",
  Method = "method",
  Function = "function",
  Constructor = "constructor",
  Field = "field",
  Variable = "variable",
  Class = "class",
  Struct = "class",
  Object = "class",
  Interface = "interface",
  Module = "namespace",
  Namespace = "namespace",
  Package = "namespace",
  Property = "property",
  Enum = "enum",
  EnumMember = "enum_member",
  Constant = "constant",
  Keyword = "keyword",
  Snippet = "snippet",
  File = "file",
  Folder = "folder",
  Key = "text",
}

function M.kind(kind, completion)
  if type(kind) == "number" then
    local protocol = vim.lsp.protocol
    kind = (completion and protocol.CompletionItemKind or protocol.SymbolKind)[kind]
  end
  return by_name["kind." .. (KINDS[kind] or "text")]
end

local SEVERITIES = { "error", "warning", "info", "hint" }
local SEVERITY_NAMES = { error = 1, warn = 2, warning = 2, info = 3, information = 3, hint = 4 }

function M.diagnostic(severity)
  if type(severity) == "string" then
    severity = SEVERITY_NAMES[severity:lower()]
  end
  return by_name["diagnostic." .. (SEVERITIES[severity] or "error")]
end

local LETTERS = {
  A = "added",
  M = "modified",
  D = "deleted",
  R = "renamed",
  ["?"] = "untracked",
  ["!"] = "ignored",
  U = "conflict",
}
local STATES = {
  added = true,
  modified = true,
  deleted = true,
  renamed = true,
  untracked = true,
  ignored = true,
  staged = true,
  conflict = true,
}

function M.git(state)
  state = LETTERS[state] or state
  return STATES[state] and by_name["git." .. state] or nil
end

-- Heading texts, lower case, to roles. A heading is looked up whole, then without a leading tab
-- number ("1 Modules") or a trailing count ("Loaded (12)"), then up to its first comma.
local HEADINGS = {
  modules = "ui.module",
  keys = "ui.keys",
  settings = "ui.settings",
  presets = "ui.preset",
  health = "ui.health",
  editor = "heading.editor",
  languages = "heading.languages",
  git = "git.branch",
  look = "heading.look",
  tools = "ui.tools",
  ai = "ui.ai",
  needs = "heading.needs",
  ["needed by"] = "heading.needed_by",
  installs = "ui.tools",
  plugins = "ui.plugin",
  core = "ui.nimble_vim",
  mode = "heading.mode",
  from = "ui.module",
  works = "diagnostic.ok",
  ["more from"] = "ui.keys",
  ["keys in"] = "ui.keys",
  ["core options"] = "ui.nimble_vim",
  choices = "heading.choices",
  value = "heading.value",
  ["takes effect"] = "heading.takes_effect",
  ["saved in"] = "heading.saved_in",
  yours = "git.author",
  ["switches on"] = "heading.switches_on",
  ["switches off"] = "heading.switches_off",
  ["stays on"] = "heading.needs",
  ["not a module"] = "mark.none",
  ["leaves alone"] = "mark.locked",
  ["needs a look"] = "heading.look_at",
  ["all good"] = "diagnostic.ok",
  ["worth knowing"] = "diagnostic.info",
  ["programs on your path"] = "ui.terminal",
  ["optional programs"] = "ui.terminal",
  ["plugin updates"] = "mark.update",
  ["plugins with updates"] = "mark.update",
  ["nimble vim"] = "ui.nimble_vim",
  ["plugins gone quiet"] = "heading.gone_quiet",
  ["what for"] = "heading.what_for",
  ["used by"] = "heading.needed_by",
  ["recent files"] = "ui.recent",
  ["lazy.nvim"] = "ui.plugin",
  loaded = "mark.present",
  ["not loaded"] = "mark.absent",
  ["mason.nvim"] = "ui.tools",
  installed = "mark.present",
  ["git status"] = "git.branch",
  head = "git.branch",
  help = "ui.help",
  staged = "git.staged",
  unstaged = "git.modified",
  changes = "git.modified",
  untracked = "git.untracked",
  unmerged = "git.conflict",
  stashes = "git.stash",
  ["diff viewer"] = "git.diff",
  change = "git.diff",
  diagnostics = "diagnostic.diagnostics",
  tests = "ui.test",
  ["last run"] = "ui.recent",
  ["test output"] = "ui.test_output",
  outline = "ui.outline",
  rename = "ui.rename",
  ["code actions"] = "ui.code_action",
  restart = "ui.restart",
  ["add file"] = "ui.new_file",
  ["multi-cursor"] = "ui.multi_cursor",
  ["add selections"] = "heading.switches_on",
  ["change them"] = "heading.editor",
  leave = "ui.quit",
  terminal = "ui.terminal",
  ["python repl"] = "ui.repl",
  ["ai assistant"] = "ui.ai",
  assistant = "ui.ai",
  you = "git.author",
  ["copilot suggestion"] = "ui.copilot",
  conflicts = "git.conflict",
}

-- "More from <module>", "Keys in <tab>", "Change 1 of 2": the words before the variable part.
local PREFIXES = { "more from", "keys in", "change" }

local function heading_name(text)
  text = vim.trim(text:lower())
  local tries = { text, (text:gsub("^%d+%s+", "")), (text:gsub("%s*%(%d+%)$", "")), vim.trim(text:match("^[^,]*")) }
  for _, t in ipairs(tries) do
    if HEADINGS[t] then
      return HEADINGS[t]
    end
  end
  for _, p in ipairs(PREFIXES) do
    if vim.startswith(text, p .. " ") then
      return HEADINGS[p]
    end
  end
end

function M.heading(text)
  local role = by_name[heading_name(text or "") or ""]
  return role and vim.tbl_extend("force", role, { hl = "NimbleIconMuted" })
end

function M.chunk(role)
  role = type(role) == "string" and by_name[role] or role
  return { role.glyph .. " ", role.hl }
end

-- A filetype or a code block's language ("python", "sh", "javascript") to its file.* role, as
-- icons.file() gives it for a file of that type; file.text when unknown.
local FILETYPES = {
  python = "python",
  javascript = "js",
  javascriptreact = "js",
  typescript = "ts",
  typescriptreact = "ts",
  markdown = "markdown",
  rust = "rust",
  dockerfile = "docker",
  gitignore = "git",
  gitattributes = "git",
  gitconfig = "git",
  blade = "blade",
  text = "text",
}

function M.filetype(name)
  name = (name or ""):lower()
  return by_name["file." .. (FILETYPES[name] or EXTENSIONS[name] or "text")]
end

return M
