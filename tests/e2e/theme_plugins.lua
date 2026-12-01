-- The Nimble colours on every plugin (theme_plugins.json: all 45 modules on). With every plugin
-- loaded and the windows that define their groups late opened once: no plugin group resolves to a
-- colour outside the Nimble family (file-type icons and colour swatches excepted), none a plugin
-- draws with is left empty, and :colorscheme nimble again leaves theme/plugins.lua's groups as they
-- are. The status line has a colour per mode and its own colours follow a switch to tokyonight.
local t = require("e2e.helper")

local ok, pending = t.wait_lazy(300000)
t.check("lazy.nvim has nothing left to install", ok, pending)
t.check("the scheme is nimble", vim.g.colors_name == "nimble", vim.g.colors_name)
t.check("theme/plugins.lua is registered at start", package.loaded["nimblevim.theme.plugins"] ~= nil)

local p = require("nimblevim.theme.palette")
local plugins = require("nimblevim.theme.plugins")
local nimble = require("nimblevim.theme.nimble")

local function hex(n)
  return type(n) == "number" and ("#%06x"):format(n) or n
end
local function hl(name)
  return vim.api.nvim_get_hl(0, { name = name, link = false })
end

-- The groups Neovim defines itself, from a clean nvim.
local core_file = vim.fn.stdpath("cache") .. "/theme_plugins_core.txt"
vim
  .system({
    vim.v.progpath,
    "--clean",
    "--headless",
    "-c",
    "lua vim.fn.writefile(vim.tbl_keys(vim.api.nvim_get_hl(0, {})), " .. vim.inspect(core_file) .. ")",
    "-c",
    "qa!",
  })
  :wait(30000)
local core = {}
for _, name in ipairs(vim.fn.readfile(core_file)) do
  core[name] = true
end
t.check("Neovim's own groups are listed", vim.tbl_count(core) > 300, vim.tbl_count(core))
for name in pairs(nimble.groups(p)) do
  core[name] = true
end

-- A small git project, so the windows that need one have something to show.
local proj = vim.fn.stdpath("cache") .. "/theme_plugins"
vim.fn.delete(proj, "rf")
vim.fn.mkdir(proj .. "/src", "p")
vim.fn.writefile(
  { "local M = {}", "", "function M.sum(list)", "  return #list", "end", "", "return M" },
  proj .. "/src/a.lua"
)
vim.fn.writefile(
  { "# Title", "", "## Two", "", "Some `code`.", "", "```lua", "local x = 1", "```" },
  proj .. "/notes.md"
)
local git = { "git", "-C", proj, "-c", "user.name=t", "-c", "user.email=t@t" }
vim.system(vim.list_extend(vim.deepcopy(git), { "init", "-q" })):wait()
vim.system(vim.list_extend(vim.deepcopy(git), { "add", "-A" })):wait()
vim.system(vim.list_extend(vim.deepcopy(git), { "commit", "-qm", "one" })):wait()
vim.fn.writefile({ "local M = {}", "-- changed" }, proj .. "/src/a.lua")
vim.cmd.cd(proj)

local Config = require("lazy.core.config")
local names = {}
for name, plugin in pairs(Config.plugins) do
  if plugin._.installed and name ~= "tokyonight.nvim" then
    names[#names + 1] = name
  end
end
table.sort(names)
local failed = {}
for _, name in ipairs(names) do
  local loaded, err = pcall(require("lazy").load, { plugins = { name } })
  if not loaded then
    failed[#failed + 1] = name .. ": " .. tostring(err)
  end
end
t.check("every plugin loads", #failed == 0, table.concat(failed, "\n"))

local function close_floats()
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    if vim.api.nvim_win_is_valid(win) and vim.api.nvim_win_get_config(win).relative ~= "" then
      pcall(vim.api.nvim_win_close, win, true)
    end
  end
end
local opened = {}
local function open(name, fn)
  local done, err = pcall(fn)
  vim.wait(400)
  close_floats()
  t.keys("<Esc>")
  if not done then
    opened[#opened + 1] = name .. ": " .. tostring(err)
  end
end
open("files", function()
  vim.cmd.edit("notes.md")
  vim.cmd.edit("src/a.lua")
end)
open("file tree", function()
  vim.cmd("Neotree show")
  vim.wait(800)
  vim.cmd("Neotree close")
end)
open("finder", function()
  require("telescope.builtin").find_files()
  vim.wait(800)
  vim.cmd.stopinsert()
end)
open("lazy.nvim", function()
  require("lazy").show()
end)
open("Mason", function()
  vim.cmd("Mason")
end)
open("leap", function()
  require("leap.highlight"):init()
end)
open("diagnostics list", function()
  vim.cmd("Trouble diagnostics open")
  vim.wait(500)
  vim.cmd("Trouble diagnostics close")
end)
open("outline", function()
  vim.cmd("Outline")
  vim.wait(800)
  vim.cmd("OutlineClose")
end)
open("diff viewer", function()
  vim.cmd("DiffviewOpen")
  vim.wait(1500)
  vim.cmd("DiffviewClose")
end)
open("test runner", function()
  require("neotest").summary.open()
  vim.wait(300)
  require("neotest").summary.close()
end)
open("terminal", function()
  local term = require("nimblevim.util.terminal")
  term.toggle()
  vim.wait(300)
  term.toggle()
  vim.fn.jobstop(vim.b[term.buf()].terminal_job_id)
end)
open("completion", function()
  vim.cmd.edit("src/a.lua")
  require("cmp").complete()
  vim.wait(500)
  require("cmp").close()
end)
open("message", function()
  vim.notify("theme")
end)
open("buffer switcher", function()
  require("cybu").cycle("next")
end)
open("start screen", function()
  vim.cmd("Alpha")
  vim.wait(300)
  vim.cmd("bdelete!")
end)
open("panel", function()
  require("nimblevim.panel").open()
  vim.wait(300)
  require("nimblevim.panel").close()
end)
t.check("the plugin windows open", #opened == 0, table.concat(opened, "\n"))

-- The Nimble family: the palette, the scheme's own colours, the shades theme/plugins.lua mixes.
local family = {}
local function allow(c)
  if c then
    family[hex(c):lower()] = true
  end
end
for _, c in pairs(p) do
  allow(c)
end
for _, spec in pairs(nimble.groups(p)) do
  if type(spec) == "table" then
    allow(spec.fg)
    allow(spec.bg)
    allow(spec.sp)
  end
end
for _, c in pairs(nimble.terminal(p)) do
  allow(c)
end
for _, c in pairs(plugins.tones(p)) do
  allow(c)
end

-- Colours that are data, not theme: file-type icons, colour swatches and hints, blame age, and
-- leap's dimmed label (it mixes one from LeapLabel itself).
local DATA = { "DevIcon", "^Tw_", "^colorizer", "^LspDocumentColor", "^GitSignsColorTemp", "^LeapLabelDimmed$" }
-- nvim-scrollbar's black that never shows: the special colour that keeps its blend-only groups
-- alive, and the marks of signify (not brought), whose empty source groups give black.
local ANCHOR = { ["^Scrollbar"] = "sp", ["^Scrollbar.*Signify"] = "fg" }
-- Defined empty on purpose: dropbar's inactive-window kinds and render-markdown's padding.
local EMPTY_OK = { "^DropBarKind.*NC$", "^RenderMarkdownPadding$" }
local function matches(name, patterns)
  for _, pat in ipairs(patterns) do
    if name:find(pat) then
      return true
    end
  end
  return false
end

local function visible(r)
  return (r.fg or r.bg or r.sp or r.reverse or r.bold or r.italic or r.underline or r.undercurl or r.blend) ~= nil
end

local function audit()
  local outside, empty, dangling = {}, {}, {}
  for name, raw in pairs(vim.api.nvim_get_hl(0, {})) do
    -- Vim syntax groups (lowercase: runtime syntax files, fugitive) link to standard groups.
    if not core[name] and name:find("^%u") then
      local r = hl(name)
      if not matches(name, DATA) then
        for _, key in ipairs({ "fg", "bg", "sp" }) do
          local anchor = false
          for pat, k in pairs(ANCHOR) do
            anchor = anchor or (k == key and name:find(pat) ~= nil)
          end
          if r[key] and not family[hex(r[key])] and not anchor then
            outside[#outside + 1] = name .. " " .. key .. "=" .. hex(r[key])
          end
        end
      end
      if raw.link and vim.fn.hlexists(raw.link) == 0 then
        dangling[#dangling + 1] = name .. " -> " .. raw.link
      end
      if not visible(r) and not matches(name, EMPTY_OK) then
        empty[#empty + 1] = name
      end
    end
  end
  table.sort(outside)
  table.sort(empty)
  table.sort(dangling)
  return outside, empty, dangling
end

local outside, empty, dangling = audit()
t.check("no plugin group has a colour outside the Nimble family", #outside == 0, table.concat(outside, "\n"))
t.check("no plugin group is left empty", #empty == 0, table.concat(empty, "\n"))
t.check("no plugin group links to a missing group", #dangling == 0, table.concat(dangling, "\n"))

local drawn = {
  "AlphaHeader",
  "AlphaButtons",
  "AlphaShortcut",
  "AlphaFooter",
  "NimbleWindowPick",
  "IronLastSent",
  "CopilotSuggestion",
  "LeapLabel",
  "MultiCursor",
  "MultiCursorMain",
  "HydraRed",
  "HydraBlue",
}
local missing = vim.tbl_filter(function(name)
  return vim.tbl_isempty(hl(name))
end, drawn)
t.check("the groups the modules draw with have colours", #missing == 0, table.concat(missing, ", "))
local unblocked = vim.tbl_filter(function(name)
  return hl(name).bg == nil
end, { "IlluminatedWordText", "IlluminatedWordRead", "IlluminatedWordWrite" })
t.check("references to the word under the cursor sit on a block", #unblocked == 0, table.concat(unblocked, ", "))

-- theme/plugins.lua's groups, as set, after the plugins' own ColorScheme handlers ran again.
vim.cmd.colorscheme("nimble")
vim.wait(200)
local changed = {}
for name, spec in pairs(plugins.groups(p)) do
  local got = vim.api.nvim_get_hl(0, { name = name })
  if type(spec) == "string" then
    if got.link ~= spec then
      changed[#changed + 1] = name .. " -> " .. tostring(got.link)
    end
  else
    for _, key in ipairs({ "fg", "bg", "sp" }) do
      if hex(got[key]) ~= spec[key] then
        changed[#changed + 1] = ("%s %s=%s, not %s"):format(name, key, hex(got[key]), spec[key])
      end
    end
  end
end
table.sort(changed)
t.check("a second :colorscheme nimble keeps every plugin colour", #changed == 0, table.concat(changed, "\n"))
outside, empty = audit()
t.check(
  "and still nothing outside the family or empty",
  #outside + #empty == 0,
  table.concat(outside, "\n") .. table.concat(empty, "\n")
)

-- The tabs: current, visible, hidden and modified told apart.
local tabs = {}
for _, group in ipairs({ "Current", "Visible", "Hidden", "ModifiedCurrent", "ModifiedVisible", "ModifiedHidden" }) do
  local r = hl("MiniTabline" .. group)
  tabs[#tabs + 1] = hex(r.fg) .. hex(r.bg)
end
t.check("the six tab looks differ", #vim.fn.uniq(vim.fn.sort(vim.deepcopy(tabs))) == 6, vim.inspect(tabs))

-- The status line: lualine takes lua/lualine/themes/nimble.lua, one colour per mode.
vim.cmd.edit("src/a.lua")
local modes = {}
for mode, c in pairs({ normal = p.func, insert = p.leaf, visual = p.keyword, replace = p.error, command = p.number }) do
  local r = hl("lualine_a_" .. mode)
  t.check("lualine's " .. mode .. " block is " .. c, hex(r.bg) == c and hex(r.fg) == p.bg_deep, vim.inspect(r))
  modes[c] = true
end
t.check("five modes, five colours", vim.tbl_count(modes) == 5)

-- The status line's own colours: the file type's, per scheme.
local function filetype_colour()
  require("lualine").refresh({ force = true, place = { "statusline" } })
  local eval = vim.api.nvim_eval_statusline(vim.o.statusline, { highlights = true })
  local col = eval.str:find(" lua ", 1, true)
  local group
  for _, h in ipairs(eval.highlights) do
    if col and h.start <= col then
      group = h.group
    end
  end
  return group and hl(group) or {}, eval.str
end
local ft, str = filetype_colour()
t.check(
  "the file type shows in blue on the raised background",
  hex(ft.fg) == p.func and hex(ft.bg) == p.bg_raised,
  vim.inspect(ft) .. " " .. str
)

-- Switched from the Settings tab, as the user does.
local panel = require("nimblevim.panel")
local function choose_theme()
  panel.open("settings")
  t.check("the Settings tab is open", panel.is_open() and panel.info().tab == "settings")
  local row
  for i, line in ipairs(panel.lines()) do
    if line:match("^   Colour theme  ") then
      row = i
    end
  end
  t.check("it has the Colour theme row", row ~= nil, vim.inspect(panel.lines()))
  vim.api.nvim_win_set_cursor(panel.info().win, { row, 0 })
  t.check("the panel has the focus", vim.api.nvim_get_current_win() == panel.info().win, vim.bo.filetype)
  t.check("in normal mode", vim.fn.mode() == "n", vim.fn.mode())
  t.keys("<CR>")
  t.check(
    "the theme changed",
    (panel.info().message or ""):find("Colour theme is", 1, true) ~= nil,
    panel.info().message
  )
  t.keys("q")
  vim.wait(300)
end

choose_theme()
t.check("switched to tokyonight", vim.startswith(vim.g.colors_name or "", "tokyonight"), vim.g.colors_name)
ft, str = filetype_colour()
t.check(
  "under tokyonight the file type has its tokyonight colours",
  hex(ft.fg) == "#7aa2f7",
  vim.inspect(ft) .. " " .. str
)
t.check("under tokyonight lualine's normal block is not Nimble's", hex(hl("lualine_a_normal").bg) ~= p.func)
-- A group Nimble set comes back after the switch as the plugin's own default, not blank: nothing is
-- empty that a start under tokyonight (nimble.json now says tokyonight) fills.
local start_file = vim.fn.stdpath("cache") .. "/theme_plugins_tokyonight.json"
vim.fn.delete(start_file)
vim
  .system({
    vim.v.progpath,
    "--headless",
    "-c",
    "lua for n, p in pairs(require('lazy.core.config').plugins) do"
      .. " if p._.installed then pcall(require('lazy').load, { plugins = { n } }) end end",
    "-c",
    "lua vim.wait(500)",
    "-c",
    "lua local out = {} for n in pairs(vim.api.nvim_get_hl(0, {})) do"
      .. " out[n] = vim.api.nvim_get_hl(0, { name = n, link = false }) end"
      .. " vim.fn.writefile({ vim.json.encode(out) }, "
      .. vim.inspect(start_file)
      .. ")",
    "-c",
    "qa!",
  }, { stdin = false })
  :wait(120000)
local at_start = vim.fn.filereadable(start_file) == 1 and vim.json.decode(vim.fn.readfile(start_file)[1]) or {}
t.check("a start under tokyonight reports its groups", next(at_start) ~= nil)
_, empty = audit()
empty = vim.tbl_filter(function(name)
  return at_start[name] ~= nil and visible(at_start[name])
end, empty)
t.check(
  "under tokyonight no plugin group is blank that a tokyonight start fills",
  #empty == 0,
  table.concat(empty, "\n")
)

choose_theme()
ft = filetype_colour()
t.check("back on nimble the file type is blue again", hex(ft.fg) == p.func, vim.inspect(ft))
t.check("and the tabs have Nimble colours again", hex(hl("MiniTablineCurrent").bg) == p.bg)
