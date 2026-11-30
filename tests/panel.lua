-- Run with: make test
-- The panel without lazy.nvim: the fixture modules of tests/fixtures, one more written here that
-- has keys and no plugins, and a nimble.json in a temp folder.
local root = vim.fn.getcwd()
vim.opt.rtp:prepend(root)
vim.opt.rtp:prepend(root .. "/tests/fixtures/rtp")
vim.opt.rtp:prepend(root .. "/tests/fixtures/user")

local function check(name, ok, detail)
  if not ok then
    io.stderr:write("FAIL " .. name .. (detail and (": " .. tostring(detail)) or "") .. "\n")
    os.exit(1)
  end
  io.stdout:write("ok   " .. name .. "\n")
end

local dir = vim.fn.tempname()
vim.fn.mkdir(dir .. "/lua/nimblevim/modules/fixture", "p")
vim.fn.writefile({
  "return {",
  '  id = "fixture.plain",',
  '  name = "Plain keys",',
  '  group = "Fixture",',
  "  default = false,",
  "  keys = {",
  [[    { "n", "<leader>zp", "<cmd>echo 'plain'<cr>", desc = "Plain fixture key" },]],
  [[    { "n", "<leader>zq", desc = "Plain key not built yet" },]],
  [[    { "n", "<leader>zr", "<cmd>echo 'no desc'<cr>" },]],
  [[    { "n", "<leader>zs", desc = "A plugin's own key", builtin = "fixture-plugin" },]],
  "  },",
  "}",
}, dir .. "/lua/nimblevim/modules/fixture/plain.lua")
vim.fn.writefile({
  "return {",
  '  id = "fixture.extra",',
  '  name = "Extra",',
  '  group = "Fixture",',
  "  default = false,",
  "}",
}, dir .. "/lua/nimblevim/modules/fixture/extra.lua")
vim.opt.rtp:prepend(dir)
vim.g.nimblevim_state_path = dir .. "/nimble.json"
vim.o.swapfile = false
vim.o.columns, vim.o.lines = 160, 45

local notes = {}
vim.notify = function(msg)
  notes[#notes + 1] = msg
end

local state = require("nimblevim.state")
-- fixture.on starts off, so fixture.base is not needed by anything.
state.write({ modules = { ["fixture.on"] = false } })

require("nimblevim").setup({})
local panel = require("nimblevim.panel")
local restart = require("nimblevim.panel.restart")

local function lines()
  return panel.lines()
end
local function find(text, from)
  for i, line in ipairs(lines()) do
    if i >= (from or 1) and line:find(text, 1, true) then
      return i, line
    end
  end
end
local function row_of(name)
  for i, line in ipairs(lines()) do
    if line:match("^ %[[x ]%] " .. vim.pesc(name) .. " ") then
      return i, line
    end
  end
end
local function on_row(name)
  local i = row_of(name)
  check("row " .. name .. " is shown", i ~= nil, table.concat(lines(), "\n"))
  vim.api.nvim_win_set_cursor(panel.info().win, { i, 0 })
end
local function text(chunks)
  return table.concat(vim.tbl_map(function(c)
    return c[1]
  end, chunks or {}))
end
local function config()
  return vim.api.nvim_win_get_config(panel.info().win)
end
local function json()
  return state.read()
end
local function snapshot()
  local maps = 0
  for _, mode in ipairs({ "n", "x", "i", "o" }) do
    maps = maps + #vim.api.nvim_get_keymap(mode)
  end
  return {
    wins = #vim.api.nvim_list_wins(),
    bufs = #vim.api.nvim_list_bufs(),
    -- matchparen queues a once-only SafeState autocmd on cursor moves; headless never runs it.
    autocmds = #vim.tbl_filter(function(a)
      return a.event ~= "SafeState"
    end, vim.api.nvim_get_autocmds({})),
    maps = maps,
    win = vim.api.nvim_get_current_win(),
  }
end

check(",m opens the panel", vim.fn.maparg(",m", "n", false, true).callback ~= nil)
check(",k opens the key cheat sheet", vim.fn.maparg(",k", "n", false, true).callback ~= nil)
check(":Nimble exists", vim.fn.exists(":Nimble") == 2)

-- Open and close leave nothing behind.

local before = snapshot()
vim.cmd("Nimble")
local info = panel.info()
check(":Nimble opens the panel", panel.is_open() and info.tab == "modules")
check("the panel is a floating window", config().relative == "editor")
check("the cursor is in the panel", vim.api.nvim_get_current_win() == info.win)
local title = text(config().title)
check("title names Nimble Vim", title:find("Nimble Vim", 1, true) ~= nil, title)
check("title is the tab bar", title:find("[Modules]  Keys  Settings  Presets  Health", 1, true) ~= nil, title)
local foot = text(config().footer)
for _, hint in ipairs({ "space toggle", "enter details", "/ filter", "q close" }) do
  check("footer lists " .. hint, foot:find(hint, 1, true) ~= nil, foot)
end
check("no s settings on a module without settings", not foot:find("s settings", 1, true), foot)
check("no d default on a module at its default", not foot:find("d default", 1, true), foot)
check("footer has no restart while nothing waits", not foot:find("restart", 1, true), foot)
check("window bar invites a filter", vim.wo[info.win].winbar:find("type to filter", 1, true) ~= nil)
panel.press("q")
local after = snapshot()
check("q closes the panel", not panel.is_open())
check(
  "closing leaves no window, buffer, autocmd or mapping",
  vim.deep_equal(before, after),
  vim.inspect({ before, after })
)
check("the autocmd group is gone", not pcall(vim.api.nvim_get_autocmds, { group = "nimblevim_panel" }))

panel.open()
panel.press("<Esc>")
check("Esc closes the panel", not panel.is_open())
panel.open()
vim.cmd("quit")
vim.wait(50)
check(":quit in the panel cleans up too", vim.deep_equal(before, snapshot()), vim.inspect({ before, snapshot() }))

-- Modules: groups in the plan's order, rows, states.

panel.open("modules")
local order = {}
for _, h in ipairs({ " EDITOR", " LANGUAGES", " GIT", " LOOK", " TOOLS", " AI", " FIXTURE" }) do
  local i = vim.iter(ipairs(lines())):find(function(_, l)
    return l == h
  end)
  order[#order + 1] = i or -1
end
local sorted = vim.deepcopy(order)
table.sort(sorted)
check("group headings in the plan's order", order[1] == 1 and vim.deep_equal(order, sorted), vim.inspect(order))
check("Finder is the first module", lines()[2]:match("^ %[x%] Finder ") ~= nil, lines()[2])
local php = row_of("PHP / Laravel / Blade")
local python, lua = row_of("Python"), row_of("Lua")
check("Languages rows in the plan's order", php and python and lua and order[2] < php and php < python and python < lua)
local fugitive, diffview, signs =
  row_of("Git commands (fugitive)"), row_of("Diff viewer"), row_of("Change markers, preview, blame")
check("Git rows in the plan's order", signs and fugitive and diffview and signs < fugitive and fugitive < diffview)

local _, finder = row_of("Finder")
check("an on row reads [x] name, keys, on", finder:match("^ %[x%] Finder%s+Ctrl%-p  space F.*%s+on$") ~= nil, finder)
local _, syntax = row_of("Syntax and text objects")
check("keys that do not fit end in +N", syntax:match("  %+%d+%s+on$") ~= nil, syntax)
local _, repl = row_of("Python REPL")
check("an off row reads [ ] and off", repl:match("^ %[ %] Python REPL%s+space rr.*%s+off$") ~= nil, repl)
local _, base = row_of("Base")
check("a module no key belongs to has an empty keys column", base:match("^ %[ %] Base%s+off$") ~= nil, base)
local _, plain_row = row_of("Plain keys")
check(
  "a row lists the keys the registry took, not one it skipped",
  plain_row:match("Plain keys%s+space zp  space zq  space zs%s+off$") ~= nil,
  plain_row
)
local mac = vim.fn.has("mac") == 1
local _, option = row_of("Option-key shortcuts (Mac)")
if mac then
  check(
    "Option keys are named by their chord, not the character macOS types",
    option:find("Shift-Option-F  Shift-Option-P", 1, true) ~= nil and not option:find("Ï", 1, true),
    option
  )
else
  check("off a Mac the Option keys row says it maps nothing", option:find("Mac only: maps nothing", 1, true), option)
end
local _, terminal = row_of("Floating terminal")
check(
  "a <C-_> twin is folded into its Ctrl-/ key",
  terminal:match("Floating terminal%s+space /  Ctrl%-/%s+on$") ~= nil,
  terminal
)

-- Columns: the state column as wide as the longest state, names in full from 100 columns on.
local function state_starts(want_w)
  local width = config().width
  for _, mod in ipairs(require("nimblevim.modules").all()) do
    local _, l = row_of(mod.name)
    local st = restart.module_state(mod.id)
    local start = l and vim.endswith(l, "  " .. st) and vim.fn.strdisplaywidth(l) - vim.fn.strdisplaywidth(st)
    if not l or start ~= width - 1 - want_w then
      return false, mod.name .. ": " .. tostring(l)
    end
  end
  return true
end
local ok, why = state_starts(3)
check("with every state on or off, the state column is 3 wide and lines up", ok, why)
for _, size in ipairs({ { 100, 30 }, { 160, 45 } }) do
  vim.o.columns, vim.o.lines = size[1], size[2]
  vim.api.nvim_exec_autocmds("VimResized", {})
  local cut = vim.iter(require("nimblevim.modules").all()):find(function(mod)
    return row_of(mod.name) == nil
  end)
  check(("no module name is cut at %dx%d"):format(size[1], size[2]), cut == nil, cut and cut.name)
end

-- Space on an off module: on now, saved.
on_row("Plain keys")
panel.press("<Space>")
check("Space switches an off module on", json().modules["fixture.plain"] == true, vim.inspect(json()))
check("and says so", panel.info().message == "Plain keys is on", panel.info().message)
local _, plain = row_of("Plain keys")
check("its row reads on, live", plain:match("^ %[x%] Plain keys .*on, live$") ~= nil, plain)
check("its key is set", vim.fn.maparg(" zp", "n") ~= "")
check("the cursor stays on the row", vim.api.nvim_get_current_line() == plain)

-- Needed-by refusal.
on_row("On by default")
panel.press("<Space>")
check("fixture.on is on", json().modules["fixture.on"] == nil and require("nimblevim.modules").is_on("fixture.on"))
on_row("Base")
panel.press("<Space>")
check(
  "a needed module stays on and says what needs it",
  panel.info().message == "Base stays on: needed by On by default" and panel.info().level == "warn",
  panel.info().message
)
check("and nothing is saved", json().off_after_restart == nil, vim.inspect(json()))

-- Space on an on module: marked, nothing torn down.
on_row("Plain keys")
panel.press("<Space>")
check(
  "Space on an on module marks it",
  vim.deep_equal(json().off_after_restart, { "fixture.plain" }),
  vim.inspect(json())
)
check("its key is still set", vim.fn.maparg(" zp", "n") ~= "")
_, plain = row_of("Plain keys")
check("its row reads [ ] off after restart", plain:match("^ %[ %] Plain keys .*off after restart$") ~= nil, plain)
check(
  "the message says so",
  (panel.info().message or ""):find("off after restart", 1, true) ~= nil,
  panel.info().message
)
foot = text(config().footer)
check(
  "started without nv, the footer says 1 pending: quit and start again",
  foot:find("1 pending: quit and start again", 1, true) ~= nil and not foot:find("R restart", 1, true),
  foot
)
ok, why = state_starts(#"off after restart")
check("the state column grows to the longest state", ok, why)
restart.set_code(75)
vim.api.nvim_exec_autocmds("CursorMoved", { buffer = panel.info().buf })
foot = text(config().footer)
check(
  "started with nv, the footer offers R restart (1 pending)",
  foot:find("R restart (1 pending)", 1, true) ~= nil,
  foot
)
restart.set_code(nil)
panel.press("<Space>")
check("Space again keeps it on", json().off_after_restart == nil and json().modules["fixture.plain"] == true)
_, plain = row_of("Plain keys")
check("its row reads on, live again", plain:match("on, live$") ~= nil, plain)
foot = text(config().footer)
check("d default is offered on a module away from its default", foot:find("d default", 1, true) ~= nil, foot)
panel.press("d")
check(
  "d puts it back to its default, after restart",
  vim.deep_equal(json().off_after_restart, { "fixture.plain" }),
  vim.inspect(json())
)
panel.press("d")
check("d at the default says so", panel.info().message == "Plain keys is already at its default (off)")
panel.press("<Space>")
check("and Space brings it back", json().off_after_restart == nil and json().modules["fixture.plain"] == true)

-- A module with plugins cannot load without lazy.nvim: saved, restart to finish.
on_row("Off by default")
panel.press("<Space>")
check("saved as on", json().modules["fixture.off"] == true)
check(
  "the message says restart to finish",
  (panel.info().message or ""):find("^Off by default is on after restart%. quit and start again") ~= nil
    and panel.info().level == "warn",
  panel.info().message
)
local _, off = row_of("Off by default")
check("its row reads on after restart", off:match("on after restart$") ~= nil, off)
foot = text(config().footer)
check(
  "footer counts 1 pending",
  foot:find("1 pending: quit and start again", 1, true) ~= nil,
  foot .. vim.inspect(restart.pending())
)
on_row("Extra")
panel.press("<Space>")
check(
  "a module switched on while another waits is on now",
  panel.info().message == "Extra is on" and json().modules["fixture.extra"] == true,
  panel.info().message
)
local _, extra = row_of("Extra")
check("its row reads on, live", extra:match("on, live$") ~= nil, extra)

-- Restart refuses plainly when it cannot be done.
panel.press("R")
check(
  "R without nv says what to do",
  (panel.info().message or ""):find("not started with nv", 1, true) ~= nil,
  panel.info().message
)
check("and the panel stays open", panel.is_open())
restart.set_code(75)
local scratch = vim.api.nvim_create_buf(true, false)
vim.api.nvim_buf_set_name(scratch, dir .. "/unsaved.txt")
vim.api.nvim_buf_set_lines(scratch, 0, -1, false, { "draft" })
check(
  "an unsaved file blocks the restart",
  (restart.blocked() or ""):find("unsaved.txt", 1, true) ~= nil,
  restart.blocked()
)
vim.api.nvim_buf_delete(scratch, { force = true })
check("nothing else blocks it", restart.blocked() == nil, restart.blocked())
local term = vim.api.nvim_create_buf(true, false)
local job
vim.api.nvim_buf_call(term, function()
  job = vim.fn.jobstart({ "sleep", "30" }, { term = true })
end)
check(
  "a program running in a terminal is listed",
  vim.deep_equal(restart.terminals(), { "sleep" }),
  vim.inspect(restart.terminals())
)
panel.press("R")
check(
  "R with a terminal running asks first",
  panel.info().message == "sleep still running in a terminal: R again restarts and ends it" and panel.is_open(),
  panel.info().message
)
vim.fn.jobstop(job)
vim.fn.jobwait({ job }, 1000)
vim.api.nvim_buf_delete(term, { force = true })
restart.set_code(nil)

-- Filter.
panel.filter("finder")
check(
  "filter keeps the matching row and its heading",
  vim.deep_equal(lines()[1], " EDITOR") and row_of("Finder") ~= nil and row_of("Python REPL") == nil,
  table.concat(lines(), "\n")
)
panel.filter("ctrl-p")
check("filter matches a module's keys", row_of("Finder") ~= nil and #lines() == 2, table.concat(lines(), "\n"))
panel.filter("zzz")
check("no match says so", lines()[1] == ' Nothing matches "zzz"', lines()[1])
panel.press("<Esc>")
check("Esc clears the filter first", panel.is_open() and panel.info().query == "" and row_of("Python REPL") ~= nil)

-- Details.
on_row("PHP / Laravel / Blade")
panel.press("<CR>")
local body = table.concat(lines(), "\n")
for _, want in ipairs({
  "PHP / Laravel / Blade",
  "lang.php, in Languages, on by default",
  "Needs",
  "Language servers and tool installer",
  "Tools it installs",
  "intelephense, pint, blade-formatter",
  "Keys",
  "Go to file",
  "Plugins",
  "ricardoramirezr/blade-nav.nvim",
  "neovim/nvim-lspconfig",
  "PHP version: 8.4  (default)",
}) do
  check("details show " .. want, body:find(want, 1, true) ~= nil, body)
end
foot = text(config().footer)
check("details footer offers esc back", foot:find("esc back", 1, true) ~= nil, foot)
panel.press("q")
check("q in details goes back, not closed", panel.is_open() and row_of("Finder") ~= nil)
check("the cursor is back on the row", vim.api.nvim_get_current_line():find("PHP / Laravel / Blade", 1, true) ~= nil)
panel.press("<CR>")
panel.press("<CR>")
check("Enter in details goes back", row_of("Finder") ~= nil)

on_row("Finder")
vim.api.nvim_exec_autocmds("CursorMoved", { buffer = panel.info().buf })
foot = text(config().footer)
check("no s settings on Finder", not foot:find("s settings", 1, true), foot)
on_row("PHP / Laravel / Blade")
vim.api.nvim_exec_autocmds("CursorMoved", { buffer = panel.info().buf })
foot = text(config().footer)
check("the footer follows the cursor: s settings on PHP", foot:find("s settings", 1, true) ~= nil, foot)

on_row("Off by default")
panel.press("s")
check("s opens Settings for the module", panel.info().tab == "settings", panel.info().tab)
check("Settings starts with the core options", lines()[1] == " CORE OPTIONS", lines()[1])

-- Tabs.
panel.press("<Tab>")
check("Tab goes to the next tab", panel.info().tab == "presets")
panel.press("<S-Tab>")
panel.press("<S-Tab>")
check("Shift-Tab goes back", panel.info().tab == "keys")
panel.press("5")
check("5 is Health", panel.info().tab == "health" and lines()[1]:match("^ TOOLS") ~= nil, lines()[1])
panel.press("1")
check("1 is Modules", panel.info().tab == "modules")

-- Keys.
panel.close()
panel.open("keys")
check("open('keys') shows Keys", panel.info().tab == "keys")
title = text(config().title)
check("the tab bar marks Keys", title:find("Modules  [Keys]", 1, true) ~= nil, title)
check("Core comes first", lines()[1] == " CORE", lines()[1])
local function key_row(label, desc)
  for i, line in ipairs(lines()) do
    if line:match("^   " .. vim.pesc(label) .. " ") and line:find(desc, 1, true) then
      return i, line
    end
  end
end
local _, dup = key_row(",v", "Duplicate the line")
check("a key row has key, mode, description", dup and dup:match("^   ,v%s+normal%s+Duplicate the line$") ~= nil, dup)
foot = text(config().footer)
check("the footer offers a all keys", foot:find("a all keys", 1, true) ~= nil, foot)
local _, user_h = key_row("H", "User H")
check(
  "your key that replaces one says which",
  user_h and user_h:match("User H %(instead of the Core key%)%s+replaces a key$") ~= nil,
  user_h
)
local _, gd = key_row("grn", "Rename")
check("Neovim's own keys are marked", gd and gd:match("Neovim's own$") ~= nil, gd)
local _, zs = key_row("space zs", "A plugin's own key")
check("a plugin's own key names the plugin", zs and zs:match("fixture%-plugin's own$") ~= nil, zs)
local _, zp = key_row("space zp", "Plain fixture key")
check("a key of a module switched on live is active", zp and zp:match("Plain fixture key$") ~= nil, zp)
check("a key with no desc, which the registry skipped, is not listed", key_row("space zr", "") == nil)
local _, grep = key_row("Shift-Option-F", "Search text in files")
local _, go1 = key_row("Option-1", "Go to buffer 1")
if mac then
  check(
    "an Option key is named by its chord, without the chord again in its desc",
    grep and grep:match("Search text in files$") ~= nil,
    grep
  )
  check("Option-1", go1 and go1:match("normal, visual, insert%s+Go to buffer 1$") ~= nil, go1)
else
  check("off a Mac no Option key is listed", grep == nil and go1 == nil and find("Option") == nil)
end
check("no key is shown as the character macOS types", find("Ï") == nil and find("¡") == nil)
local _, hide = key_row("Ctrl-/", "Hide the floating terminal")
check("the terminal's Ctrl-/ key is listed once", hide and hide:match("terminal%s+Hide the floating terminal$"), hide)
check("its <C-_> twin is folded into it", find("Ctrl-_") == nil and find("sent as <C-_>") == nil)
local _, comment = key_row("Ctrl-/ Ctrl-/", "Comment the line")
check("the comment key is listed as Ctrl-/ Ctrl-/", comment ~= nil)
for _, hidden in ipairs({
  { "H", "Toggle search highlight", "a Nimble key you replaced" },
  { "space zf", "Fixture key", "a key of a module waiting for restart" },
  { "space zq", "Plain key not built yet", "a key not built yet" },
  { "space rr", "REPL", "a key of a module that is off" },
}) do
  check(
    hidden[3] .. " is left out of the active keys",
    key_row(hidden[1], hidden[2]) == nil,
    table.concat(lines(), "\n")
  )
end
check("an off module's heading is left out too", find(" PYTHON REPL") == nil)

panel.press("a")
foot = text(config().footer)
check("a shows every key, and the footer offers a active only", foot:find("a active only", 1, true) ~= nil, foot)
local _, core_h = key_row("H", "Toggle search highlight")
check("a Nimble key you replaced says so", core_h and core_h:match("replaced by yours$") ~= nil, core_h)
local _, fixture_key = key_row("space zf", "Fixture key")
check(
  "a key of a module waiting for restart says so",
  fixture_key and fixture_key:match("after restart$") ~= nil,
  fixture_key
)
local plain_h = find(" PLAIN KEYS")
check("module headings use the module's name", plain_h ~= nil)
local _, zq = key_row("space zq", "Plain key not built yet")
check("a declared key with nothing behind it says not built yet", zq and zq:match("not built yet$") ~= nil, zq)
local _, repl_head = find(" PYTHON REPL")
check("an off module's heading says off", repl_head == " PYTHON REPL   off", repl_head)
local _, repl_key = key_row("space rr", "REPL")
check("a key of a module that is off says off", repl_key and repl_key:match("%s%s+off$") ~= nil, repl_key)
local yours = find(" YOURS")
check("your keys are under Yours", yours ~= nil)

panel.filter("duplicate")
check(
  "filter narrows keys by description",
  key_row(",v", "Duplicate the line") ~= nil and key_row("H", "User H") == nil and lines()[1] == " CORE",
  table.concat(lines(), "\n")
)
panel.filter("space zp")
check(
  "filter narrows keys by key",
  #lines() == 2 and vim.startswith(lines()[1], " PLAIN KEYS"),
  table.concat(lines(), "\n")
)
panel.filter("<leader>zp")
check("filter takes the key as written in Lua too", #lines() == 2, table.concat(lines(), "\n"))
panel.filter("")
panel.press("a")
check("a again shows the active keys only", key_row("space zq", "Plain key not built yet") == nil)
panel.close()

-- Tiny editor: no error, the panel fits.
local cols, rows = vim.o.columns, vim.o.lines
vim.o.columns, vim.o.lines = 60, 15
local ok, err = pcall(panel.open, "modules")
check("opens at 60x15", ok and panel.is_open(), err)
local c = config()
check("fits 60x15", c.width + 2 <= 60 and c.height + 2 <= 15 - vim.o.cmdheight, vim.inspect({ c.width, c.height }))
check("title still has the tab bar at 60 wide", text(c.title):find("[Modules]", 1, true) ~= nil, text(c.title))
check("footer fits", vim.api.nvim_strwidth(text(c.footer)) <= c.width, text(c.footer))
ok, err = pcall(panel.open, "keys")
check("Keys at 60x15", ok, err)
vim.o.columns, vim.o.lines = 20, 6
ok, err = pcall(vim.api.nvim_exec_autocmds, "VimResized", {})
check("resizes to 20x6 without error", ok and panel.is_open(), err)
c = config()
check("fits 20x6", c.width + 2 <= 20, vim.inspect({ c.width, c.height }))
panel.close()
ok, err = pcall(panel.open, "modules")
check("opens at 20x6", ok and panel.is_open(), err)
panel.close()
vim.o.columns, vim.o.lines = cols, rows
vim.api.nvim_exec_autocmds("VimResized", {})

-- Every module off.
local all_off = {}
for _, mod in ipairs(require("nimblevim.modules").all()) do
  all_off[mod.id] = false
end
state.write({ modules = all_off })
ok, err = pcall(panel.open, "modules")
check("Modules shows with every module off", ok and row_of("Finder") ~= nil, err)
check("no row reads on", not vim.iter(lines()):any(function(l)
  return l:match("^ %[x%]") ~= nil
end), table.concat(lines(), "\n"))
ok, err = pcall(panel.open, "keys")
check("Keys shows with every module off", ok and lines()[1] == " CORE", err)
panel.close()

-- A broken nimble.json: the panel opens, says what is wrong, and never writes the file.
local good = vim.fn.readfile(state.path())
vim.fn.writefile({ '{ "modules": { "fixture.plain": tru' }, state.path())
local broken = vim.fn.readfile(state.path())
local seen = #notes
local function warnings()
  return #vim.tbl_filter(function(msg)
    return msg:find("is not valid JSON", 1, true) ~= nil
  end, vim.list_slice(notes, seen + 1))
end
ok, err = pcall(panel.open, "modules")
check("opens with a broken nimble.json", ok and panel.is_open() and row_of("Finder") ~= nil, err)
local bar = vim.wo[panel.info().win].winbar
check(
  "the window bar says what is wrong",
  bar:find("nimble.json is not valid JSON (character 33): fix it first, nothing is saved until then", 1, true) ~= nil,
  bar
)
on_row("Python REPL")
panel.press("<Space>")
check(
  "Space is refused",
  (panel.info().message or ""):find("^Not saved: nimble.json is not valid JSON") ~= nil and panel.info().level == "warn",
  panel.info().message
)
check("Python REPL stays off", select(2, row_of("Python REPL")):match("off$") ~= nil)
panel.press("d")
panel.press("3")
panel.press("<Space>")
check("a setting is refused too", (panel.info().message or ""):find("^Not saved") ~= nil, panel.info().message)
panel.press("4")
panel.press("<CR>")
panel.press("<CR>")
check("a preset is refused too", (panel.info().message or ""):find("^Not saved") ~= nil, panel.info().message)
check("the file is left as it was", vim.deep_equal(vim.fn.readfile(state.path()), broken))
check("while the panel is open, its window bar is the only word on it", warnings() == 0, vim.inspect(notes))
panel.close()
state.read()
check("closing the panel does not warn again about what it showed", warnings() == 0, vim.inspect(notes))
vim.fn.writefile({ "[1," }, state.path())
state.read()
state.read()
check("outside the panel, a broken nimble.json warns once", warnings() == 1, vim.inspect(notes))
vim.fn.writefile(good, state.path())

check("no unexpected warnings", not vim.iter(notes):any(function(msg)
  return msg:find("panel", 1, true) ~= nil
end), vim.inspect(notes))
local now = snapshot()
now.maps = now.maps - 1 -- <leader>zp, set when Plain keys came on
check("everything closed", vim.deep_equal(before, now), vim.inspect({ before, now }))
vim.fn.delete(dir, "rf")
