-- Run with: nvim --headless --clean -l tests/modules.lua
-- The plugin is reached through package.path only, as when lazy.nvim imports its specs,
-- so discovery of the plugin's own modules runs without nimblevim on the runtimepath.
local root = vim.fn.getcwd()
package.path = root .. "/lua/?.lua;" .. root .. "/lua/?/init.lua;" .. package.path
vim.opt.rtp:prepend(root .. "/tests/fixtures/rtp")

local function check(name, ok, detail)
  if not ok then
    io.stderr:write("FAIL " .. name .. (detail and (": " .. tostring(detail)) or "") .. "\n")
    os.exit(1)
  end
  io.stdout:write("ok   " .. name .. "\n")
end

local dir = vim.fn.tempname()
vim.fn.mkdir(dir, "p")
vim.g.nimblevim_state_path = dir .. "/nimble.json"

local notes = {}
vim.notify = function(msg)
  notes[#notes + 1] = msg
end
local function noted(text)
  return vim.iter(notes):any(function(msg)
    return msg:find(text, 1, true) ~= nil
  end)
end

local state = require("nimblevim.state")
local function use(data)
  state.write(vim.deepcopy(data))
end

local function ids(list)
  return vim.tbl_map(function(m)
    return m.id
  end, list)
end
local function fixtures(list)
  return vim.tbl_filter(function(id)
    return vim.startswith(id, "fixture.")
  end, ids(list))
end

local ok, modules = pcall(require, "nimblevim.modules")
check("require nimblevim.modules", ok, modules)

local all_ok, all = pcall(modules.all)
check("all() runs with bad files present", all_ok, all)

check(
  "fixture modules are discovered",
  vim.deep_equal(
    fixtures(all),
    { "fixture.base", "fixture.cycle-a", "fixture.cycle-b", "fixture.needy", "fixture.off", "fixture.on" }
  ),
  vim.inspect(fixtures(all))
)

local sorted = ids(all)
table.sort(sorted)
check("all() is sorted by id", vim.deep_equal(ids(all), sorted))

check("a file that errors is skipped with a warning", noted("/fixture/broken.lua") and noted("broken on purpose"))
check(
  "a bad shape is skipped with a warning",
  noted("/fixture/bad-shape.lua") and noted("default must be true or false")
)
check("init.lua files are never modules", not noted("init.lua must never be loaded"), vim.inspect(notes))
check("no module comes from an init.lua", not vim.iter(ids(all)):any(function(id)
  return id:match("%.init$") ~= nil or id:match("^modules%.") ~= nil
end))

local own = vim.fn.glob(root .. "/lua/nimblevim/modules/*/*.lua", true, true)
local own_missing = vim.tbl_filter(function(path)
  local id = vim.fn.fnamemodify(path, ":h:t") .. "." .. vim.fn.fnamemodify(path, ":t:r")
  return vim.fn.fnamemodify(path, ":t:r") ~= "init" and not modules.get(id) and not noted(path)
end, own)
check("the plugin's own modules are found off the runtimepath", #own_missing == 0, vim.inspect(own_missing))

check("get() returns the module table", modules.get("fixture.on").name == "On by default")
check("get() of an unknown id is nil", modules.get("fixture.missing") == nil)
check("all() is cached", modules.all() == all)

use({})
check("is_on follows the default (on)", modules.is_on("fixture.on") == true)
check("is_on follows the default (off)", modules.is_on("fixture.off") == false)
check("is_on of an unknown id is false", modules.is_on("fixture.missing") == false)

use({ modules = { ["fixture.on"] = false, ["fixture.off"] = true } })
check("is_on follows a stored off", modules.is_on("fixture.on") == false)
check("is_on follows a stored on", modules.is_on("fixture.off") == true)

use({})
local enabled = fixtures(modules.enabled())
check(
  "enabled() adds what an on module needs, needs first",
  vim.deep_equal(enabled, { "fixture.base", "fixture.on" }),
  vim.inspect(enabled)
)

use({ modules = { ["fixture.needy"] = true } })
notes = {}
enabled = fixtures(modules.enabled())
check(
  "needs are pulled in once each",
  vim.deep_equal(enabled, { "fixture.off", "fixture.base", "fixture.needy", "fixture.on" }),
  vim.inspect(enabled)
)
check("an unknown need is a warning", noted("fixture.needy needs unknown module fixture.missing"), vim.inspect(notes))

use({ modules = { ["fixture.base"] = false } })
notes = {}
check("a module saved as off is not is_on", not modules.is_on("fixture.base"))
check("but it is running when an on module needs it", modules.running("fixture.base"))
check("running() of an off module is false", not modules.running("fixture.off"))
modules.spec()
check(
  "building the plugin list warns that it stays on",
  noted("fixture.base is off in nimble.json but stays on: fixture.on needs it"),
  vim.inspect(notes)
)

use({ modules = { ["lang.php"] = false, ["tools.php-refactor"] = false } })
check("lang.php saved as off stays off with the default modules", not modules.running("lang.php"))

use({ modules = { ["fixture.cycle-a"] = true } })
notes = {}
local cycle_ok, cycle = pcall(modules.enabled)
check("a needs cycle does not crash", cycle_ok, cycle)
enabled = fixtures(cycle)
check(
  "a needs cycle still enables both",
  vim.deep_equal(enabled, { "fixture.cycle-b", "fixture.cycle-a", "fixture.base", "fixture.on" }),
  vim.inspect(enabled)
)
check("a needs cycle is a warning", noted("needs cycle"), vim.inspect(notes))

use({})
check("settings() are the defaults", vim.deep_equal(modules.settings("fixture.on"), { size = "m", depth = 2 }))
use({ settings = { ["fixture.on"] = { size = "l", stray = true } } })
check(
  "settings() merge stored values over defaults",
  vim.deep_equal(modules.settings("fixture.on"), { size = "l", depth = 2 }),
  vim.inspect(modules.settings("fixture.on"))
)
check("settings() of a module without settings is {}", vim.deep_equal(modules.settings("fixture.base"), {}))
check("settings() of an unknown id is {}", vim.deep_equal(modules.settings("fixture.missing"), {}))

local function fixture_specs(list)
  return vim.tbl_filter(function(s)
    return type(s) == "table"
      and type(s.nimblevim_module) == "string"
      and vim.startswith(s.nimblevim_module, "fixture.")
  end, list)
end

use({})
check("spec() leaves out modules that are off", #fixture_specs(modules.spec()) == 0)

use({ modules = { ["fixture.off"] = true }, settings = { ["fixture.off"] = { size = "l" } } })
local specs = fixture_specs(modules.spec())
local s = specs[1]
check("spec() includes an on module's plugins", #specs == 1, vim.inspect(specs))
check(
  "spec() points at the local plugin dir",
  vim.endswith(s.dir, "/tests/fixtures/plugin") and vim.fn.isdirectory(s.dir) == 1,
  s.dir
)
check("spec() passes merged settings to plugins()", s.opts.size == "l", vim.inspect(s.opts))
check("spec() tags each spec with its module", s.nimblevim_module == "fixture.off")

use({
  modules = { ["fixture.off"] = true },
  off_after_restart = { "fixture.on", "fixture.off", "gone.module" },
})
local done = modules.finish_pending()
check(
  "finish_pending() returns the finished ids",
  vim.deep_equal(done, { "fixture.on", "fixture.off", "gone.module" }),
  vim.inspect(done)
)
check(
  "finish_pending() stores off, dropping off defaults, and clears the list",
  vim.deep_equal(state.read(), { modules = { ["fixture.on"] = false, ["gone.module"] = false } }),
  vim.inspect(state.read())
)
check("finished modules are off", not modules.is_on("fixture.on") and not modules.is_on("fixture.off"))
check("finish_pending() with nothing pending does nothing", vim.deep_equal(modules.finish_pending(), {}))
use({ off_after_restart = { "fixture.on" } })
check("finish_pending() acts once per session", vim.deep_equal(modules.finish_pending(), {}))

use({ modules = { ["fixture.base"] = true } })
check(
  "needed_by() names the on modules that need it",
  vim.deep_equal(modules.needed_by("fixture.base"), { "fixture.on" }),
  vim.inspect(modules.needed_by("fixture.base"))
)
check(
  "disable() of a module another on module needs does nothing",
  modules.disable("fixture.base") == false and state.read().off_after_restart == nil,
  vim.inspect(state.read())
)
use({ off_after_restart = { "fixture.on" } })
check("needed_by() leaves out modules off after a restart", vim.deep_equal(modules.needed_by("fixture.base"), {}))
check("needed_by() of a module nothing needs is empty", vim.deep_equal(modules.needed_by("fixture.on"), {}))

use({})
notes = {}
check("disable() of an on module marks it", modules.disable("fixture.on") == true)
check(
  "disable() only marks off_after_restart",
  vim.deep_equal(state.read(), { off_after_restart = { "fixture.on" } }),
  vim.inspect(state.read())
)
check(
  "a disabled module stays on until restart",
  modules.is_on("fixture.on") and vim.list_contains(fixtures(modules.enabled()), "fixture.on")
)
check(
  "disable() of an off module does nothing",
  modules.disable("fixture.off") == false and #state.read().off_after_restart == 1
)
check("disable() of an unknown id warns", modules.disable("fixture.missing") == false and noted("fixture.missing"))

local r = modules.enable("fixture.on")
check("enable() of a module marked off keeps it on", r.ok and r.live and r.message:find("stays on", 1, true) ~= nil)
check("enable() clears its off_after_restart mark", vim.deep_equal(state.read(), {}), vim.inspect(state.read()))
r = modules.enable("fixture.on")
check("enable() of an on module is a no-op", r.ok and r.message:find("already on", 1, true) ~= nil, r.message)
r = modules.enable("fixture.base")
check("enable() of a module without plugins is live", r.ok and r.live, vim.inspect(r))
r = modules.enable("fixture.off")
check(
  "enable() without lazy.nvim saves and asks for a restart",
  r.ok and not r.live and r.message:find("restart to finish", 1, true) ~= nil and modules.is_on("fixture.off"),
  vim.inspect(r)
)
r = modules.enable("fixture.off")
check(
  "enable() again after a failed switch-on tries again",
  r.ok and not r.live and r.message:find("restart to finish", 1, true) ~= nil,
  vim.inspect(r)
)
r = modules.enable("fixture.missing")
check("enable() of an unknown id fails", not r.ok and r.message:find("unknown module", 1, true) ~= nil)

-- finish_pending() acts once per session, so start over with a fresh loader.
package.loaded["nimblevim.modules"] = nil
modules = require("nimblevim.modules")
use({ modules = { ["fixture.off"] = true }, off_after_restart = { "fixture.off" } })
local plugins_ok, plugins = pcall(require, "nimblevim.plugins")
check("require nimblevim.plugins runs", plugins_ok, plugins)
check(
  "nimblevim.plugins finishes pending switch-offs first",
  #fixture_specs(plugins) == 0 and state.read().off_after_restart == nil
)
use({ modules = { ["fixture.off"] = true } })
package.loaded["nimblevim.plugins"] = nil
-- Specs may build new functions on each call, so two functions count as equal.
local function same(a, b)
  if type(a) == "function" and type(b) == "function" then
    return true
  elseif type(a) ~= "table" or type(b) ~= "table" then
    return a == b
  end
  for k, v in pairs(a) do
    if not same(v, b[k]) then
      return false
    end
  end
  for k in pairs(b) do
    if a[k] == nil then
      return false
    end
  end
  return true
end
plugins = require("nimblevim.plugins")
check("nimblevim.plugins starts with the theme", same(plugins[1], require("nimblevim.theme").spec()))
check("nimblevim.plugins returns spec() after it", same({ unpack(plugins, 2) }, modules.spec()))

vim.fn.delete(dir, "rf")
