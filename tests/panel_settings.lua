-- Run with: make test
-- The Settings tab without lazy.nvim: the real modules, the fixture modules of tests/fixtures, one
-- more written here with one setting of each kind, and a nimble.json in a temp folder.
local root = vim.fn.getcwd()
vim.opt.rtp:prepend(root)
vim.opt.rtp:prepend(root .. "/tests/fixtures/rtp")

local function check(name, ok, detail)
  if not ok then
    io.stderr:write("FAIL " .. name .. (detail and (": " .. tostring(detail)) or "") .. "\n")
    os.exit(1)
  end
  io.stdout:write("ok   " .. name .. "\n")
end

local dir = vim.fn.tempname()
vim.env.XDG_STATE_HOME = dir .. "/state"
vim.fn.mkdir(dir .. "/lua/nimblevim/modules/fixture", "p")
vim.fn.writefile({
  "local M = {",
  '  id = "fixture.kinds",',
  '  name = "Kinds fixture",',
  '  group = "Fixture",',
  "  default = true,",
  "  applied = {},",
  "}",
  "M.settings = {",
  '  flag = { label = "A flag", desc = "Yes or no", default = true },',
  '  width = { label = "Width", desc = "A number", default = 80 },',
  '  name = { label = "Name", desc = "Free text, used now", default = "nimble",',
  "    apply = function(v) M.applied.name = v end },",
  '  list = { label = "List", desc = "A table", default = { "a", "b" } },',
  '  broken = { label = "Broken", desc = "Its apply fails", choices = { "x", "y" }, default = "x",',
  '    apply = function() error("boom") end },',
  "}",
  "return M",
}, dir .. "/lua/nimblevim/modules/fixture/kinds.lua")
vim.opt.rtp:prepend(dir)
vim.g.nimblevim_state_path = dir .. "/nimble.json"
vim.o.swapfile = false
vim.o.columns, vim.o.lines = 160, 45

vim.notify = function() end

local state = require("nimblevim.state")
state.write({ modules = { ["fixture.on"] = false } })

require("nimblevim").setup({})
local panel = require("nimblevim.panel")
local restart = require("nimblevim.panel.restart")
local settings = require("nimblevim.panel.settings")
local modules = require("nimblevim.modules")
local options = require("nimblevim.config.options")
local icons = require("nimblevim.ui.icons")
local ICON = "[\192-\255][\128-\191]*"
local CHOSEN, NOT_CHOSEN = icons.get("mark.chosen").glyph, icons.get("mark.not_chosen").glyph
local OPEN = icons.get("chevron.open").glyph

local function lines()
  return panel.lines()
end
local function body()
  return table.concat(lines(), "\n")
end
local function find(text)
  for i, line in ipairs(lines()) do
    if line:find(text, 1, true) then
      return i, line
    end
  end
end
-- A group heading: its muted icon, then the title.
local function heading(title)
  for i, line in ipairs(lines()) do
    if line:match("^  " .. ICON .. " " .. vim.pesc(title)) then
      return i, line
    end
  end
end
local function row(label)
  for i, line in ipairs(lines()) do
    if line:match("^    " .. vim.pesc(label) .. "  ") then
      return i, line
    end
  end
end
local function on_row(label)
  local i = row(label)
  check("row " .. label .. " is shown", i ~= nil, body())
  vim.api.nvim_win_set_cursor(panel.info().win, { i, 0 })
  vim.api.nvim_exec_autocmds("CursorMoved", { buffer = panel.info().buf })
end
-- The value at the right of a row, and the details of a row.
local function value(label)
  local _, line = row(label)
  local v = line and line:match("^    " .. vim.pesc(label) .. "%s+(.-)$")
  return v and (v:gsub("^" .. ICON .. " ", ""))
end
local function details(label)
  on_row(label)
  return table.concat(panel.details(), "\n")
end
local function effect(label)
  return details(label):match("Takes effect%s+([^\n]*)")
end
local function press(label, key)
  on_row(label)
  panel.press(key)
  local _, line = row(label)
  return line
end
local function message()
  return panel.info().message or ""
end
local function saved(id, key)
  return vim.tbl_get(state.read(), "settings", id, key)
end
local function footer()
  return panel.footer()
end

-- Rows.

panel.open("settings")
check("open('settings') shows Settings", panel.info().tab == "settings")
check("Core options come first", lines()[1]:match("^  " .. ICON .. " CORE OPTIONS$") ~= nil, lines()[1])
local _, indent = row("Indent width")
check(
  "a row has the label, and the value at the right",
  indent and indent:match("^    Indent width%s+2$") ~= nil,
  indent
)
check(
  "the header says everything is at its default",
  vim.endswith(panel.header(), "everything at its default"),
  panel.header()
)
local d = details("Indent width")
check(
  "the details have the label and the description",
  d:find("^Indent width\n" .. vim.pesc(options.settings.indent_width.desc)),
  d
)
check(
  "the choices, the one in use marked",
  d:find(vim.pesc(CHOSEN) .. " 2%s+in use · the default") and d:find(NOT_CHOSEN .. " 4", 1, true),
  d
)
check(
  "a choice's note starts after its 14-cell name",
  d:find(CHOSEN .. " 2" .. string.rep(" ", 13) .. "in use", 1, true),
  d
)
check("when a change takes effect", effect("Indent width") == "at once", d)
check("where it is saved", d:find("Saved in      nimble.json, under settings.core.indent_width", 1, true), d)
check("one line per setting", lines()[4] == "", lines()[4])
local order = vim.tbl_map(function(name)
  return (heading(name:upper()))
end, { "Core options", "Formatting", "PHP / Laravel / Blade", "Kinds fixture", "Off by default" })
check("groups in the Modules tab's order", vim.iter(order):all(function(i)
  return i ~= nil
end) and vim.deep_equal(order, vim.fn.sort(vim.deepcopy(order), "n")), vim.inspect(order))
check("modules without settings are left out", heading("FINDER") == nil)
check("PHP version row", value("PHP version") == "8.4", value("PHP version"))
check("Format on save is off by default", value("Format on save") == "no", value("Format on save"))
local _, format_line = row("Format on save")
check(
  "a yes/no value has its checkbox, empty for no",
  format_line:find("  " .. icons.get("mark.off").glyph .. " no$") ~= nil,
  format_line
)
check("no raw key names where there is a label", not body():find("php_version", 1, true), body())
local _, depth = row("Depth")
check("a setting without a label is named from its key", depth ~= nil, body())
check("an off module is marked in its heading", heading("OFF BY DEFAULT  module is off") ~= nil, body())
check("its rows say when they apply", effect("Size") == "when Off by default is switched on", effect("Size"))
check("a setting without apply says a change needs a restart", effect("A flag") == "after a restart", effect("A flag"))
on_row("Indent width")
local f = footer()
for _, hint in ipairs({ "space next choice", "d default", "/ filter", "[ ] group", "q close" }) do
  check("footer lists " .. hint, f:find(hint, 1, true) ~= nil, f)
end
on_row("Format on save")
f = footer()
check("space switches a yes/no", f:find("space switch", 1, true) ~= nil, f)

-- Cycling a choice, back to default, what lands in nimble.json.

local line = press("PHP version", "<CR>")
check("Enter cycles to the next choice", line:match("^    PHP version%s+8%.5$") ~= nil, line)
check("nimble.json has the new value", saved("lang.php", "php_version") == "8.5", vim.inspect(state.read()))
check("the message says it is in use now", message() == "PHP version is 8.5, in use now", message())
check("a change in use now waits for nothing", #restart.pending() == 0, vim.inspect(restart.pending()))
line = press("PHP version", "<Space>")
check("Space cycles too, round to the first", line:match("PHP version%s+8%.2$") ~= nil, line)
check("the header counts the change", vim.endswith(panel.header(), "1 changed"), panel.header())
line = press("PHP version", "d")
check("d puts the default back", line:match("PHP version%s+8%.4$") ~= nil, line)
check("nimble.json keeps only what differs", state.read().settings == nil, vim.inspect(state.read()))
press("PHP version", "d")
check("d on a default says so", message() == "PHP version is already the default", message())

-- Format on save: flips, and conform is told on each save.

local conform = modules.get("editor.format").plugins()[1].opts
check("conform does not format on save by default", conform.format_on_save(0) == nil)
line = press("Format on save", "<CR>")
check("Enter flips yes/no", line:match("Format on save%s+" .. ICON .. " yes$") ~= nil, line)
check("saved as true", saved("editor.format", "format_on_save") == true, vim.inspect(state.read()))
check("conform formats on save once it is on", type(conform.format_on_save(0)) == "table")
press("Format on save", "<CR>")
check("flipped back to the default, nothing saved", state.read().settings == nil, vim.inspect(state.read()))
check("conform stops formatting on save", conform.format_on_save(0) == nil)

-- Indent width: core, saved under "core", applied to open files that still use the old width.

local plain = vim.api.nvim_create_buf(true, false)
local own = vim.api.nvim_create_buf(true, false)
vim.bo[own].shiftwidth, vim.bo[own].tabstop = 8, 8
line = press("Indent width", "<CR>")
check("Indent width cycles to 4", line:match("Indent width%s+4$") ~= nil, line)
check(
  "saved under core",
  vim.deep_equal(state.read().settings, { core = { indent_width = 4 } }),
  vim.inspect(state.read())
)
check("new files get 4", vim.go.shiftwidth == 4 and vim.go.tabstop == 4 and vim.go.softtabstop == 4)
check("an open file on the old width follows", vim.bo[plain].shiftwidth == 4 and vim.bo[plain].tabstop == 4)
check("a file with its own width keeps it", vim.bo[own].shiftwidth == 8, vim.bo[own].shiftwidth)
options.setup()
check("the options read it at start", vim.o.shiftwidth == 4 and vim.o.tabstop == 4)
state.set_setting("core", "indent_width", 3, 2)
check("a width that is not a choice gives the default", options.get("indent_width") == 2)
press("Indent width", "d")
check("d puts 2 back", vim.go.shiftwidth == 2 and state.read().settings == nil, vim.inspect(state.read()))

-- Changes that wait for a restart.

line = press("A flag", "<CR>")
check(
  "a flag without apply waits",
  line:match("A flag%s+" .. ICON .. " no$") ~= nil and effect("A flag") == "after a restart, R restarts",
  line
)
check("saved as false", saved("fixture.kinds", "flag") == false)
check(
  "it is listed for R",
  vim.deep_equal(restart.pending(), { "Kinds fixture, A flag: no" }),
  vim.inspect(restart.pending())
)
check(
  "started without nv, the message says to quit and start again",
  message() == "A flag is no after restart. quit and start again",
  message()
)
panel.press("<Ignore>")
check(
  "and so does the footer, with no R",
  footer():find("1 pending: quit and start again", 1, true) ~= nil and not footer():find("R restart", 1, true),
  footer()
)
restart.set_code(75)
panel.press("d")
press("A flag", "<CR>")
check("started with nv, the message points at R", message() == "A flag is no after restart. R restarts now", message())
panel.press("<Ignore>")
check("the footer offers R", footer():find("R restart (1 pending)", 1, true) ~= nil, footer())
restart.set_code(nil)
line = press("A flag", "<CR>")
check("back to how it started: nothing waits", #restart.pending() == 0 and effect("A flag") == "after a restart", line)

-- Numbers and text through vim.ui.input.

local answer, asked
vim.ui.input = function(opts, cb)
  asked = opts
  cb(answer)
end
answer = "120"
line = press("Width", "<CR>")
check("a number is asked for", asked.prompt == "Width: " and asked.default == "80", vim.inspect(asked))
check("saved as a number", saved("fixture.kinds", "width") == 120, vim.inspect(state.read()))
check("the row shows it", line:match("Width%s+120$") ~= nil and effect("Width") == "after a restart, R restarts", line)
check(
  "the details ask for a value",
  details("Width"):find("Value         120\n                enter types a new value", 1, true),
  details("Width")
)
answer = "wide"
press("Width", "<CR>")
check("not a number: refused", saved("fixture.kinds", "width") == 120 and message():find("must be a number"), message())
check("as a warning", panel.info().level == "warn")
answer = nil
press("Width", "<CR>")
check("cancelled: unchanged", saved("fixture.kinds", "width") == 120)
press("Width", "d")
answer = "  hello  "
line = press("Name", "<CR>")
check("text is trimmed and saved", saved("fixture.kinds", "name") == "hello")
check("apply ran with it", modules.get("fixture.kinds").applied.name == "hello")
check("a setting with apply is in use now", line:match("Name%s+hello$") ~= nil and effect("Name") == "at once", line)
press("Name", "d")
check("d applies the default too", modules.get("fixture.kinds").applied.name == "nimble")

press("List", "<CR>")
check("a table cannot be changed here", message():find("edit it in", 1, true) ~= nil, message())
check("the table is shown on one line", select(2, row("List")):find('{ "a", "b" }', 1, true) ~= nil)

line = press("Broken", "<CR>")
check("apply failing still saves", saved("fixture.kinds", "broken") == "y")
check("and says so", message():find("could not apply it now", 1, true) and panel.info().level == "warn", message())
check("and waits for a restart", effect("Broken") == "after a restart, R restarts", line)
press("Broken", "d")
check("default again: nothing waits", #restart.pending() == 0, vim.inspect(restart.pending()))

line = press("Size", "<CR>")
check("an off module's setting is saved", saved("fixture.off", "size") == "m", vim.inspect(state.read()))
check("used when it is switched on", message() == "Size is m, used when Off by default is switched on", message())
check("nothing waits for that", #restart.pending() == 0)
check("its plugins get it", modules.get("fixture.off").plugins(modules.settings("fixture.off"))[1].opts.size == "m")
press("Size", "d")
check("nimble.json is back to the start", vim.deep_equal(state.read(), { modules = { ["fixture.on"] = false } }))

-- Filter.

panel.filter("php")
check("the filter keeps matching rows", row("PHP version") ~= nil and row("Indent width") == nil, body())
check("and their heading", heading("PHP / LARAVEL / BLADE") ~= nil)
panel.filter("intelephense")
check("the description is searched", row("PHP version") ~= nil, body())
panel.filter("")

-- Arriving from Modules with s.

local function from_modules(name)
  panel.press("1")
  for i, l in ipairs(lines()) do
    local rest = l:match("^  %S+ (.*)$")
    rest = rest and rest:gsub("^" .. ICON .. " ", "")
    if rest and (rest == name or vim.startswith(rest, name .. "  ")) then
      vim.api.nvim_win_set_cursor(panel.info().win, { i, 0 })
    end
  end
  panel.press("s")
end
from_modules("PHP / Laravel / Blade")
check("s on a module lands on its settings", vim.api.nvim_get_current_line():find("PHP version", 1, true) ~= nil)
from_modules("Formatting")
check("another module lands there", vim.api.nvim_get_current_line():find("Format on save", 1, true) ~= nil)
vim.api.nvim_win_set_cursor(panel.info().win, { 2, 0 })
from_modules("Formatting")
check("the same module again lands there again", vim.api.nvim_get_current_line():find("Format on save", 1, true) ~= nil)
panel.press("j")
panel.press("k")
check("and a redraw leaves the cursor alone", vim.api.nvim_get_current_line():find("Format on save", 1, true) ~= nil)
from_modules("Finder")
check("a module without settings says so", message() == "Finder has no settings", message())
panel.close()

-- Narrow: Enter opens a row's details under it, Space changes the row.

panel.open("settings")
vim.o.columns = 100
vim.api.nvim_exec_autocmds("VimResized", {})
check("the panel is narrow at 100 columns", panel.info().narrow)
on_row("Indent width")
check("the narrow footer offers enter open/close", footer():find("enter open/close", 1, true) ~= nil, footer())
check("and space next choice", footer():find("space next choice", 1, true) ~= nil, footer())
line = press("Indent width", "<CR>")
check(
  "Enter does not change the row when narrow",
  line:match("Indent width%s+2  " .. vim.pesc(OPEN) .. " $") ~= nil,
  line
)
check("nothing saved", state.read().settings == nil, vim.inspect(state.read()))
local block = table.concat(panel.details(), "\n")
check(
  "Enter opens the details under the row, without its name",
  block:find("^" .. vim.pesc(options.settings.indent_width.desc))
    and block:find(vim.pesc(CHOSEN) .. " 2%s+in use · the default"),
  block
)
check(
  "with when and where on one line",
  block:find("\ntakes effect at once · saved in nimble.json, under settings.core.indent_width$"),
  block
)
local at = row("Indent width")
check(
  "the block sits under the row",
  lines()[at + 1]:find(options.settings.indent_width.desc, 1, true),
  lines()[at + 1]
)
line = press("Indent width", "<Space>")
check("Space changes the row when narrow", line:match("Indent width%s+4") ~= nil, line)
press("Indent width", "d")
press("Indent width", "<CR>")
check("Enter again closes the details", #panel.details() == 0, table.concat(panel.details(), "\n"))
answer = "100"
on_row("Width")
panel.press("<CR>")
check(
  "a number's details say space types a value when narrow",
  table.concat(panel.details(), "\n"):find("space types a new value", 1, true) ~= nil,
  table.concat(panel.details(), "\n")
)
check("and Enter did not ask", saved("fixture.kinds", "width") == nil, vim.inspect(state.read()))
panel.press("<CR>")
vim.o.columns = 160
vim.api.nvim_exec_autocmds("VimResized", {})
check(
  "wide again: Enter changes the row",
  press("Format on save", "<CR>"):match("Format on save%s+" .. ICON .. " yes$") ~= nil
)
press("Format on save", "<CR>")
panel.close()

-- Every module off: core still shows.

state.write({ modules = vim.iter(modules.all()):fold({}, function(acc, m)
  acc[m.id] = false
  return acc
end) })
panel.open("settings")
check("with every module off, core still shows", row("Indent width") ~= nil, body())
check("module settings are marked off", heading("PHP / LARAVEL / BLADE  module is off") ~= nil, body())
panel.close()

vim.fn.delete(dir, "rf")
