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

local icons = require("nimblevim.ui.icons")
-- The checkboxes that lead a module's row, and any one icon.
local ON, OFF = icons.get("mark.on").glyph, icons.get("mark.off").glyph
local ICON = "[\192-\255][\128-\191]*"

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
-- A heading's row and its text after the icon.
local function heading_of(title)
  for i, line in ipairs(lines()) do
    local rest = line:match("^  " .. ICON .. " (.*)$")
    if rest and vim.startswith(rest, title) then
      return i, rest
    end
  end
end
local function starts_with_heading(title)
  return heading_of(title) == 1
end
-- A details line's text after its icon, or after the two cells that stand in for one.
local function after_icon(line)
  return line and (line:match("^" .. ICON .. " (.*)$") or line:match("^  (.*)$"))
end
local function row_of(name)
  for i, line in ipairs(lines()) do
    local rest = line:match("^  " .. ON .. " (.*)$") or line:match("^  " .. OFF .. " (.*)$")
    rest = rest and rest:gsub("^" .. ICON .. " ", "")
    if rest and (rest == name or vim.startswith(rest, name .. "  ")) then
      return i, line
    end
  end
end
local function on_row(name)
  local i = row_of(name)
  check("row " .. name .. " is shown", i ~= nil, table.concat(lines(), "\n"))
  vim.api.nvim_win_set_cursor(panel.info().win, { i, 0 })
  vim.api.nvim_exec_autocmds("CursorMoved", { buffer = panel.info().buf })
end
-- The next key clears the message from the footer, so the keys show again.
local function next_key()
  panel.press("<Ignore>")
end
local function details()
  return table.concat(panel.details(), "\n")
end
local function text(chunks)
  return table.concat(vim.tbl_map(function(c)
    return c[1]
  end, chunks or {}))
end
local function config()
  return vim.api.nvim_win_get_config(panel.info().win)
end
local function frame_config()
  return vim.api.nvim_win_get_config(panel.info().frame)
end
-- The highlight groups at a cell of the frame (0-based row and column in bytes).
local function frame_groups(row, col)
  local out = {}
  for _, m in
    ipairs(vim.api.nvim_buf_get_extmarks(panel.info().frame_buf, -1, { row, 0 }, { row, -1 }, { details = true }))
  do
    if m[3] <= col and col < (m[4].end_col or m[3]) then
      out[#out + 1] = m[4].hl_group
    end
  end
  return out
end
-- Whether a list cell shows bold (1-based row, 0-based byte column): Neovim adds the bold of the
-- cursor line and of every highlight on the cell together, so one bold group makes it bold.
local function list_bold(row, col)
  local win = panel.info().win
  local bold = function(name)
    return vim.api.nvim_get_hl(0, { name = name, link = false }).bold == true
  end
  if vim.api.nvim_win_get_cursor(win)[1] == row and bold("NimblePanelCursorLine") then
    return true
  end
  local buf = panel.info().buf
  for _, m in ipairs(vim.api.nvim_buf_get_extmarks(buf, -1, { row - 1, 0 }, { row - 1, -1 }, { details = true })) do
    if m[3] <= col and col < (m[4].end_col or m[3]) and m[4].hl_group and bold(m[4].hl_group) then
      return true
    end
  end
  return false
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
local guicursor = vim.o.guicursor
local HIDDEN = guicursor .. ",n-v:block-NimblePanelCursor"
vim.cmd("Nimble")
local info = panel.info()
check(":Nimble opens the panel", panel.is_open() and info.tab == "modules")
check("the panel is a floating window", config().relative == "editor")
check("the cursor is in the panel", vim.api.nvim_get_current_win() == info.win)
check(
  "with no terminal cursor on the list",
  vim.o.guicursor == HIDDEN and vim.api.nvim_get_hl(0, { name = "NimblePanelCursor" }).blend == 100,
  vim.o.guicursor
)
panel.press("3")
panel.press("1")
check("switching tabs keeps it hidden", vim.o.guicursor == HIDDEN, vim.o.guicursor)
local title = panel.header()
check("the header names Nimble Vim", vim.startswith(title, "Nimble Vim   "), title)
check(
  "the header is the tab bar",
  title:find("1 Modules    " .. ICON .. " 2 Keys   " .. ICON .. " 3 Settings   " .. ICON .. " 4 Presets   " .. ICON .. " 5 Health")
    ~= nil,
  title
)
check("the header sums up the tab", title:find("%d+ of %d+ on$") ~= nil, title)
local head = vim.api.nvim_buf_get_lines(info.frame_buf, 1, 2, false)[1]
local chip = head:find(" 1 Modules ", 1, true)
check("the tab shown is a chip", vim.list_contains(frame_groups(1, chip), "NimblePanelTabActive"), head)
local tab_icon = head:find(icons.get("ui.keys").glyph, 1, true)
check(
  "each tab has its muted icon",
  tab_icon and vim.list_contains(frame_groups(1, tab_icon - 1), "NimbleIconMuted"),
  head
)
local foot = panel.footer()
for _, hint in ipairs({
  "space toggle",
  "s settings",
  "d default",
  "/ filter",
  "[ ] group",
  "Ctrl-d Ctrl-u scroll details",
}) do
  check("footer lists " .. hint, foot:find(hint, 1, true) ~= nil, foot)
end
check("help and close sit at the right", foot:match("%s%s%s%? help    q close$") ~= nil, foot)
check("footer has no restart while nothing waits", not foot:find("restart", 1, true), foot)
local FILTER = icons.get("ui.filter").glyph
local MORE = vim.pesc(icons.get("mark.more_below").glyph)
local OPEN = icons.get("chevron.open").glyph
check("the filter field invites a filter", panel.field() == FILTER .. " type to filter", panel.field())
local field_row, field_line = vim.iter(ipairs(vim.api.nvim_buf_get_lines(panel.info().frame_buf, 0, -1, false))):find(
  function(_, l)
    return l:find(FILTER, 1, true) ~= nil
  end
)
check(
  "with the filter icon in its colour",
  field_row
    and vim.list_contains(frame_groups(field_row - 1, field_line:find(FILTER, 1, true) - 1), icons.get("ui.filter").hl),
  field_line
)
check(
  "the details show the row under the cursor",
  panel.details()[1]:match("^Finder%s+" .. ON .. " on$") ~= nil,
  details()
)
panel.press("q")
local after = snapshot()
check("q closes the panel", not panel.is_open())
check(
  "closing leaves no window, buffer, autocmd or mapping",
  vim.deep_equal(before, after),
  vim.inspect({ before, after })
)
check("the autocmd group is gone", not pcall(vim.api.nvim_get_autocmds, { group = "nimblevim_panel" }))
check("the terminal cursor is back as it was", vim.o.guicursor == guicursor, vim.o.guicursor)

panel.open()
panel.press("<Esc>")
check("Esc closes the panel", not panel.is_open() and vim.o.guicursor == guicursor)
panel.open()
vim.cmd("quit")
vim.wait(50)
check(":quit in the panel cleans up too", vim.deep_equal(before, snapshot()), vim.inspect({ before, snapshot() }))
check("and puts the terminal cursor back", vim.o.guicursor == guicursor, vim.o.guicursor)
panel.open()
vim.cmd("wincmd p")
vim.wait(50)
check(
  "focus leaving closes it and puts the cursor back",
  not panel.is_open() and vim.o.guicursor == guicursor,
  vim.o.guicursor
)

-- Modules: groups in the plan's order, rows, states.

panel.open("modules")
local order = {}
for _, h in ipairs({ "EDITOR", "LANGUAGES", "GIT", "LOOK", "TOOLS", "AI", "FIXTURE" }) do
  local i = vim.iter(ipairs(lines())):find(function(_, l)
    return l:match("^  " .. ICON .. " " .. h .. "  %d+ of %d+ on$") ~= nil
  end)
  order[#order + 1] = i or -1
end
local sorted = vim.deepcopy(order)
table.sort(sorted)
check("group headings in the plan's order", order[1] == 1 and vim.deep_equal(order, sorted), vim.inspect(order))
check("Finder is the first module", lines()[2] == "  " .. ON .. " Finder", lines()[2])
local php = row_of("PHP / Laravel / Blade")
local python, lua = row_of("Python"), row_of("Lua")
check("Languages rows in the plan's order", php and python and lua and order[2] < php and php < python and python < lua)
local fugitive, diffview, signs =
  row_of("Git commands (fugitive)"), row_of("Diff viewer"), row_of("Change markers, preview, blame")
check("Git rows in the plan's order", signs and fugitive and diffview and signs < fugitive and fugitive < diffview)

-- Icons: from ui/icons.lua, in their own groups.
local function list_groups(row, col)
  local out = {}
  local buf = panel.info().buf
  for _, m in ipairs(vim.api.nvim_buf_get_extmarks(buf, -1, { row - 1, 0 }, { row - 1, -1 }, { details = true })) do
    if m[3] <= col and col < (m[4].end_col or m[3]) and m[4].hl_group then
      out[#out + 1] = m[4].hl_group
    end
  end
  return out
end
check(
  "a heading's icon is muted",
  vim.list_contains(list_groups(1, 2), "NimbleIconMuted"),
  vim.inspect(list_groups(1, 2))
)
local fixture_h = vim.iter(ipairs(lines())):find(function(_, l)
  return l:find("FIXTURE", 1, true) ~= nil
end)
check(
  "a group without an icon of its own takes the module icon",
  vim.startswith(lines()[fixture_h], "  " .. icons.get("ui.module").glyph .. " FIXTURE"),
  lines()[fixture_h]
)
check(
  "an on module's checkbox is checked, in leaf",
  vim.list_contains(list_groups(2, 2), icons.get("mark.on").hl),
  vim.inspect(list_groups(2, 2))
)
local lang = icons.get("file.php")
local lang_at = 2 + #ON + 1
check(
  "a language shows its file type's icon, in its colour",
  lines()[php]:sub(lang_at + 1, lang_at + #lang.glyph) == lang.glyph
    and vim.list_contains(list_groups(php, lang_at), lang.hl),
  lines()[php]
)
local off_at, off_line = row_of("Off by default")
check(
  "an off module's checkbox is empty and muted, the row muted",
  off_line:find("^  " .. OFF)
    and vim.list_contains(list_groups(off_at, 2), icons.get("mark.off").hl)
    and vim.list_contains(list_groups(off_at, 2 + #OFF + 1), "NimblePanelDim"),
  vim.inspect({ list_groups(off_at, 2), list_groups(off_at, 2 + #OFF + 1) })
)

local _, finder = row_of("Finder")
check("an on row reads a dot and the name", finder == "  " .. ON .. " Finder", finder)
local _, repl = row_of("Python REPL")
check("an off row reads a ring, and off at the right", repl:match("^  " .. OFF .. " Python REPL%s+off$") ~= nil, repl)
local _, base = row_of("Base")
check("a module no key belongs to reads the same", base:match("^  " .. OFF .. " Base%s+off$") ~= nil, base)
on_row("Plain keys")
check(
  "the details list the keys the registry took, not one it skipped",
  details():find("space zp      Plain fixture key", 1, true)
    and details():find("space zq      Plain key not built yet  (not built yet)", 1, true)
    and details():find("space zs", 1, true)
    and not details():find("space zr", 1, true),
  details()
)
local mac = vim.fn.has("mac") == 1
on_row("Option-key shortcuts (Mac)")
if mac then
  check(
    "Option keys are named by their chord, not the character macOS types",
    details():find("Shift-Option-F", 1, true) ~= nil and not details():find("Ï", 1, true),
    details()
  )
else
  check(
    "off a Mac the Option keys details say it maps nothing",
    details():find("Mac only: maps nothing", 1, true),
    details()
  )
end
on_row("Floating terminal")
check(
  "a <C-_> twin is folded into its Ctrl-/ key",
  details():find("Ctrl-/", 1, true) ~= nil and not details():find("Ctrl-_", 1, true),
  details()
)

-- The state sits against the right edge, two cells in; a plain "on" shows none.
local function lang_icon(id)
  local name = require("nimblevim.panel.modules").icons[id]
  return name and icons.get(name).glyph .. " " or ""
end
local function state_ends()
  local width = config().width
  for _, mod in ipairs(require("nimblevim.modules").all()) do
    local _, l = row_of(mod.name)
    local st = (require("nimblevim.panel.modules").short[restart.module_state(mod.id)] or {})[1]
    if not l then
      return false, mod.name .. " is not shown"
    elseif not st and l ~= "  " .. ON .. " " .. lang_icon(mod.id) .. mod.name then
      return false, l
    elseif st and (not vim.endswith(l, "  " .. st) or vim.fn.strdisplaywidth(l) ~= width - 2) then
      return false, l
    end
  end
  return true
end
local ok, why = state_ends()
check("every state ends two cells from the list's right edge", ok, why)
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
check("its row reads on, nothing more", plain == "  " .. ON .. " Plain keys", plain)
check("its state is on, live", restart.module_state("fixture.plain") == "on, live")
check("the details say on, live", panel.details()[1]:match(ON .. " on, live$") ~= nil, details())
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
check("its row reads a ring and restart", plain:match("^  " .. OFF .. " Plain keys%s+restart$") ~= nil, plain)
check("the details say off after restart", panel.details()[1]:match(OFF .. " off after restart$") ~= nil, details())
check(
  "the message says so",
  (panel.info().message or ""):find("off after restart", 1, true) ~= nil,
  panel.info().message
)
check("the footer shows the message", panel.footer():find("^Plain keys is off after restart") ~= nil, panel.footer())
next_key()
foot = panel.footer()
check(
  "started without nv, the footer says 1 pending: quit and start again",
  foot:find("1 pending: quit and start again", 1, true) ~= nil and not foot:find("R restart", 1, true),
  foot
)
ok, why = state_ends()
check("a longer state ends at the same edge", ok, why)
restart.set_code(75)
vim.api.nvim_exec_autocmds("CursorMoved", { buffer = panel.info().buf })
foot = panel.footer()
check(
  "started with nv, the footer offers R restart (1 pending)",
  foot:find("R restart (1 pending)", 1, true) ~= nil,
  foot
)
restart.set_code(nil)
panel.press("<Space>")
check("Space again keeps it on", json().off_after_restart == nil and json().modules["fixture.plain"] == true)
_, plain = row_of("Plain keys")
check(
  "its row reads on again",
  plain == "  " .. ON .. " Plain keys" and restart.module_state("fixture.plain") == "on, live",
  plain
)
next_key()
foot = panel.footer()
check("d default is offered", foot:find("d default", 1, true) ~= nil, foot)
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
check("its row reads a dot and restart", off:match("^  " .. ON .. " Off by default%s+restart$") ~= nil, off)
next_key()
foot = panel.footer()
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
check("its row reads on", extra == "  " .. ON .. " Extra", extra)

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
local function feed(str)
  vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes(str, true, false, true), "xt", false)
end
local list_win = panel.info().win
local waiting = restart.pending()
panel.press("R")
local ask = restart.dialog()
check("R with a terminal running opens the restart window", ask and ask:valid() and panel.is_open())
check("it is focused, over the panel", vim.api.nvim_get_current_win() == ask.win)
check(
  "above the panel's windows",
  vim.api.nvim_win_get_config(ask.win).zindex > vim.api.nvim_win_get_config(list_win).zindex
)
local ask_text = vim.api.nvim_buf_get_lines(ask.buf, 0, -1, false)
local ask_width = vim.api.nvim_win_get_width(ask.win)
local warning = "sleep still running in a terminal: R again restarts and ends it"
local clock, warn_icon = icons.get("mark.pending"), icons.get("diagnostic.warning")
local count = #waiting .. " pending"
local want_text = {
  "  " .. icons.get("ui.restart").glyph .. " Restart" .. string.rep(" ", ask_width - 4 - 9 - #count) .. count,
  "",
}
for _, w in ipairs(waiting) do
  want_text[#want_text + 1] = "  " .. clock.glyph .. " " .. w
end
vim.list_extend(want_text, { "", "  " .. warn_icon.glyph .. " " .. warning, "" })
for i, want in ipairs(want_text) do
  check("restart window row " .. i, ask_text[i]:gsub("%s+$", "") == want, vim.inspect(ask_text))
end
check(
  "then the rule and the keys",
  ask_text[#ask_text - 1] == string.rep("─", ask_width)
    and ask_text[#ask_text]:match("^  R restart and end sleep%s+esc close  $") ~= nil,
  vim.inspect(ask_text)
)
check(
  "it grows to its longest line and padding",
  ask_width == math.max(restart.width - 2, 2 + #warning + 2 * 2),
  ask_width
)
local function hl_at(row, col)
  for _, m in ipairs(vim.api.nvim_buf_get_extmarks(ask.buf, -1, { row, 0 }, { row, -1 }, { details = true })) do
    local d = m[4]
    if m[3] <= col and col < (d.end_col or 0) and d.hl_group then
      return d.hl_group
    end
  end
end
local value_col = 2 + #clock.glyph + 1 + #(waiting[1]:match("^.-: "))
check("a pending value is in the value colour", hl_at(2, value_col) == "NimblePanelValue", hl_at(2, value_col))
check("a pending row starts with the muted clock", hl_at(2, 2) == "NimbleIconMuted", hl_at(2, 2))
local warn_col = 2 + #warn_icon.glyph + 1
check(
  "the warning and its icon in the warning colour",
  hl_at(#waiting + 3, warn_col) == warn_icon.hl and hl_at(#waiting + 3, 2) == warn_icon.hl,
  hl_at(#waiting + 3, warn_col)
)
check("the title has the muted restart icon", hl_at(0, 2) == "NimbleIconMuted", hl_at(0, 2))
feed("<Esc>")
check(
  "esc goes back to the panel",
  restart.dialog() == nil and panel.is_open() and vim.api.nvim_get_current_win() == list_win
)
vim.wait(50)
check("and the panel stays open", panel.is_open())
check("with its cursor hidden again", vim.o.guicursor == HIDDEN, vim.o.guicursor)
local real_restart, restarted = restart.restart, false
restart.restart = function()
  restarted = true
  return true
end
panel.press("R")
feed("R")
restart.restart = real_restart
check("R in it restarts, the panel closed first", restarted and not panel.is_open() and restart.dialog() == nil)
check("the terminal cursor back first", vim.o.guicursor == guicursor, vim.o.guicursor)
panel.open("modules")
vim.fn.jobstop(job)
vim.fn.jobwait({ job }, 1000)
vim.api.nvim_buf_delete(term, { force = true })
restart.set_code(nil)

-- Filter.
local typing
local watch = vim.on_key(function(key)
  if key == "x" then
    typing = { field = panel.field(), guicursor = vim.o.guicursor }
  end
end)
feed("/x<CR>")
vim.on_key(nil, watch)
check(
  "/ types into the field at its own caret, the list keeps no cursor",
  typing and typing.field == FILTER .. " ▏" and typing.guicursor == HIDDEN,
  vim.inspect(typing)
)
panel.press("<Esc>")
panel.filter("finder")
check(
  "filter keeps the matching row and its heading",
  starts_with_heading("EDITOR") and row_of("Finder") ~= nil and row_of("Python REPL") == nil,
  table.concat(lines(), "\n")
)
panel.filter("ctrl-p")
check("filter matches a module's keys", row_of("Finder") ~= nil and #lines() == 2, table.concat(lines(), "\n"))
panel.filter("zzz")
check("no match says so", lines()[1] == '  Nothing matches "zzz"', lines()[1])
panel.press("<Esc>")
check("Esc clears the filter first", panel.is_open() and panel.info().query == "" and row_of("Python REPL") ~= nil)

-- Details: always the row under the cursor.
on_row("PHP / Laravel / Blade")
local body = details()
for _, want in ipairs({
  "PHP / Laravel / Blade",
  "lang.php · Languages · on by default",
  "Keys  ",
  "Go to file",
  "Needs         Language servers and tool installer",
  "Installs      intelephense, pint, blade-formatter",
  "Settings      PHP version  8.4  (default)",
  "Plugins  ",
  "ricardoramirezr/blade-nav.nvim",
  "neovim/nvim-lspconfig",
}) do
  check("details show " .. want, body:find(want, 1, true) ~= nil, body)
end
local before_cr = table.concat(lines(), "\n")
panel.press("<CR>")
check("Enter opens nothing more when the details show", table.concat(lines(), "\n") == before_cr and panel.is_open())
on_row("Finder")
check("the details follow the cursor", panel.details()[1]:find("^Finder") ~= nil, details())
panel.press("s")
check(
  "s on a module without settings says so",
  panel.info().tab == "settings" and panel.info().message == "Finder has no settings",
  panel.info().message
)
panel.press("1")

on_row("Off by default")
panel.press("s")
check("s opens Settings for the module", panel.info().tab == "settings", panel.info().tab)
check("Settings starts with the core options", lines()[1]:match("^  " .. ICON .. " CORE OPTIONS$") ~= nil, lines()[1])

-- Tabs.
panel.press("<Tab>")
check("Tab goes to the next tab", panel.info().tab == "presets")
panel.press("<S-Tab>")
panel.press("<S-Tab>")
check("Shift-Tab goes back", panel.info().tab == "keys")
panel.press("5")
check("5 is Health", panel.info().tab == "health" and starts_with_heading("NEEDS A LOOK"), lines()[1])
panel.press("1")
check("1 is Modules", panel.info().tab == "modules")

-- Keys.
panel.close()
panel.open("keys")
check("open('keys') shows Keys", panel.info().tab == "keys")
title = panel.header()
check(
  "the tab bar marks Keys",
  title:gsub(ICON, ""):gsub("%s+", " "):find("1 Modules 2 Keys 3 Settings", 1, true) ~= nil,
  title
)
check("the header says which keys show", vim.endswith(title, "keys that work now"), title)
check("Core comes first", lines()[1]:match("^  " .. ICON .. " CORE  %d+ keys, always on$") ~= nil, lines()[1])
check("the filter field says what to type", panel.field() == FILTER .. " type a key or what it does", panel.field())
local function key_row(label, desc)
  for i, line in ipairs(lines()) do
    if line:match("^    " .. vim.pesc(label) .. " ") and line:find(desc, 1, true) then
      return i, line
    end
  end
end
local _, dup = key_row(",v", "Duplicate the line")
check(
  "a key row has key and description, no mode for normal",
  dup and dup:match("^    ,v%s+Duplicate the line$") ~= nil,
  dup
)
local _, dup_x = key_row(",v", "Duplicate the selection")
check("other modes show at the right", dup_x and dup_x:match("Duplicate the selection%s+visual$") ~= nil, dup_x)
local dup_x_at = key_row(",v", "Duplicate the selection")
vim.api.nvim_win_set_cursor(panel.info().win, { dup_x_at, 0 })
vim.api.nvim_exec_autocmds("CursorMoved", { buffer = panel.info().buf })
check(
  "on the selected row the key and description are bold, the tag is not",
  list_bold(dup_x_at, 4) and list_bold(dup_x_at, dup_x:find("Duplicate", 1, true) - 1) and not list_bold(
    dup_x_at,
    #dup_x - 1
  ),
  dup_x
)
foot = panel.footer()
check("the footer offers a every key", foot:find("a every key, working or not", 1, true) ~= nil, foot)
check("and enter goes to its module", foot:find("enter go to its module", 1, true) ~= nil, foot)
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
  check("Option-1", go1 and go1:match("Go to buffer 1%s+normal, visual, insert$") ~= nil, go1)
else
  check("off a Mac no Option key is listed", grep == nil and go1 == nil and find("Option") == nil)
end
check("no key is shown as the character macOS types", find("Ï") == nil and find("¡") == nil)
local _, hide = key_row("Ctrl-/", "Hide the floating terminal")
check("the terminal's Ctrl-/ key is listed once", hide and hide:match("Hide the floating terminal%s+terminal$"), hide)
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
check("an off module's heading is left out too", heading_of("PYTHON REPL") == nil)

panel.press("a")
next_key()
foot = panel.footer()
check(
  "a shows every key, and the footer offers a only keys that work",
  foot:find("a only keys that work", 1, true) ~= nil,
  foot
)
check("the header says so", vim.endswith(panel.header(), "every key, working or not"), panel.header())
local _, core_h = key_row("H", "Toggle search highlight")
check("a Nimble key you replaced says so", core_h and core_h:match("replaced by yours$") ~= nil, core_h)
local _, fixture_key = key_row("space zf", "Fixture key")
check(
  "a key of a module waiting for restart says so",
  fixture_key and fixture_key:match("after restart$") ~= nil,
  fixture_key
)
local plain_h = heading_of("PLAIN KEYS")
check("module headings use the module's name", plain_h ~= nil)
local _, zq = key_row("space zq", "Plain key not built yet")
check("a declared key with nothing behind it says not built yet", zq and zq:match("not built yet$") ~= nil, zq)
local _, repl_head = heading_of("PYTHON REPL")
check("an off module's heading says off", repl_head == "PYTHON REPL  off", repl_head)
local _, repl_key = key_row("space rr", "REPL")
check("a key of a module that is off says off", repl_key and repl_key:match("%s%s+off$") ~= nil, repl_key)
local yours = heading_of("YOURS")
check("your keys are under Yours", yours ~= nil)

panel.filter("duplicate")
check(
  "filter narrows keys by description",
  key_row(",v", "Duplicate the line") ~= nil and key_row("H", "User H") == nil and starts_with_heading("CORE"),
  table.concat(lines(), "\n")
)
panel.filter("space zp")
check(
  "filter narrows keys by key",
  #lines() == 2 and starts_with_heading("PLAIN KEYS"),
  table.concat(lines(), "\n")
)
panel.filter("<leader>zp")
check("filter takes the key as written in Lua too", #lines() == 2, table.concat(lines(), "\n"))
panel.filter("")
panel.press("a")
check("a again shows the active keys only", key_row("space zq", "Plain key not built yet") == nil)
local function on_key(label, desc)
  local i = key_row(label, desc)
  check("key " .. label .. " is shown", i ~= nil, table.concat(lines(), "\n"))
  vim.api.nvim_win_set_cursor(panel.info().win, { i, 0 })
  vim.api.nvim_exec_autocmds("CursorMoved", { buffer = panel.info().buf })
end
on_key(",v", "Duplicate the line")
local key_details = panel.details()
check(
  "the details name the key, what it does, its mode, owner and whether it works",
  key_details[1] == ",v"
    and key_details[2] == "Duplicate the line"
    and key_details[3] == ""
    and after_icon(key_details[4]) == "Mode          normal"
    and after_icon(key_details[5]) == "From          Core"
    and after_icon(key_details[6]) == "Works         yes, nothing of yours replaces it"
    and key_details[7] == ""
    and (after_icon(key_details[8]) or ""):match("^More from Core  %d+$") ~= nil,
  details()
)
local title_marks = vim.api.nvim_buf_get_extmarks(panel.info().details_buf, -1, { 0, 0 }, { 0, -1 }, { details = true })
check(
  "the key at the top is a bold key",
  #title_marks == 1 and title_marks[1][4].hl_group == "NimbleKey",
  vim.inspect(title_marks)
)
on_key("space zp", "Plain fixture key")
check(
  "a module's key says which module, with its state",
  after_icon(panel.details()[5]) == "From          Plain keys  " .. ON .. " on, live"
    and details():find("More from Plain keys  2", 1, true),
  details()
)
panel.press("gg")
info = panel.info()
local keys_more = vim.api.nvim_buf_get_lines(
  info.frame_buf,
  info.layout.list + info.layout.list_rows,
  info.layout.list + info.layout.list_rows + 1,
  false
)[1]
check("the list ends in more, without a count", keys_more:match("^│  " .. MORE .. " more%s+│") ~= nil, keys_more)
on_key("space zp", "Plain fixture key")
panel.press("<CR>")
check(
  "enter goes to the key's module, on its row",
  panel.info().tab == "modules" and vim.api.nvim_get_current_line():find("Plain keys", 1, true) ~= nil,
  vim.api.nvim_get_current_line()
)
panel.press("2")
on_key(",v", "Duplicate the line")
panel.press("<CR>")
check(
  "a Core key has no module, and enter says so",
  panel.info().tab == "keys" and panel.info().message == "Core keys belong to no module",
  panel.info().message
)
panel.close()

-- The frame: three windows, the border joined to the rules and the divider, "N more", the
-- selected row, group jumps, the help and the details scroll.
panel.open("modules")
info = panel.info()
local frame_lines = vim.api.nvim_buf_get_lines(info.frame_buf, 0, -1, false)
local L = info.layout
check("the frame window is not focusable", frame_config().focusable == false)
check("the details window is not focusable", vim.api.nvim_win_get_config(info.details).focusable == false)
check("the list is 50 cells wide beside the details", config().width == 50, config().width)
check(
  "the top rule joins the sides and the divider",
  frame_lines[3] == "├" .. ("─"):rep(50) .. "┬" .. ("─"):rep(L.iw - 51) .. "┤",
  frame_lines[3]
)
check(
  "the bottom rule too",
  frame_lines[#frame_lines - 2] == "├" .. ("─"):rep(50) .. "┴" .. ("─"):rep(L.iw - 51) .. "┤",
  frame_lines[#frame_lines - 2]
)
check("the divider runs down the body", vim.fn.strcharpart(frame_lines[10], 51, 1) == "│", frame_lines[10])
check(
  "the corners are square",
  vim.startswith(frame_lines[1], "┌")
    and vim.endswith(frame_lines[1], "┐")
    and vim.startswith(frame_lines[#frame_lines], "└"),
  frame_lines[1]
)
local more_row = frame_lines[L.list + L.list_rows + 1]
check(
  "a list longer than the window ends in N more",
  more_row:match("^│  " .. MORE .. " %d+ more%s+│") ~= nil,
  more_row
)
check(
  "with the muted arrow",
  vim.list_contains(frame_groups(L.list + L.list_rows, #"│  "), icons.get("mark.more_below").hl),
  vim.inspect(frame_groups(L.list + L.list_rows, #"│  "))
)
check(
  "the list window leaves that row to the frame",
  config().height == L.list_rows - 1,
  vim.inspect({ config().height, L.list_rows })
)
list_win = panel.info().win
for _ = 1, 100 do
  if vim.fn.line("w0", list_win) > 1 then
    break
  end
  panel.press("j")
  vim.cmd("redraw")
end
check(
  "the list scrolls only when j leaves its last row, so the cursor row can be the last shown",
  vim.fn.line("w0", list_win) > 1 and vim.fn.line(".", list_win) == vim.fn.line("w$", list_win),
  vim.inspect({ vim.fn.line(".", list_win), vim.fn.line("w$", list_win) })
)
panel.press("gg")
panel.press("G")
local more_after = vim.api.nvim_buf_get_lines(info.frame_buf, L.list + L.list_rows, L.list + L.list_rows + 1, false)[1]
check("at the end nothing more", not more_after:find("more", 1, true), more_after)
panel.press("gg")
check("gg goes back to the first module", vim.api.nvim_get_current_line() == "  " .. ON .. " Finder")
local sel = vim.api.nvim_buf_get_extmarks(
  info.buf,
  vim.api.nvim_create_namespace("nimblevim.panel.sel"),
  0,
  -1,
  { details = true }
)
local sel_groups = {}
for _, m in ipairs(sel) do
  sel_groups[#sel_groups + 1] = m[4].hl_group
end
check(
  "the selected row's name is bright, its checkbox keeps its colour",
  #sel > 0 and sel[1][2] == 1 and vim.list_contains(sel_groups, "NimblePanelSel"),
  vim.inspect(sel)
)
local bar = vim.iter(sel):find(function(m)
  return m[4].virt_text and m[4].virt_text[1][1] == require("nimblevim.ui.mark").bar
end)
check(
  "the selected row has the leaf bar in its first cell",
  bar and bar[2] == 1 and bar[4].virt_text[1][2] == "NimbleSelectBar" and bar[4].virt_text_win_col == 0,
  vim.inspect(sel)
)
check(
  "the selected row is on the selection colour",
  vim.wo[info.win].winhighlight:find("CursorLine:NimblePanelCursorLine", 1, true) ~= nil
)
panel.press("]")
check(
  "] goes to the next group",
  vim.api.nvim_get_current_line():find("PHP / Laravel / Blade", 1, true) ~= nil,
  vim.api.nvim_get_current_line()
)
panel.press("j")
panel.press("[")
check(
  "[ goes back to the start of the group",
  vim.api.nvim_get_current_line():find("PHP / Laravel / Blade", 1, true) ~= nil
)
panel.press("[")
check(
  "and again to the group before",
  vim.api.nvim_get_current_line() == "  " .. ON .. " Finder",
  vim.api.nvim_get_current_line()
)
vim.o.lines = 20
vim.api.nvim_exec_autocmds("VimResized", {})
on_row("PHP / Laravel / Blade")
local top = vim.fn.getwininfo(info.details)[1].topline
local php_row = vim.fn.line(".", info.win)
panel.press("<C-d>")
local scrolled = vim.fn.getwininfo(info.details)[1].topline
check("Ctrl-d scrolls the details", scrolled > top, vim.inspect({ top, scrolled }))
check("and leaves the list's row", vim.fn.line(".", info.win) == php_row)
panel.press("<C-u>")
check("Ctrl-u scrolls them back", vim.fn.getwininfo(info.details)[1].topline == top)
vim.o.lines = 45
vim.api.nvim_exec_autocmds("VimResized", {})
panel.press("?")
check("? shows the help in the details", after_icon(panel.details()[1]) == "Keys in Modules", details())
check(
  "the help lists the tab's keys and the frame's",
  details():find("space%s+toggle") and details():find("%[ %]%s+previous, next group"),
  details()
)
panel.press("<Esc>")
check(
  "Esc closes the help first",
  panel.is_open() and panel.details()[1]:find("PHP / Laravel / Blade", 1, true) == 1,
  details()
)

-- Narrow: one column, Enter opens the details under the row.
vim.o.columns = 90
vim.api.nvim_exec_autocmds("VimResized", {})
info = panel.info()
check("below the breakpoint the panel is narrow", info.narrow and config().width == frame_config().width - 2)
check("the details window hides", vim.api.nvim_win_get_config(info.details).hide == true)
foot = panel.footer()
check(
  "the narrow footer offers enter open/close",
  foot:find("enter open/close", 1, true) and not foot:find("Ctrl-d", 1, true),
  foot
)
local _, syn = row_of("Syntax and text objects")
check("a row shows its key count at the right", syn and syn:match("  %d+ keys$") ~= nil, syn)
on_row("Finder")
panel.press("<CR>")
local _, open_row = row_of("Finder")
check(
  "Enter opens the details under the row",
  open_row:match(vim.pesc(OPEN) .. " $") ~= nil and panel.details()[1] == "editor.finder · on by default",
  details()
)
local open_at = row_of("Finder")
check(
  "the open row's name is bold and its chevron is not",
  list_bold(open_at, open_row:find("Finder", 1, true) - 1) and not list_bold(open_at, #open_row - #OPEN - 1),
  open_row
)
local first_block = vim.fn.line(".", info.win) + 1
check("the block is indented 6", lines()[first_block]:match("^      editor%.finder") ~= nil, lines()[first_block])
check(
  "the block is on its own colour",
  #vim.tbl_filter(
      function(m)
        return m[4].hl_group == "NimblePanelOpen"
      end,
      vim.api.nvim_buf_get_extmarks(info.buf, -1, { first_block - 1, 0 }, { first_block - 1, -1 }, { details = true })
    ) == 1
)
panel.press("j")
check(
  "j skips the block",
  vim.api.nvim_get_current_line():find("File tree", 1, true) ~= nil,
  vim.api.nvim_get_current_line()
)
panel.press("k")
panel.press("<CR>")
check("Enter again closes it", #panel.details() == 0 and not select(2, row_of("Finder")):find(OPEN, 1, true))
vim.o.columns = 160
vim.api.nvim_exec_autocmds("VimResized", {})
check("wide again", not panel.info().narrow and vim.api.nvim_win_get_config(info.details).hide == false)
panel.close()

-- Paging: Ctrl-f Ctrl-b a page, Ctrl-d Ctrl-u half a page where they do not scroll the details
-- beside the list; always to an item, with the view.
vim.cmd("winsize 160 30")
vim.api.nvim_exec_autocmds("VimResized", {})
local sel_ns = vim.api.nvim_create_namespace("nimblevim.panel.sel")
local function at()
  return vim.fn.line(".", panel.info().win)
end
-- scrolls: Ctrl-d Ctrl-u scroll the details here, and leave the row.
local function paging(where, scrolls)
  local win = panel.info().win
  local h = vim.api.nvim_win_get_height(win)
  local half = scrolls and 0 or math.floor(h / 2)
  local steps = { ["<C-f>"] = h - 2, ["<C-b>"] = 2 - h, ["<C-d>"] = half, ["<C-u>"] = half == 0 and 0 or -half }
  panel.press("G")
  local last = at()
  panel.press("gg")
  local first = at()
  for _, lhs in ipairs({ "<C-d>", "<C-f>", "<C-d>", "<C-u>", "<C-b>" }) do
    local from = at()
    panel.press(lhs)
    vim.cmd("redraw")
    local row, step = at(), steps[lhs]
    local moved = row - from
    local ok = moved == step
      or (step > 0 and (moved > step and moved <= step + 2 or row == last))
      or (step < 0 and (moved < step and moved >= step - 2 or row == first))
    check(
      where .. ": " .. lhs .. " moves " .. step .. " rows, to an item",
      ok and #vim.api.nvim_buf_get_extmarks(panel.info().buf, sel_ns, { row - 1, 0 }, { row - 1, -1 }, {}) > 0,
      vim.inspect({ from, row, step })
    )
    check(
      where .. ": the first row shown after " .. lhs .. " is not blank",
      lines()[vim.fn.line("w0", win)] ~= "",
      vim.fn.line("w0", win)
    )
  end
  for _ = 1, 30 do
    panel.press("<C-f>")
  end
  check(where .. ": Ctrl-f stops at the last item", at() == last, vim.inspect({ at(), last }))
  panel.press("<C-d>")
  check(where .. ": and Ctrl-d", at() == last)
  for _ = 1, 30 do
    panel.press("<C-b>")
  end
  check(
    where .. ": Ctrl-b stops at the first item, its heading shown",
    at() == first and vim.fn.line("w0", win) == 1,
    vim.inspect({ at(), first })
  )
  panel.press("<C-u>")
  check(where .. ": and Ctrl-u", at() == first)
end

panel.open("keys")
check("the Keys list is longer than two pages", #lines() > 2 * vim.api.nvim_win_get_height(panel.info().win), #lines())
check("Keys shows its details beside the list here", not panel.info().narrow)
paging("Keys")
panel.press("<C-f>")
local keys_row = at()
check(
  "the details follow the paged row",
  vim.api.nvim_get_current_line():find(vim.trim(panel.details()[1]), 1, true) ~= nil,
  vim.inspect({ vim.api.nvim_get_current_line(), panel.details()[1] })
)
panel.press("1")
panel.press("2")
check("the tab keeps the paged row", at() == keys_row, vim.inspect({ at(), keys_row }))
panel.press("?")
check("the Keys help says Ctrl-d moves the list", details():find("Ctrl%-d Ctrl%-u%s+half a page down, up"), details())
check("and names Ctrl-f Ctrl-b", details():find("Ctrl%-f Ctrl%-b%s+page down, up"), details())
paging("Keys with the help")
panel.press("<Esc>")
panel.press("a")
paging("every key")
panel.press("a")
panel.filter("e")
paging("Keys filtered")
panel.filter("")
panel.close()

panel.open("modules")
info = panel.info()
paging("Modules", true)
panel.press("?")
check(
  "the Modules help says Ctrl-d scrolls the details",
  details():find("Ctrl%-d Ctrl%-u%s+scroll the details"),
  details()
)
panel.press("<Esc>")
vim.cmd("winsize 90 30")
vim.api.nvim_exec_autocmds("VimResized", {})
check("narrow", panel.info().narrow)
panel.press("?")
check(
  "the narrow help says Ctrl-d moves the list",
  table.concat(lines(), "\n"):find("Ctrl%-d Ctrl%-u%s+half a page down, up"),
  table.concat(lines(), "\n")
)
panel.press("<Esc>")
panel.press("gg")
panel.press("<CR>")
check("with a row's details open under it", #panel.details() > 0)
paging("Modules narrow")
panel.close()
for _, tab in ipairs({ "settings", "presets", "health" }) do
  panel.open(tab)
  paging(tab .. " narrow")
  panel.close()
end
vim.cmd("winsize 160 30")
vim.api.nvim_exec_autocmds("VimResized", {})
for _, tab in ipairs({ "settings", "presets", "health" }) do
  panel.open(tab)
  paging(tab, true)
  panel.close()
end
vim.cmd("winsize 160 45")
vim.api.nvim_exec_autocmds("VimResized", {})

-- The list and details widths at common terminal sizes: the details beside the list from 100
-- columns, every tab as drawn at 150. { list, details } or false for narrow; then the frame width.
for _, s in ipairs({
  { 80, 24, 78, { false, false, false, false, false } },
  { 100, 28, 96, { { 50, 39 }, { 53, 36 }, { 50, 39 }, { 50, 39 }, { 53, 36 } } },
  { 120, 34, 108, { { 50, 51 }, { 65, 36 }, { 50, 51 }, { 50, 51 }, { 58, 43 } } },
  { 150, 42, 138, { { 50, 81 }, { 80, 51 }, { 50, 81 }, { 50, 81 }, { 58, 73 } } },
}) do
  vim.cmd(("winsize %d %d"):format(s[1], s[2]))
  vim.api.nvim_exec_autocmds("VimResized", {})
  for i, tab in ipairs({ "modules", "keys", "settings", "presets", "health" }) do
    panel.open(tab)
    local l, want = panel.info().layout, s[4][i]
    local got = l.wide and { l.list_w, l.details.width } or false
    local size = ("%s at %dx%d"):format(tab, s[1], s[2])
    check(
      size .. ": " .. (want and ("list %d, details %d"):format(want[1], want[2]) or "narrow"),
      vim.deep_equal(got, want) and frame_config().width == s[3],
      vim.inspect({ got, frame_config().width })
    )
    if l.wide then
      local over = vim.iter(panel.details()):find(function(line)
        return vim.fn.strdisplaywidth(line) > l.details.width
      end)
      check(size .. ": every details line fits the pane", over == nil, over)
    end
    panel.close()
  end
end

-- A details line too long for the pane goes on under the piece it overflows in; Keys' list of the
-- owner's other keys is cut instead.
local function on_setting(name)
  local i = vim.iter(ipairs(lines())):find(function(_, line)
    return line:match("^    " .. vim.pesc(name) .. "  ") ~= nil
  end)
  check("row " .. name .. " is shown", i ~= nil, table.concat(lines(), "\n"))
  vim.api.nvim_win_set_cursor(panel.info().win, { i, 0 })
  vim.api.nvim_exec_autocmds("CursorMoved", { buffer = panel.info().buf })
end
vim.cmd("winsize 100 28")
vim.api.nvim_exec_autocmds("VimResized", {})
panel.open("settings")
on_setting("Colour theme")
local shown = panel.details()
local saved_at = vim.iter(ipairs(shown)):find(function(_, line)
  return line:find("nimble.json, under$") ~= nil
end)
local function col_of(line, s)
  return vim.fn.strdisplaywidth(line:sub(1, line:find(s, 1, true) - 1))
end
check(
  "Saved in goes on under its value",
  saved_at
    and shown[saved_at + 1]:match("^%s+settings%.core%.theme$")
    and col_of(shown[saved_at], "nimble.json") == col_of(shown[saved_at + 1], "settings"),
  details()
)
on_setting("Indent width")
shown = panel.details()
saved_at = vim.iter(ipairs(shown)):find(function(_, line)
  return line:find("nimble.json, under$") ~= nil
end)
check(
  "a word too long for its room breaks after a dot",
  saved_at
    and shown[saved_at + 1]:match("^%s+settings%.core%.$")
    and shown[saved_at + 2]:match("^%s+indent_width$")
    and col_of(shown[saved_at + 2], "indent") == col_of(shown[saved_at], "nimble.json"),
  details()
)
panel.open("keys")
check(
  "Keys' other keys are cut, one line each",
  vim.iter(panel.details()):any(function(line)
    return vim.endswith(line, "…")
  end),
  details()
)
panel.close()
vim.cmd("winsize 150 42")
vim.api.nvim_exec_autocmds("VimResized", {})
panel.open("settings")
on_setting("Colour theme")
check("on one line at 150 columns", details():find("nimble.json, under settings.core.theme", 1, true), details())
panel.close()
vim.cmd("winsize 160 45")
vim.api.nvim_exec_autocmds("VimResized", {})

-- Tiny editor: no error, the panel fits.
local cols, rows = vim.o.columns, vim.o.lines
vim.o.columns, vim.o.lines = 60, 15
local ok, err = pcall(panel.open, "modules")
check("opens at 60x15", ok and panel.is_open(), err)
local c = frame_config()
check("fits 60x15", c.width <= 60 and c.height <= 15 - vim.o.cmdheight, vim.inspect({ c.width, c.height }))
check("the header still has the tab shown at 60 wide", panel.header():find("1 Modules", 1, true) ~= nil, panel.header())
check("footer fits", vim.api.nvim_strwidth(panel.footer()) <= c.width - 2, panel.footer())
ok, err = pcall(panel.open, "keys")
check("Keys at 60x15", ok, err)
vim.o.columns, vim.o.lines = 20, 6
ok, err = pcall(vim.api.nvim_exec_autocmds, "VimResized", {})
check("resizes to 20x6 without error", ok and panel.is_open(), err)
c = frame_config()
check("fits 20x6", c.width <= 20 and c.height <= 6, vim.inspect({ c.width, c.height }))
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
  return l:match("^  " .. ON) ~= nil
end), table.concat(lines(), "\n"))
ok, err = pcall(panel.open, "keys")
check("Keys shows with every module off", ok and starts_with_heading("CORE"), err)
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
local bar = panel.footer()
check(
  "the footer says what is wrong",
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
check("while the panel is open, its footer is the only word on it", warnings() == 0, vim.inspect(notes))
panel.close()
state.read()
check("closing the panel does not warn again about what it showed", warnings() == 0, vim.inspect(notes))
vim.fn.writefile({ "[1," }, state.path())
state.read()
state.read()
check("outside the panel, a broken nimble.json warns once", warnings() == 1, vim.inspect(notes))
vim.fn.writefile(good, state.path())

check("no unexpected warnings", not vim.iter(notes):any(function(msg)
  return msg:find(" panel", 1, true) ~= nil
end), vim.inspect(notes))
local now = snapshot()
now.maps = now.maps - 1 -- <leader>zp, set when Plain keys came on
check("everything closed", vim.deep_equal(before, now), vim.inspect({ before, now }))
vim.fn.delete(dir, "rf")
