-- Run with: make test
-- The health checks and the Health tab without lazy.nvim or Mason: fixture modules, fake git clones
-- with set dates, a fake lazy.nvim and a fake Mason registry, and a nimble.json in a temp folder.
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
  '  id = "fixture.tooled",',
  '  name = "With tools",',
  '  group = "Fixture",',
  "  default = true,",
  '  tools = { "goodtool", "badtool" },',
  "  keys = {",
  [[    { "n", "<leader>yq", "<cmd>echo 'q'<cr>", desc = "Short key" },]],
  [[    { "n", "<leader>yqq", "<cmd>echo 'qq'<cr>", desc = "Long key" },]],
  "  },",
  "}",
}, dir .. "/lua/nimblevim/modules/fixture/tooled.lua")
vim.fn.writefile({
  'return { id = "fixture.offtools", name = "Off with tools", group = "Fixture", default = false, tools = { "offtool" } }',
}, dir .. "/lua/nimblevim/modules/fixture/offtools.lua")
vim.opt.rtp:prepend(dir)
vim.g.nimblevim_state_path = dir .. "/nimble.json"
vim.env.MASON = dir .. "/mason"
vim.fn.mkdir(dir .. "/mason/packages/goodtool", "p")
vim.o.swapfile = false
vim.o.columns, vim.o.lines = 160, 45

local notes = {}
vim.notify = function(msg)
  notes[#notes + 1] = msg
end

local state = require("nimblevim.state")
-- fixture.base saved as off, but fixture.on (on by default) needs it.
state.write({ modules = { ["fixture.base"] = false } })

require("nimblevim").setup({})
local keys = require("nimblevim.keys")
keys.declare("user", { { "n", ",v", "<cmd>echo 'mine'<cr>", desc = "My ,v" } })
local health = require("nimblevim.health")

local function find(rows, id)
  for _, r in ipairs(rows) do
    if r.id == id then
      return r
    end
  end
end

-- Tools. The real modules are on the runtimepath too; an off fixture module stands in for the installer.

health.installer = "fixture.off"
local rows = health.tools()
local good, bad = find(rows, "tool:goodtool"), find(rows, "tool:badtool")
check("a running module's tools are listed", good and bad, vim.inspect(rows))
check("a tool in Mason's folder is installed", good.status == "installed" and good.level == "ok", vim.inspect(good))
check("a tool not there is missing", bad.status == "missing" and bad.level == "warn", vim.inspect(bad))
check("the row names the module that wants it", bad.text == "With tools", bad.text)
check(
  "without the installer module it says what to switch on",
  bad.todo:find("switch on Off by default", 1, true) and not bad.installable,
  bad.todo
)
check("an off module's tools are not listed", not find(rows, "tool:offtool"))

vim.fn.mkdir(dir .. "/mason/bin", "p")
vim.fn.writefile({ "#!/bin/sh", "echo 'version GLIBC_2.39 not found' >&2", "exit 1" }, dir .. "/mason/bin/goodtool")
vim.fn.setfperm(dir .. "/mason/bin/goodtool", "rwxr-xr-x")
local runs = health.runs
health.runs = { goodtool = { "goodtool", "--version" } }
good = find(health.tools(), "tool:goodtool")
check(
  "an installed tool that does not run is an error, with what it printed",
  good.status == "does not run" and good.level == "error" and good.todo:find("GLIBC_2.39", 1, true),
  vim.inspect(good)
)
health.runs = runs

-- Programs, declared as data.

health.programs = {
  { name = "git", why = "downloads plugins", by = { "core" } },
  { name = "nimble-no-such-program", install = "the thing", why = "does things", by = { "fixture.tooled" } },
  {
    name = "nimble-optional",
    any = { "nimble-optional-a", "nimble-optional-b" },
    optional = true,
    why = "helps",
    by = { "fixture.tooled" },
  },
  { name = "nimble-off", why = "is for an off module", by = { "fixture.off" } },
}
rows = health.programs_check()
local git = find(rows, "program:git")
check("git is found on PATH", git and git.status == "found" and git.path ~= nil, vim.inspect(git))
local missing = find(rows, "program:nimble-no-such-program")
check(
  "a missing program says what to install",
  missing and missing.status == "missing" and missing.level == "warn" and missing.todo == "install the thing",
  vim.inspect(missing)
)
check("and which module wants it", missing.text == "does things (With tools)", missing.text)
check(
  "and what for and by which modules, as fields",
  missing.why == "does things" and vim.deep_equal(missing.by, { "fixture.tooled" }),
  vim.inspect(missing)
)
local optional = find(rows, "program:nimble-optional")
check("a missing optional program is only a note", optional.level == "info" and optional.todo:find("optional", 1, true))
check("programs of off modules are not checked", not find(rows, "program:nimble-off"))
health.programs = {
  { name = "git", why = "downloads plugins", by = { "core" } },
  { name = "nimble-no-such-program", why = "does things", by = { "fixture.tooled" } },
  { name = "nimble-optional", optional = true, why = "helps", by = { "fixture.tooled" } },
}

-- Nimble Vim itself.

rows = health.nimble()
local nvim = find(rows, "nimble:nvim")
check("this Neovim is new enough", nvim.level == "ok" and nvim.name:match("^Neovim %d+%.%d+%.%d+$"), vim.inspect(nvim))
health.min_nvim = "99.0.0"
nvim = health.version_check()
check("an old Neovim is an error", nvim.level == "error" and nvim.todo:find("99.0.0", 1, true), vim.inspect(nvim))
health.min_nvim = "0.11.0"
local font = find(rows, "nimble:font")
check(
  "the Nerd Font: a note to check, not a pass or a fail",
  font and font.level == "info" and font.name == "Nerd Font" and font.todo:find("leaf", 1, true),
  vim.inspect(font)
)
check("nimble.json reads", find(rows, "nimble:json").level == "ok")
local skipped = find(rows, "nimble:skipped:fixture.broken")
check("a module file that errors is listed", skipped and skipped.level == "error", vim.inspect(rows))
check("with its error", skipped.text:find("broken on purpose", 1, true), skipped.text)
check("a module with a bad shape is listed", find(rows, "nimble:skipped:fixture.bad-shape"))
check("init.lua is not a module", not find(rows, "nimble:skipped:fixture.init"))
local kept = find(rows, "nimble:needed:fixture.base")
check(
  "a module saved as off but needed is listed",
  kept and kept.text:find("needed by On by default", 1, true),
  vim.inspect(kept)
)

local clashes = vim.tbl_filter(function(r)
  return r.id:match("^nimble:clash:")
end, rows)
local yours, prefix
for _, r in ipairs(clashes) do
  if r.status == "yours" then
    yours = r
  elseif r.text:find("waits", 1, true) then
    prefix = r
  end
end
check(
  "your key over a Nimble key is listed, as yours",
  yours and yours.name == ",v (normal)" and yours.level == "info",
  vim.inspect(clashes)
)
check("it names the key it replaces", yours.text == "your key replaces the Nimble Vim key", yours.text)
check(
  "a key that waits for a longer one is a clash",
  prefix
    and prefix.name == "space yq (normal)"
    and prefix.text == "The With tools key waits for more keys: space yqq (With tools) starts with it",
  vim.inspect(clashes)
)
check("keys of off modules are left out", not vim.iter(clashes):any(function(r)
  return r.text:find("Off by default", 1, true) ~= nil
end))

local good_json = vim.fn.readfile(state.path())
vim.fn.writefile({ "{ bad json" }, state.path())
rows = health.config_check()
check("a bad nimble.json is an error", rows[1].level == "error" and rows[1].status == "unreadable", vim.inspect(rows))
check("that says it is not valid JSON", rows[1].text:find("not valid JSON", 1, true), rows[1].text)
check("and what to do", rows[1].todo:find("fix or delete it", 1, true))
vim.fn.writefile({ "[1, 2]" }, state.path())
check("a JSON list is not read either", health.config_check()[1].text == "not a JSON object")
vim.fn.writefile({ '{ "modules": { "fixture.gone": true } }' }, state.path())
rows = health.config_check()
check("an unknown module in nimble.json is listed", find(rows, "nimble:unknown:fixture.gone"), vim.inspect(rows))
vim.fn.writefile(good_json, state.path())

-- Plugins gone quiet: fake clones with set dates, read offline.

local now = os.time()
local year = 365 * 24 * 3600
local function git(cwd, args, time)
  local cmd = { "git", "-c", "user.name=t", "-c", "user.email=t@t", "-c", "commit.gpgsign=false" }
  vim.list_extend(cmd, args)
  local env = time and { GIT_AUTHOR_DATE = "@" .. time .. " +0000", GIT_COMMITTER_DATE = "@" .. time .. " +0000" }
  local res = vim.system(cmd, { cwd = cwd, env = env, text = true }):wait()
  assert(res.code == 0, table.concat(cmd, " ") .. ": " .. (res.stderr or ""))
  return vim.trim(res.stdout or "")
end
local function clone(name, time)
  local path = dir .. "/lazy/" .. name
  vim.fn.mkdir(path, "p")
  git(path, { "init", "-q" })
  git(path, { "commit", "-q", "--allow-empty", "-m", "one" }, time)
  return path
end
local old = clone("old.nvim", now - 2 * year)
local dep = clone("dep.nvim", now - 2 * year - 100)
local fresh = clone("fresh.nvim", now - 30 * 24 * 3600)
-- HEAD pinned to an old commit, while upstream moved on: not quiet.
local pinned = clone("pinned.nvim", now - 3 * year)
local head = git(pinned, { "rev-parse", "HEAD" })
git(pinned, { "commit", "-q", "--allow-empty", "-m", "two" }, now - 10 * 24 * 3600)
git(pinned, { "update-ref", "refs/remotes/origin/main", "HEAD" })
git(pinned, { "symbolic-ref", "refs/remotes/origin/HEAD", "refs/remotes/origin/main" })
git(pinned, { "checkout", "-q", head })

local function plugin(name, path, extra)
  return vim.tbl_extend(
    "force",
    { name = name, dir = path, url = "https://example.invalid/" .. name, _ = { installed = true } },
    extra or {}
  )
end
local Config = {
  plugins = {
    ["old.nvim"] = plugin("old.nvim", old),
    ["dep.nvim"] = plugin("dep.nvim", dep),
    ["fresh.nvim"] = plugin("fresh.nvim", fresh, { nimblevim_module = "fixture.tooled" }),
    ["pinned.nvim"] = plugin("pinned.nvim", pinned),
    ["local.nvim"] = plugin("local.nvim", root, { _ = { installed = true, is_local = true } }),
  },
  spec = {
    meta = {
      fragments = {
        fragments = {
          [1] = { id = 1, name = "old.nvim", spec = { "me/old.nvim", nimblevim_module = "fixture.on" } },
          [2] = { id = 2, pid = 1, name = "dep.nvim", spec = { "me/dep.nvim" } },
        },
      },
    },
  },
}
package.loaded["lazy.core.config"] = Config
local manage_calls = 0
local finish
package.loaded["lazy.manage"] = {
  check = function(opts)
    manage_calls = manage_calls + 1
    check("the update check does not open lazy's window", opts.show == false)
    return {
      wait = function(_, cb)
        finish = cb
      end,
    }
  end,
}
package.loaded["lazy.core.plugin"] = {
  has_errors = function(p)
    return p.name == "pinned.nvim"
  end,
}

local plugins = health.plugins()
local names = vim.tbl_map(function(p)
  return p.name
end, plugins)
check(
  "installed clones are listed, local plugins are not",
  vim.deep_equal(names, { "dep.nvim", "fresh.nvim", "old.nvim", "pinned.nvim" }),
  vim.inspect(names)
)
local by = {}
for _, p in ipairs(plugins) do
  by[p.name] = p
end
check("a plugin's module comes from its spec", vim.deep_equal(by["old.nvim"].modules, { "fixture.on" }))
check("a dependency gets its parent's module", vim.deep_equal(by["dep.nvim"].modules, { "fixture.on" }))
check("or from the plugin itself", vim.deep_equal(by["fresh.nvim"].modules, { "fixture.tooled" }))

health.scan(plugins)
check("the scan runs in the background", health.scanning())
check(
  "the scan finishes",
  vim.wait(10000, function()
    return not health.scanning()
  end, 20)
)
local quiet = health.quiet(plugins)
local qnames = vim.tbl_map(function(r)
  return r.name
end, quiet)
check(
  "clones over a year old are quiet, oldest first",
  vim.deep_equal(qnames, { "dep.nvim", "old.nvim" }),
  vim.inspect(qnames)
)
check("with the date", quiet[2].status == os.date("%Y-%m-%d", now - 2 * year), quiet[2].status)
check("and the module that brings it in", quiet[2].text == "On by default", quiet[2].text)
check("the upstream branch counts, not the pinned HEAD", not vim.list_contains(qnames, "pinned.nvim"))
check("nothing has touched the network", manage_calls == 0)

-- Updates: never on open, only when asked.

rows = health.updates()
check(
  "updates start as not checked",
  rows[1].status == "not checked" and rows[1].todo:find("u checks now", 1, true),
  vim.inspect(rows)
)
check("checking starts", health.check_updates() and manage_calls == 1)
check("checking twice is refused", not health.check_updates())
check("the row says checking", health.updates()[1].status == "checking")
Config.plugins["old.nvim"]._.updates = { from = {}, to = {} }
finish()
rows = health.updates()
check("then the count", rows[1].status == "1 update" and rows[1].todo:find("U updates all", 1, true), vim.inspect(rows))
check("plugins that could not be fetched are counted", find(rows, "updates:errors").name == "1 plugin")
check("each plugin with updates is listed", find(rows, "update:old.nvim"))

-- The Health tab.

local panel = require("nimblevim.panel")
local icons = require("nimblevim.ui.icons")
-- The tab's lines with the icons that carry meaning as plain marks, the others left out.
local MARKS = {
  ["chevron.closed"] = "▸",
  ["chevron.open"] = "▾",
  ["mark.present"] = "●",
  ["mark.absent"] = "○",
  ["diagnostic.warning"] = "!",
}
local function plain(line)
  for name, m in pairs(MARKS) do
    line = line:gsub(vim.pesc(icons.get(name).glyph), m)
  end
  return (line:gsub("[\238\239\243][\128-\191]+ ", ""))
end
local function lines()
  return vim.tbl_map(plain, panel.lines())
end
local function details_lines()
  return vim.tbl_map(plain, panel.details())
end
local function line_of(pattern)
  for i, line in ipairs(lines()) do
    if line:find(pattern) then
      return i, line
    end
  end
end
local function footer()
  return panel.footer()
end
local function details_at(pattern)
  vim.api.nvim_win_set_cursor(panel.info().win, { (line_of(pattern)), 0 })
  vim.api.nvim_exec_autocmds("CursorMoved", { buffer = panel.info().buf })
  return table.concat(details_lines(), "\n")
end

panel.open("health")
check("the Health tab opens", panel.info().tab == "health")
local function text()
  return table.concat(lines(), "\n")
end
local look_at, look_line = line_of("^  NEEDS A LOOK  %d+$")
check("what needs a look comes first", look_at == 1, text())
check("then what is all good", line_of("^  ALL GOOD$"), text())
check("then what is worth knowing", line_of("^  WORTH KNOWING$"), text())
local n = tonumber(look_line:match("(%d+)$"))
check(
  "the header counts what needs a look",
  panel.header():match("(%d+) things? to look at$") == tostring(n),
  panel.header()
)
local look_rows = 0
for i = 2, #lines() do
  if lines()[i] == "" then
    break
  end
  look_rows = look_rows + 1
end
check("as many rows as the heading says", look_rows == n, text())
local _, l = line_of("badtool")
check("a tool that needs a look: a blank lead, name, status", l and l:match("^    badtool%s+! missing$") ~= nil, l)
-- The status icons, from ui/icons.lua in their own colours.
local function groups_at(row, col)
  local out = {}
  local buf = panel.info().buf
  for _, m in ipairs(vim.api.nvim_buf_get_extmarks(buf, -1, { row - 1, 0 }, { row - 1, -1 }, { details = true })) do
    if m[3] <= col and col < (m[4].end_col or m[3]) and m[4].hl_group then
      out[#out + 1] = m[4].hl_group
    end
  end
  return out
end
local function icon_groups(pattern, name)
  local i = line_of(pattern)
  local raw = i and panel.lines()[i]
  local at = raw and raw:find(icons.get(name).glyph, 1, true)
  return at and groups_at(i, at - 1) or {}
end
local warning = icons.get("diagnostic.warning")
check(
  "a missing tool's status has the warning icon, in its colour",
  vim.list_contains(icon_groups("badtool", "diagnostic.warning"), warning.hl),
  vim.inspect(icon_groups("badtool", "diagnostic.warning"))
)
check(
  "a heading's icon is muted",
  vim.list_contains(icon_groups("NEEDS A LOOK", "heading.look_at"), "NimbleIconMuted"),
  vim.inspect(icon_groups("NEEDS A LOOK", "heading.look_at"))
)
check(
  "a closed section has the muted chevron",
  vim.list_contains(icon_groups("▸ Tools", "chevron.closed"), icons.get("chevron.closed").hl),
  vim.inspect(icon_groups("▸ Tools", "chevron.closed"))
)
check(
  "and the all good icon at the right",
  vim.list_contains(icon_groups("▸ Tools", "diagnostic.ok"), icons.get("diagnostic.ok").hl),
  vim.inspect(icon_groups("▸ Tools", "diagnostic.ok"))
)
local d = details_at("badtool")
check(
  "its details: what it is, used by, what to do",
  d:find("A tool Mason installs", 1, true)
    and d:find("Used by       With tools", 1, true)
    and d:find("What to do    switch on Off by default", 1, true),
  d
)
check("its status beside the name", d:match("^badtool%s+! missing\n") ~= nil, d)
_, l = line_of("nimble%-no%-such%-program")
check("a program row", l and l:match("^    nimble%-no%-such%-program%s+! missing$") ~= nil, l)
d = details_at("nimble%-no%-such%-program")
check(
  "its details: what for, used by, what to do",
  d:find("A program on your PATH", 1, true)
    and d:find("What for      does things", 1, true)
    and d:find("Used by       With tools", 1, true)
    and d:find("install nimble-no-such-program", 1, true),
  d
)
check("updates not checked need a look", line_of("^    1 plugin%s+! not checked$"), text())
check("the update count is shown", line_of("^    Plugin updates%s+! 1 update$"), text())

-- Categories: closed at first, enter opens and closes them.
check("all good tools are one closed row", line_of("^  ▸ Tools%s+1 installed$") and not line_of("goodtool"), text())
check("programs found", line_of("^  ▸ Programs on your PATH%s+1 found$"), text())
check("Nimble Vim's checks", line_of("^  ▸ Nimble Vim%s+%d+ checks ok$"), text())
check("optional programs are worth knowing", line_of("^  ▸ Optional programs%s+1 missing$"), text())
d = details_at("^  ▸ Tools")
check("a category's details list its rows", d:find("^Tools%s+1 installed\n") and d:find("● goodtool", 1, true), d)
check("enter opens or closes it", footer():find("enter open/close a section", 1, true), footer())
panel.press("<CR>")
check("enter opens it", line_of("^  ▾ Tools%s+1 installed$") and line_of("^      ● goodtool$"), text())
d = details_at("goodtool")
check("a row inside shows its own details", d:find("^goodtool%s+● installed\n"), d)
check("on it too, enter closes the section", footer():find("enter open/close a section", 1, true), footer())
panel.press("<CR>")
check(
  "enter on a row inside closes it, the cursor back on the category",
  not line_of("goodtool") and panel.lines()[vim.api.nvim_win_get_cursor(panel.info().win)[1]]:find("Tools", 1, true),
  text()
)
details_at("^    badtool")
check("no enter on a row that needs a look", not footer():find("enter", 1, true), footer())
local before = text()
panel.press("<CR>")
check("and enter does nothing there", text() == before, text())
vim.api.nvim_win_set_cursor(panel.info().win, { (line_of("^  ▸ Optional programs")), 0 })
panel.press("<CR>")
check("a missing optional program shows a ring", line_of("^      ○ nimble%-optional%s+missing$"), text())
check(
  "the tab fills in once the history is read",
  vim.wait(5000, function()
    return line_of("^  ▸ Plugins gone quiet%s+! %d+ of 4, %d+ due for replacement$") ~= nil
  end, 20),
  text()
)
vim.api.nvim_win_set_cursor(panel.info().win, { (line_of("^  ▸ Plugins gone quiet")), 0 })
panel.press("<CR>")
check("a quiet plugin, with its date", line_of("^      ! old%.nvim%s+%d%d%d%d%-%d%d%-%d%d$"), text())
d = details_at("old%.nvim")
check(
  "its details: last commit, used by, what to do",
  d:find("Last commit", 1, true) and d:find("What to do    replace it before version 1", 1, true),
  d
)
check("quiet plugins are not counted as needing a look", panel.header():match("(%d+) things?") == tostring(n))

-- Narrow: enter opens the details under a row.
vim.o.columns = 100
vim.api.nvim_exec_autocmds("VimResized", {})
check("the panel is narrow", panel.info().narrow)
vim.api.nvim_win_set_cursor(panel.info().win, { (line_of("^    badtool")), 0 })
vim.api.nvim_exec_autocmds("CursorMoved", { buffer = panel.info().buf })
check("narrow, enter opens the details", footer():find("enter open/close", 1, true), footer())
panel.press("<CR>")
check("under the row", table.concat(panel.details(), "\n"):find("A tool Mason installs", 1, true), text())
panel.press("<CR>")
check("and closes them", #panel.details() == 0, text())
vim.o.columns = 160
vim.api.nvim_exec_autocmds("VimResized", {})

local f = footer()
check("footer offers u and U", f:find("u check updates", 1, true) and f:find("U update all", 1, true), f)
check("footer offers r", f:find("r check again", 1, true), f)
check("no i while no tool can be installed here", not f:find("i install", 1, true), f)
check("nothing touched the network on open", manage_calls == 1)

vim.api.nvim_win_set_cursor(panel.info().win, { (line_of("^    Plugin updates")), 0 })
panel.press("i")
check(
  "i off a tool row says where to put the cursor",
  panel.info().message:find("missing tool", 1, true),
  panel.info().message
)
local row = line_of("badtool")
vim.api.nvim_win_set_cursor(panel.info().win, { row, 0 })
panel.press("i")
check(
  "i without the installer says what to switch on",
  panel.info().level == "warn" and panel.info().message:find("is off", 1, true),
  panel.info().message
)

-- With an installer module and a fake Mason: i installs, the row follows.
health.installer = "fixture.tooled"
local handlers, pkgs, installed = {}, {}, { goodtool = true }
local function pkg_for(name)
  pkgs[name] = pkgs[name]
    or {
      name = name,
      installing = false,
      is_installed = function()
        return installed[name] == true
      end,
      is_installing = function(self)
        return self.installing
      end,
      install = function(self, _, cb)
        self.installing = true
        self.cb = cb
        for h in pairs(handlers["package:install:handle"] or {}) do
          h(self)
        end
      end,
    }
  return pkgs[name]
end
local function emit(event, ...)
  for h in pairs(handlers[event] or {}) do
    h(...)
  end
end
package.loaded["mason-registry"] = {
  on = function(_, event, h)
    handlers[event] = handlers[event] or {}
    handlers[event][h] = true
  end,
  get_package = pkg_for,
  is_installed = function(name)
    return installed[name] == true
  end,
  refresh = function(cb)
    cb()
  end,
}
panel.press("r")
check("r says it checked again", panel.footer():find("^Checked again"), panel.footer())
panel.press("j")
panel.press("k")
check("i shows in the footer once a tool can be installed", footer():find("i install", 1, true), footer())
row = line_of("badtool")
vim.api.nvim_win_set_cursor(panel.info().win, { row, 0 })
panel.press("i")
check(
  "i starts Mason",
  vim.wait(1000, function()
    return pkgs.badtool and pkgs.badtool.installing
  end, 20),
  panel.info().message
)
check("and says so", panel.info().message == "Installing badtool with Mason…", panel.info().message)
check(
  "the row reads installing",
  vim.wait(1000, function()
    return line_of("^    badtool .*installing$") ~= nil
  end, 20),
  table.concat(lines(), "\n")
)
pkgs.badtool.installing = false
pkgs.badtool.cb(false, "boom")
emit("package:install:failed", pkgs.badtool, "boom")
check(
  "a failed install reads failed, and how to try again",
  vim.wait(1000, function()
    local _, x = line_of("badtool")
    return x and x:match("^    badtool%s+! failed$") ~= nil
  end, 20),
  table.concat(lines(), "\n")
)
vim.api.nvim_win_set_cursor(panel.info().win, { (line_of("badtool")), 0 })
vim.api.nvim_exec_autocmds("CursorMoved", { buffer = panel.info().buf })
check(
  "its details say how to try again",
  table.concat(panel.details(), "\n"):find("install failed: i tries again", 1, true),
  table.concat(panel.details(), "\n")
)
check(
  "and the message says so",
  vim.wait(1000, function()
    return panel.info().message == "Mason could not install badtool: :MasonLog says why"
  end, 20),
  panel.info().message
)
installed.badtool = true
emit("package:install:success", pkgs.badtool)
check(
  "a later success is all good",
  vim.wait(1000, function()
    return line_of("^  ▸ Tools%s+2 installed$") ~= nil and not line_of("^    badtool")
  end, 20),
  table.concat(lines(), "\n")
)

panel.filter("old.nvim")
check(
  "the filter finds a quiet plugin",
  line_of("old%.nvim") and line_of("^  ▾ Plugins gone quiet") and not line_of("Tools"),
  table.concat(lines(), "\n")
)
panel.filter("")

panel.press("u")
check("u after a finished check checks again", manage_calls == 2, manage_calls)
finish()
check(
  "the tab says when the check is done",
  vim.wait(1000, function()
    return panel.info().message == "1 plugin can be updated"
  end, 20),
  panel.info().message
)
panel.press("U")
check(
  "U without :Lazy says lazy.nvim is not loaded",
  panel.is_open() and panel.info().message == "lazy.nvim is not loaded"
)
panel.close()

-- Every module off: the tab still works.
local all_off = {}
for _, mod in ipairs(require("nimblevim.modules").all()) do
  all_off[mod.id] = false
end
state.write({ modules = all_off })
panel.open("health")
check(
  "with every module off the tab still shows",
  line_of("^    Tools%s+no running module installs tools$") ~= nil,
  table.concat(lines(), "\n")
)
panel.close()
state.write({ modules = { ["fixture.base"] = false } })

-- :checkhealth nimblevim reports the same checks.
vim.cmd("silent checkhealth nimblevim")
local report = table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), "\n")
for _, want in ipairs({
  "Nimble Vim",
  "Tools",
  "Programs on your PATH",
  "Plugin updates",
  "Gone quiet",
  "old.nvim",
  "nimble-no-such-program: missing",
  "fixture.broken: skipped",
}) do
  check(":checkhealth shows " .. want, report:find(want, 1, true), report)
end
check(":checkhealth has warnings and errors", report:find("WARNING", 1, true) and report:find("ERROR", 1, true))
if vim.env.NIMBLE_SHOW_HEALTH then
  io.stdout:write(report .. "\n")
end
