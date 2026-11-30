-- Run with: nvim --headless --clean -l tests/state.lua
vim.opt.rtp:prepend(vim.fn.getcwd())

local function check(name, ok, detail)
  if not ok then
    io.stderr:write("FAIL " .. name .. (detail and (": " .. tostring(detail)) or "") .. "\n")
    os.exit(1)
  end
  io.stdout:write("ok   " .. name .. "\n")
end

local dir = vim.fn.tempname()
vim.fn.mkdir(dir, "p")
local path = dir .. "/nimble.json"
vim.g.nimblevim_state_path = path

local notes = {}
vim.notify = function(msg, level)
  notes[#notes + 1] = { msg = msg, level = level }
end

local function slurp()
  local f = io.open(path, "r")
  if not f then
    return nil
  end
  local text = f:read("*a")
  f:close()
  return text
end

local function spit(text)
  local f = assert(io.open(path, "w"))
  f:write(text)
  f:close()
end

local state = require("nimblevim.state")

check("path is overridable", state.path() == path, state.path())

vim.g.nimblevim_state_path = nil
check("default path is in the config folder", state.path() == vim.fn.stdpath("config") .. "/nimble.json", state.path())
vim.g.nimblevim_state_path = path

check("missing file reads as {}", vim.deep_equal(state.read(), {}) and #notes == 0)

spit("")
check("empty file reads as {}", vim.deep_equal(state.read(), {}) and #notes == 0)

spit("  \n")
check("blank file reads as {}", vim.deep_equal(state.read(), {}) and #notes == 0)

local bad = '{ "modules": { "lang.php": tru'
spit(bad)
check("invalid JSON reads as {}", vim.deep_equal(state.read(), {}))
check(
  "invalid JSON warns and names the file",
  #notes == 1 and notes[1].level == vim.log.levels.WARN and notes[1].msg:find(path, 1, true) ~= nil,
  vim.inspect(notes)
)
check("invalid JSON leaves the file untouched", slurp() == bad)
state.read()
state.read()
check("invalid JSON warns once per session", #notes == 1, vim.inspect(notes))
check("a change is refused while the file is invalid", state.set_module("lang.php", false, true) == false)
check("refused change leaves the file untouched", slurp() == bad)

spit('"just a string"')
notes = {}
check("non-object JSON reads as {} with a warning", vim.deep_equal(state.read(), {}) and #notes == 1)
notes = {}

local data = {
  modules = { ["tools.repl"] = true, ["ui.messages"] = false },
  settings = { ["lang.php"] = { php_version = "8.3" } },
  off_after_restart = { "git.diffview" },
}
check("write succeeds", state.write(vim.deepcopy(data)))
check("round trip", vim.deep_equal(state.read(), data), vim.inspect(state.read()))

local expected = table.concat({
  "{",
  '  "modules": {',
  '    "tools.repl": true,',
  '    "ui.messages": false',
  "  },",
  '  "off_after_restart": ["git.diffview"],',
  '  "settings": {',
  '    "lang.php": {',
  '      "php_version": "8.3"',
  "    }",
  "  }",
  "}",
  "",
}, "\n")
check("pretty-printed with sorted keys", slurp() == expected, "\n" .. slurp())

local first = slurp()
state.write(state.read())
check("rewriting is stable", slurp() == first)

local shuffled = { settings = data.settings, off_after_restart = data.off_after_restart, modules = data.modules }
state.write(vim.deepcopy(shuffled))
check("key order does not change the output", slurp() == first)

spit("")
check("set_module stores a difference", state.set_module("tools.repl", true, false))
check("difference is stored", vim.deep_equal(state.read(), { modules = { ["tools.repl"] = true } }), slurp())

state.set_module("tools.repl", false, false)
check("back to default removes the entry and the section", vim.deep_equal(state.read(), {}), slurp())
check("empty state is written as {}", slurp() == "{}\n", slurp())

state.set_module("ui.messages", false, true)
state.set_module("tools.repl", true, false)
state.set_module("ui.messages", true, true)
check("only the remaining difference is kept", vim.deep_equal(state.read(), { modules = { ["tools.repl"] = true } }))

state.set_setting("lang.php", "php_version", "8.3", "8.4")
check(
  "set_setting stores a difference",
  vim.deep_equal(state.read().settings, { ["lang.php"] = { php_version = "8.3" } }),
  slurp()
)
state.set_setting("lang.php", "php_version", "8.4", "8.4")
check("setting back to default drops the empty sections", state.read().settings == nil, slurp())
check("other sections survive", vim.deep_equal(state.read(), { modules = { ["tools.repl"] = true } }), slurp())

state.set_setting("lang.web", "servers", { "volar", "ts_ls" }, { "ts_ls" })
check("table settings round trip", vim.deep_equal(state.read().settings["lang.web"].servers, { "volar", "ts_ls" }))
state.set_setting("lang.web", "servers", { "ts_ls" }, { "ts_ls" })
check("table setting back to default is removed", state.read().settings == nil, slurp())

state.mark_off_after_restart("git.diffview")
state.mark_off_after_restart("ai.copilot")
state.mark_off_after_restart("git.diffview")
check(
  "mark is sorted and kept once",
  vim.deep_equal(state.read().off_after_restart, { "ai.copilot", "git.diffview" }),
  vim.inspect(state.read().off_after_restart)
)
state.unmark_off_after_restart("ai.copilot")
check("unmark removes the id", vim.deep_equal(state.read().off_after_restart, { "git.diffview" }))
state.unmark_off_after_restart("git.diffview")
check("unmarking the last id drops the list", state.read().off_after_restart == nil, slurp())
state.unmark_off_after_restart("not.there")
check("unmarking an unknown id is harmless", vim.deep_equal(state.read(), { modules = { ["tools.repl"] = true } }))

local nested = dir .. "/sub/dir/nimble.json"
vim.g.nimblevim_state_path = nested
state.set_module("tools.repl", true, false)
check("write creates the folder", vim.uv.fs_stat(nested) ~= nil)
vim.g.nimblevim_state_path = path

check("no warnings from valid files", #notes == 0, vim.inspect(notes))

vim.fn.delete(dir, "rf")
