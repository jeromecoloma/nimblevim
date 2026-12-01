-- The panel's layout and key labels in a real session, at the sizes people use: names in full from
-- 100 columns on, the state against the right edge, the details beside the list when there is
-- room, Option keys named by their chord, the <C-_> twins folded into their Ctrl-/ key, and the
-- Keys tab on the active keys until "a".
local t = require("e2e.helper")

t.check("lazy.nvim has nothing left to install", t.wait_lazy(300000))
local modules = require("nimblevim.modules")
local panel = require("nimblevim.panel")
local restart = require("nimblevim.panel.restart")

local function lines()
  return panel.lines()
end
local function find(pattern, plain)
  for i, line in ipairs(lines()) do
    if line:find(pattern, 1, plain) then
      return i, line
    end
  end
end
local function footer()
  return panel.footer()
end
local function details_of(name)
  for i, line in ipairs(lines()) do
    if line:find(name, 1, true) then
      vim.api.nvim_win_set_cursor(panel.info().win, { i, 0 })
      vim.api.nvim_exec_autocmds("CursorMoved", { buffer = panel.info().buf })
      return table.concat(panel.details(), "\n")
    end
  end
  return ""
end
local function resize(cols, rows)
  vim.o.columns, vim.o.lines = cols, rows
  vim.api.nvim_exec_autocmds("VimResized", {})
end
local function module_row(mod)
  for _, line in ipairs(lines()) do
    local rest = line:match("^   ● (.*)$") or line:match("^   ○ (.*)$")
    if rest and (rest == mod.name or vim.startswith(rest, mod.name .. "  ")) then
      return line
    end
  end
end

t.keys(",m")
for _, size in ipairs({ { 160, 45 }, { 100, 30 }, { 80, 24 } }) do
  resize(size[1], size[2])
  local at = ("%dx%d"):format(size[1], size[2])
  local width = vim.api.nvim_win_get_config(panel.info().win).width
  local narrow = panel.info().narrow
  local cut, misplaced, wide
  for _, mod in ipairs(modules.all()) do
    local line = module_row(mod)
    local st = (require("nimblevim.panel.modules").short[restart.module_state(mod.id)] or {})[1]
    if not line then
      cut = cut or mod.name
    elseif st and (vim.fn.strdisplaywidth(line) ~= width - 2 or not vim.endswith(line, "  " .. st)) then
      misplaced = misplaced or line
    end
  end
  for _, l in ipairs(lines()) do
    if vim.fn.strdisplaywidth(l) > width then
      wide = wide or l
    end
  end
  if size[1] >= 100 then
    t.check("no module name is cut at " .. at, cut == nil, cut)
  end
  t.check("the state ends two cells from the edge at " .. at, misplaced == nil, misplaced)
  t.check(
    "the details sit beside the list from 150 columns on, at " .. at,
    narrow == (size[1] < 120) and (narrow or width == 52),
    vim.inspect({ narrow, width })
  )
  t.check("no line is wider than the panel at " .. at, wide == nil, wide)
end

local mac = modules.get("keys.mac-option")
resize(160, 45)
local option = details_of("Option-key shortcuts (Mac)")
if vim.fn.has("mac") == 1 then
  t.check(
    "the Option keys details name chords",
    option:find("Shift-Option-F", 1, true) and not option:find("Ï", 1, true),
    option
  )
else
  t.check("off a Mac the Option keys details say it maps nothing", option:find("Mac only", 1, true), option)
end
local term = details_of("Floating terminal")
t.check("the terminal details list Ctrl-/ once", select(2, term:gsub("Ctrl%-/ ", "")) == 1, term)

t.keys("2")
t.check("2 shows Keys", panel.info().tab == "keys")
t.check("the footer offers a every key", footer():find("a every key, working or not", 1, true) ~= nil, footer())
t.check(
  "by default no row is a key that does nothing now",
  find("not built yet$") == nil and find("  off$") == nil and find("replaced by yours$") == nil,
  table.concat(lines(), "\n")
)
t.check("an off module is left out", find("   PYTHON REPL", true) == nil)
if mac and modules.running(mac.id) and vim.fn.has("mac") == 1 then
  local _, grep = find("^   Shift%-Option%-F ")
  t.check("Shift-Option-F, with its desc", grep and grep:match("Search text in files") ~= nil, grep)
  local _, go1 = find("^   Option%-1 ")
  t.check("Option-1", go1 and go1:find("Go to buffer 1", 1, true) and not go1:find("(Option", 1, true), go1)
end
local typed = vim
  .iter({ "Ï", "∏", "¨", "€", "¡", "™", "£", "¢", "∞", "§", "¶", "•", "ª", "º", "”", "’" })
  :find(function(ch)
    return find("   " .. ch .. " ", true) ~= nil
  end)
t.check("no key reads as the character macOS types", typed == nil, typed)
t.check("no Ctrl-_ row: the twins are folded", find("Ctrl-_", true) == nil and find("<C-_>", true) == nil)
local _, hide = find("^   Ctrl%-/ .*Hide the floating terminal")
t.check("the terminal's Ctrl-/ key is there", hide ~= nil, table.concat(lines(), "\n"))

t.keys("a")
t.keys("gg")
t.check("a shows them all", footer():find("a only keys that work", 1, true) ~= nil, footer())
t.check("an off module's keys are back, marked", find("   PYTHON REPL  off", true) ~= nil)
t.keys("a")
t.check("a again: active only", find("   PYTHON REPL", true) == nil)
t.keys("q")
t.check("q closes", not panel.is_open())
