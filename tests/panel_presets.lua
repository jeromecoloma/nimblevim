-- Run with: make test
-- The Presets tab without lazy.nvim: the built-in presets over the real modules, and presets of
-- your own over the fixture modules, from a lua/user/presets.lua written here.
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
vim.fn.mkdir(dir .. "/lua/user", "p")
vim.fn.writefile({
  "return {",
  '  { name = "Fixture set", desc = "Base on, On off", on = { "fixture.base", "fixture.nope" }, off = { "fixture.on" } },',
  '  { name = "Keep on", off = { "fixture.base" } },',
  '  { name = "Both off", off = { "fixture.on", "fixture.base" } },',
  '  { name = "Plugin", on = { "fixture.off" } },',
  '  { name = "" },',
  '  { name = "Writing", desc = "Mine", off = { "lang.php" } },',
  "}",
}, dir .. "/lua/user/presets.lua")
vim.opt.rtp:prepend(dir)
vim.g.nimblevim_state_path = dir .. "/nimble.json"
vim.o.swapfile = false
vim.o.columns, vim.o.lines = 160, 45

local notes = {}
vim.notify = function(msg)
  notes[#notes + 1] = msg
end

local state = require("nimblevim.state")
state.write({})
require("nimblevim").setup({})
local modules = require("nimblevim.modules")
local panel = require("nimblevim.panel")
local presets = require("nimblevim.panel.presets")
local builtin = require("nimblevim.presets")

local function json()
  return state.read()
end
-- nimble.json as the next start will leave it: pending switch-offs done, as modules.finish_pending does.
local function after_restart()
  local data = vim.deepcopy(json())
  data.modules = data.modules or {}
  for _, id in ipairs(data.off_after_restart or {}) do
    if modules.get(id).default then
      data.modules[id] = false
    else
      data.modules[id] = nil
    end
  end
  data.off_after_restart = nil
  if vim.tbl_isempty(data.modules) then
    data.modules = nil
  end
  return data
end
local function lines()
  return panel.lines()
end
local function body()
  return table.concat(lines(), "\n")
end
local function row_of(name)
  for i, line in ipairs(lines()) do
    if line:match("^   " .. vim.pesc(name) .. " ") then
      return i, line
    end
  end
end
local function on_row(name)
  local i = row_of(name)
  check("row " .. name .. " is shown", i ~= nil, body())
  vim.api.nvim_win_set_cursor(panel.info().win, { i, 0 })
end
local function footer()
  return table.concat(vim.tbl_map(function(c)
    return c[1]
  end, vim.api.nvim_win_get_config(panel.info().win).footer))
end
local function message()
  return panel.info().message or ""
end
local function preset(name)
  for _, p in ipairs((presets.list())) do
    if p.name == name then
      return p
    end
  end
end
local function sorted(list)
  list = vim.deepcopy(list)
  table.sort(list)
  return list
end

-- The built-in presets are plain data over real modules, and name only changes from the defaults.

check("five built-in presets", #builtin == 5, #builtin)
check(
  "in the plan's order",
  vim.deep_equal(
    vim.tbl_map(function(p)
      return p.name
    end, builtin),
    { "PHP / Laravel", "Python", "Flutter", "Writing", "Minimal" }
  )
)
for _, p in ipairs(builtin) do
  local seen = {}
  for _, pair in ipairs({ { p.on, false }, { p.off, true } }) do
    for _, id in ipairs(pair[1]) do
      local mod = modules.get(id)
      check(p.name .. ": " .. id .. " is a module", mod ~= nil)
      check(p.name .. ": " .. id .. " differs from its default", mod.default == pair[2])
      check(p.name .. ": " .. id .. " is named once", not seen[id])
      seen[id] = true
    end
  end
  check(p.name .. " has a description", type(p.desc) == "string" and #p.desc > 0)
  local d = presets.diff(p)
  check(
    p.name .. " applies cleanly from the defaults: nothing it switches off stays on",
    #d.stays == 0 and #d.unknown == 0 and #d.on == #p.on and #d.off == #p.off,
    vim.inspect(d)
  )
end

-- The list: built-in, Defaults, then yours; yours replaces a built-in of the same name.

local list, problems = presets.list()
check(
  "list order",
  vim.deep_equal(
    vim.tbl_map(function(p)
      return p.name
    end, list),
    {
      "PHP / Laravel",
      "Python",
      "Flutter",
      "Minimal",
      "Defaults",
      "Fixture set",
      "Keep on",
      "Both off",
      "Plugin",
      "Writing",
    }
  ),
  vim.inspect(vim.tbl_map(function(p)
    return p.name
  end, list))
)
check(
  "a preset with no name is skipped and named",
  #problems == 1 and problems[1]:find("preset 5 has no name", 1, true)
)
check("your Writing replaced the built-in one", preset("Writing").desc == "Mine" and preset("Writing").user)

-- The diff from the defaults.

local minimal = preset("Minimal")
local d = presets.diff(minimal)
check("Minimal switches nothing on", #d.on == 0, vim.inspect(d.on))
check("Minimal switches off what it lists", vim.deep_equal(sorted(d.off), sorted(minimal.off)), vim.inspect(d.off))
check("in the Modules tab's order", d.off[1] == "lang.php" and d.off[#d.off] == "tools.tag-jump", vim.inspect(d.off))
d = presets.diff(preset("PHP / Laravel"))
check(
  "PHP / Laravel diff",
  vim.deep_equal(d.on, { "git.fugitive", "tools.test", "tools.diagnostics-list" })
    and vim.deep_equal(d.off, { "lang.python", "lang.dart", "lang.rust" }),
  vim.inspect(d)
)
check("Defaults is in use", presets.in_use(preset("Defaults")))
d = presets.diff(preset("Fixture set"))
check(
  "an unknown module id is set apart",
  vim.deep_equal(d.on, { "fixture.base" })
    and vim.deep_equal(d.off, { "fixture.on" })
    and vim.deep_equal(d.unknown, { "fixture.nope" }),
  vim.inspect(d)
)

-- The tab.

panel.open("presets")
check("open('presets') shows Presets", panel.info().tab == "presets")
check("the first line is the heading", lines()[1] == " PRESETS", lines()[1])
local _, php = row_of("PHP / Laravel")
check(
  "a row reads name, description, count",
  php and php:match("^   PHP / Laravel%s+PHP and web, plus Pest.*%s3 on, 3 off%s*$"),
  php
)
local _, min_row = row_of("Minimal")
check("Minimal counts 20 off", min_row and min_row:match("%s20 off%s*$"), min_row)
local _, def = row_of("Defaults")
check("Defaults is marked in use", def and def:match("%sin use%s*$"), def)
check("Defaults comes before yours", row_of("Defaults") < row_of("Fixture set"))
check("your presets are under YOURS", vim.list_contains(lines(), " YOURS") and row_of("Fixture set") > 0)
check("the skipped preset is shown", body():find("preset 5 has no name, skipped", 1, true) ~= nil, body())
check("footer offers enter review", footer():find("enter review and apply", 1, true) ~= nil, footer())

panel.filter("lean")
check("the filter finds a preset by description", row_of("Minimal") and not row_of("Python"), body())
panel.press("<Esc>")

-- Minimal, then Defaults, through the tab.

local notes_before = #notes
on_row("Minimal")
panel.press("<CR>")
check("Enter shows what it will do", lines()[1] == " Minimal", body())
check("and asks", body():find("Apply it? enter yes, esc no", 1, true) ~= nil, body())
check("it lists the switch-offs", body():find("Switch off after restart (20)", 1, true) ~= nil, body())
check("by name", body():find("\n   PHP / Laravel / Blade\n", 1, true) ~= nil, body())
check("footer offers apply and back", footer():find("enter apply   esc back", 1, true) ~= nil, footer())
check("nothing changed yet", vim.deep_equal(json(), {}), vim.inspect(json()))
panel.press("<Esc>")
check("Esc goes back to the list", row_of("Minimal") ~= nil and panel.is_open())
check("onto the same row", vim.api.nvim_get_current_line():match("^   Minimal ") ~= nil)
panel.press("<CR>")
panel.press("<CR>")
check("Enter applies it", vim.deep_equal(json().off_after_restart, sorted(minimal.off)), vim.inspect(json()))
check("nothing else is saved", json().modules == nil, vim.inspect(json()))
check("the report", message() == "Minimal: 0 on now, 20 off after restart", message())
_, min_row = row_of("Minimal")
check("Minimal now reads in use", min_row and min_row:match("in use%s*$"), min_row)
_, def = row_of("Defaults")
check("Defaults now counts 20 on", def and def:match("%s20 on%s*$"), def)
check("the footer counts 20 pending", footer():find("20 pending: quit and start again", 1, true) ~= nil, footer())
check("PHP keys are still set: nothing is torn down", modules.is_on("lang.php"))
on_row("Defaults")
panel.press("<CR>")
check("Defaults lists 20 to switch on", body():find("Switch on now (20)", 1, true) ~= nil, body())
panel.press("<CR>")
check("Defaults puts nimble.json back to {}", vim.deep_equal(json(), {}), vim.inspect(json()))
check("the report", message() == "Defaults: 20 on now, 0 off after restart", message())
check("no notification", #notes == notes_before, vim.inspect(notes))

-- Your preset with an unknown module: one warning, the rest applied.

on_row("Fixture set")
panel.press("<CR>")
check("details show the switch-on", body():find("Switch on now (1)\n   Base", 1, true) ~= nil, body())
check("details show the switch-off", body():find("Switch off after restart (1)\n   On by default", 1, true) ~= nil)
check("details show the unknown id", body():find("Not a module, skipped (1)\n   fixture.nope", 1, true) ~= nil)
panel.press("y")
check(
  "the rest is applied",
  json().modules["fixture.base"] == true and vim.deep_equal(json().off_after_restart, { "fixture.on" }),
  vim.inspect(json())
)
check(
  "one warning names it",
  message() == "Fixture set: 1 on now, 1 off after restart. Skipped unknown module fixture.nope"
    and panel.info().level == "warn",
  message()
)
check("and no notification", #notes == notes_before, vim.inspect(notes))
local _, fixture_row = row_of("Fixture set")
check("Fixture set reads in use", fixture_row and fixture_row:match("in use%s*$"), fixture_row)

-- A switch-off that another module needs stays on and is named.

on_row("Keep on")
panel.press("<CR>")
check(
  "details say what stays on and why",
  body():find("Stays on, another module needs it (1)\n   Base   needed by On by default", 1, true) ~= nil,
  body()
)
panel.press("<CR>")
check(
  "Base stays on, On by default is on again",
  vim.deep_equal(json(), { modules = { ["fixture.base"] = true } }),
  vim.inspect(json())
)
check(
  "the report names it",
  message() == "Keep on: 1 on now, 0 off after restart. Base stays on: needed by On by default"
    and panel.info().level == "warn",
  message()
)
_, fixture_row = row_of("Keep on")
check("Keep on reads in use", fixture_row and fixture_row:match("in use%s*$"), fixture_row)

-- Switching off a module and the one that needs it: both go.

local r = presets.apply(preset("Both off"))
check(
  "both are off after restart",
  #r.off == 2 and #r.stays == 0 and vim.deep_equal(json().off_after_restart, { "fixture.base", "fixture.on" }),
  vim.inspect({ r, json() })
)
check("and nimble.json after a restart", vim.deep_equal(after_restart(), { modules = { ["fixture.on"] = false } }))
r = presets.apply(preset("Defaults"))
check("Defaults: On by default on again", #r.on_now == 1 and #r.off == 0, vim.inspect(r))
check(
  "nimble.json is {} once the pending switch-off is counted",
  vim.deep_equal(after_restart(), {}),
  vim.inspect(json())
)

-- A module that cannot load now (no lazy.nvim here): on after restart.

local text, level = presets.report(preset("Plugin"), presets.apply(preset("Plugin")))
check(
  "a module that waits for a restart is counted",
  text == "Plugin: 0 on now, 0 off after restart, 1 on after restart" and level == "warn",
  text
)
check("saved as on", json().modules["fixture.off"] == true)
check("Plugin reads in use", presets.in_use(preset("Plugin")))
panel.close()

-- A broken user file is shown, not raised.

vim.fn.writefile({ "return {" }, dir .. "/lua/user/presets.lua")
list, problems = presets.list()
check(
  "a broken lua/user/presets.lua is one line",
  #problems == 1 and problems[1]:find("failed", 1, true),
  vim.inspect(problems)
)
check("the built-in presets stay", #list == 6)
vim.fn.writefile({ "return { name = 'not a list' }" }, dir .. "/lua/user/presets.lua")
_, problems = presets.list()
check(
  "a table that is not a list says so",
  problems[1] == "lua/user/presets.lua must return a list of presets",
  problems[1]
)

-- Every module off, and a small editor.

local all_off = {}
for _, mod in ipairs(modules.all()) do
  all_off[mod.id] = false
end
state.write({ modules = all_off })
local ok, err = pcall(panel.open, "presets")
check("Presets shows with every module off", ok and row_of("Minimal") ~= nil, err)
_, def = row_of("Defaults")
check("Defaults counts what it would switch on", def and def:match("%d+ on%s*$"), def)
panel.close()
vim.o.columns, vim.o.lines = 60, 15
ok, err = pcall(panel.open, "presets")
check("opens at 60x15", ok and panel.is_open(), err)
local width = vim.api.nvim_win_get_config(panel.info().win).width
check(
  "rows fit",
  vim.iter(lines()):all(function(l)
    return vim.api.nvim_strwidth(l) <= width
  end),
  body()
)
on_row("Minimal")
panel.press("<CR>")
check("details at 60x15", lines()[1] == " Minimal", body())
panel.close()
check("no notification at all", #notes == notes_before, vim.inspect(notes))
vim.fn.delete(dir, "rf")
