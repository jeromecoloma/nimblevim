-- The panel's columns and key labels in a real session, at the sizes people use: names in full from
-- 100 columns on, the state column as wide as the longest state, Option keys named by their chord,
-- the <C-_> twins folded into their Ctrl-/ key, and the Keys tab on the active keys until "a".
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
  return table.concat(vim.tbl_map(function(c)
    return c[1]
  end, vim.api.nvim_win_get_config(panel.info().win).footer))
end
local function resize(cols, rows)
  vim.o.columns, vim.o.lines = cols, rows
  vim.api.nvim_exec_autocmds("VimResized", {})
end
local function module_row(mod)
  for _, line in ipairs(lines()) do
    if vim.startswith(line, " [x] " .. mod.name .. " ") or vim.startswith(line, " [ ] " .. mod.name .. " ") then
      return line
    end
  end
end

t.keys(",m")
for _, size in ipairs({ { 160, 45 }, { 100, 30 }, { 80, 24 } }) do
  resize(size[1], size[2])
  local at = ("%dx%d"):format(size[1], size[2])
  local width = vim.api.nvim_win_get_config(panel.info().win).width
  local longest = 0
  for _, mod in ipairs(modules.all()) do
    longest = math.max(longest, #restart.module_state(mod.id))
  end
  local cut, misplaced, wide
  for _, mod in ipairs(modules.all()) do
    local line = module_row(mod)
    local st = restart.module_state(mod.id)
    if not line then
      cut = cut or mod.name
    elseif vim.fn.strdisplaywidth(line) - #st ~= width - 1 - longest or not vim.endswith(line, "  " .. st) then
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
  t.check("the state column is as wide as the longest state at " .. at, misplaced == nil, misplaced)
  t.check("no line is wider than the panel at " .. at, wide == nil, wide)
end

local mac = modules.get("keys.mac-option")
local _, option = find("Option-key shortcuts (Mac)", true)
if vim.fn.has("mac") == 1 then
  t.check(
    "the Option keys row names chords",
    option and option:find("Shift-Option-F", 1, true) and not option:find("Ï", 1, true),
    option
  )
else
  t.check("off a Mac the Option keys row says it maps nothing", option and option:find("Mac only", 1, true), option)
end
local _, term = find("Floating terminal", true)
t.check("the terminal row lists Ctrl-/ once", term and select(2, term:gsub("Ctrl%-/", "")) == 1, term)

t.keys("2")
t.check("2 shows Keys", panel.info().tab == "keys")
t.check("the footer offers a all keys", footer():find("a all keys", 1, true) ~= nil, footer())
t.check(
  "by default no row is a key that does nothing now",
  find("not built yet$") == nil and find("  off$") == nil and find("replaced by yours$") == nil,
  table.concat(lines(), "\n")
)
t.check("an off module is left out", find(" PYTHON REPL", true) == nil)
if mac and modules.running(mac.id) and vim.fn.has("mac") == 1 then
  local _, grep = find("^   Shift%-Option%-F ")
  t.check("Shift-Option-F, with its desc", grep and grep:match("Search text in files$") ~= nil, grep)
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
t.check("a shows them all", footer():find("a active only", 1, true) ~= nil, footer())
t.check("an off module's keys are back, marked", find(" PYTHON REPL   off", true) ~= nil)
t.keys("a")
t.check("a again: active only", find(" PYTHON REPL", true) == nil)
t.keys("q")
t.check("q closes", not panel.is_open())
