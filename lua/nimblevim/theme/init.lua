-- Which colour scheme loads: the core setting "theme" (Settings tab), "nimble" or "tokyonight".
-- Nimble is plain Lua in this repo (colors/nimble.lua); tokyonight with the user's tweaks lives in
-- theme/tokyonight.lua and is only downloaded and loaded when chosen.
--
-- For code that colours a plugin:
--   require("nimblevim.theme.palette") returns the Nimble colours by role (bg, bg_deep, bg_raised,
--   band, selection, border, rule, fg, muted, leaf, func, keyword, type, number, error and more; see
--   that file). p.mix(a, b, amount) mixes two colours, amount 1 being a.
--   require("nimblevim.theme").color(role) gives one role's colour under the scheme in use.
--   require("nimblevim.theme").add(function(p) return { Group = { fg = p.func }, Other = "Link" } end)
--   registers more groups (a string is a link). They are set whenever the Nimble scheme loads, so
--   they survive :colorscheme nimble, and at once when it is already loaded. Under tokyonight they
--   are not set.
local M = {}

local extras = {}

function M.name()
  return require("nimblevim.config.options").get("theme")
end

-- tokyonight stays in the spec, enabled only while chosen: a fresh spec on every call, because
-- lazy.nvim re-reads the plugin list when a module or the theme is switched.
function M.spec()
  local spec = require("nimblevim.theme.tokyonight").spec()
  spec.enabled = M.name() == "tokyonight"
  return spec
end

local function run(fn, set, p)
  local ok, groups = pcall(fn, p)
  if ok and type(groups) == "table" then
    set(groups)
  else
    vim.notify("Nimble Vim: a theme addition failed: " .. tostring(groups), vim.log.levels.WARN)
  end
end

-- Returns the addition's place in the order, for apply_extras.
---@param fn fun(p: table): table<string, vim.api.keyset.highlight|string>
function M.add(fn)
  extras[#extras + 1] = fn
  if vim.g.colors_name == "nimble" then
    run(fn, require("nimblevim.theme.nimble").set, require("nimblevim.theme.palette"))
  end
  return #extras
end

-- Called by the Nimble scheme after its own groups; `from` skips the additions before it.
function M.apply_extras(set, p, from)
  for i = from or 1, #extras do
    run(extras[i], set, p)
  end
end

-- Where color() finds a role under another scheme: a group and its fg or bg.
local GROUPS = {
  bg = { "Normal", "bg" },
  bg_deep = { "StatusLine", "bg" },
  bg_raised = { "NormalFloat", "bg" },
  band = { "CursorLine", "bg" },
  cursor_line = { "CursorLine", "bg" },
  selection = { "Visual", "bg" },
  search = { "Search", "bg" },
  add_bg = { "DiffAdd", "bg" },
  diff_add = { "DiffAdd", "bg" },
  delete_bg = { "DiffDelete", "bg" },
  diff_delete = { "DiffDelete", "bg" },
  diff_change = { "DiffChange", "bg" },
  diff_text = { "DiffText", "bg" },
  reference = { "LspReferenceText", "bg" },
  border = { "FloatBorder", "fg" },
  rule = { "NonText", "fg" },
  line = { "NonText", "fg" },
  guide = { "NonText", "fg" },
  fg = { "Normal", "fg" },
  fg_bright = { "Title", "fg" },
  muted = { "Comment", "fg" },
  muted2 = { "Comment", "fg" },
  muted3 = { "LineNr", "fg" },
  faint = { "NonText", "fg" },
  gutter = { "LineNr", "fg" },
  operator = { "Operator", "fg" },
  leaf = { "String", "fg" },
  func = { "Function", "fg" },
  keyword = { "Keyword", "fg" },
  type = { "Type", "fg" },
  key_bright = { "Special", "fg" },
  param = { "@variable.parameter", "fg" },
  property = { "@property", "fg" },
  number = { "Number", "fg" },
  constant = { "Constant", "fg" },
  error = { "DiagnosticError", "fg" },
  warn = { "DiagnosticWarn", "fg" },
  info = { "DiagnosticInfo", "fg" },
  hint = { "DiagnosticHint", "fg" },
  ok = { "DiagnosticOk", "fg" },
  git_add = { "Added", "fg" },
  git_change = { "Changed", "fg" },
  git_delete = { "Removed", "fg" },
}

-- A palette role's colour, "#rrggbb": the palette's under Nimble; under another scheme the colour of
-- the group that plays that role, or the palette's when the scheme leaves it unset.
---@param role string
---@return string
function M.color(role)
  local own = rawget(require("nimblevim.theme.palette"), role)
  if not own then
    error("Nimble Vim: no colour role " .. tostring(role), 2)
  end
  local from = GROUPS[role]
  if vim.g.colors_name == "nimble" or not from then
    return own
  end
  local value = vim.api.nvim_get_hl(0, { name = from[1], link = false })[from[2]]
  return value and ("#%06x"):format(value) or own
end

local function is_tokyonight()
  return vim.startswith(vim.g.colors_name or "", "tokyonight")
end

-- Switches the colour scheme now. Errors when tokyonight cannot be installed or loaded. Call it after
-- the setting is saved: the spec lazy.nvim takes is built from the saved choice, not from `name`.
function M.use(name)
  if name ~= "tokyonight" then
    return vim.cmd.colorscheme("nimble")
  end
  if not package.loaded["tokyonight"] then
    local live, why = require("nimblevim.modules.live").add({})
    if not live then
      error(why or "lazy.nvim did not take tokyonight", 0)
    end
    -- Its config sets the scheme.
    require("lazy").load({ plugins = { "tokyonight.nvim" } })
  end
  if not is_tokyonight() then
    pcall(vim.cmd.colorscheme, require("nimblevim.theme.tokyonight").colorscheme)
  end
  if not is_tokyonight() then
    error("tokyonight did not load", 0)
  end
end

-- At start, from the core options: tokyonight has loaded by now if it is chosen (its priority is
-- above nimblevim's); if it could not be, Nimble's colours are used instead of Neovim's.
function M.setup()
  require("nimblevim.theme.plugins")
  require("nimblevim.theme.nimble").defaults()
  if M.name() == "tokyonight" then
    if is_tokyonight() then
      return
    end
    vim.notify("Nimble Vim: tokyonight is not installed yet, using the Nimble colours", vim.log.levels.WARN)
  end
  vim.cmd.colorscheme("nimble")
end

return M
