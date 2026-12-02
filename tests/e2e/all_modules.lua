-- Step 4's done-criterion for every module: all_modules.json starts with all 45 off. Each one is
-- switched on from the panel with Space on its row, the modules that start off first, then the
-- rest in the panel's order. A module an earlier one already pulled in through its needs is only
-- checked. Each one: the message, its row, its plugins loaded or waiting on their events, commands
-- or keys, its keys active in the Keys tab and really mapped, and no error.
local t = require("e2e.helper")

vim.o.columns, vim.o.lines = 200, 50
vim.o.swapfile = false
vim.lsp.handlers["window/showMessageRequest"] = function()
  return vim.NIL
end
-- No AI tool, Copilot server or Claude Code is ever started; claudecode.nvim's lock file stays here.
local dir = vim.fs.joinpath(vim.fn.stdpath("cache"), "all_modules")
vim.fn.delete(dir, "rf")
vim.fn.mkdir(dir, "p")
vim.env.CLAUDE_CONFIG_DIR = dir .. "/claude"

local Config = require("lazy.core.config")
local Plugin = require("lazy.core.plugin")
local modules = require("nimblevim.modules")
local panel = require("nimblevim.panel")
local registry = require("nimblevim.keys")
local ORDER = require("nimblevim.panel.modules").order
local icons = require("nimblevim.ui.icons")
local ON, OFF = icons.get("mark.on").glyph, icons.get("mark.off").glyph
-- A module's name as its row shows it: after its file type's icon, for a language.
local function row_name(id, name)
  local icon = require("nimblevim.panel.modules").icons[id]
  return (icon and icons.get(icon).glyph .. " " or "") .. name
end

t.check("lazy.nvim has nothing left to install", t.wait_lazy(300000))
t.check("45 modules", #modules.all() == 45 and #ORDER == 45, #modules.all())
t.check("all 45 are off at start", not vim.iter(ORDER):any(modules.running))

-- Errors from vim.notify until noice takes it over (noice warns about a wrapped vim.notify), then
-- noice's own history.
local errors = {}
local notify = vim.notify
vim.notify = function(msg, level, ...)
  if level == vim.log.levels.ERROR then
    errors[#errors + 1] = tostring(msg)
  end
  return notify(msg, level, ...)
end
local function all_errors()
  local out = vim.deepcopy(errors)
  if package.loaded["noice"] then
    for _, m in ipairs(require("noice.message.manager").get({ error = true }, { history = true })) do
      out[#out + 1] = m:content()
    end
  end
  return out
end
vim.fn.writefile({ "local notes = { 1 }" }, dir .. "/notes.lua")
t.edit(dir .. "/notes.lua")
local file_win = vim.api.nvim_get_current_win()

local function open()
  if not panel.is_open() then
    vim.api.nvim_set_current_win(file_win)
    panel.open("modules")
  elseif panel.info().tab ~= "modules" then
    t.keys("1")
  end
  panel.filter("")
end
local function row_of(name)
  for i, line in ipairs(panel.lines()) do
    local rest = line:match("^  " .. ON .. " (.*)$") or line:match("^  " .. OFF .. " (.*)$")
    rest = rest and rest:gsub("^[\192-\255][\128-\191]* ", "")
    if rest and (rest == name or vim.startswith(rest, name .. "  ")) then
      return i, line
    end
  end
end

-- The lazy.nvim plugins a module's specs name, and those it tags (a fragment of a shared plugin).
local function plugins_of(mod)
  local out, names = {}, {}
  local ok, specs = pcall(mod.plugins or function()
    return {}
  end, modules.settings(mod.id))
  for _, s in ipairs(ok and specs or {}) do
    local src = type(s) == "string" and s or s[1]
    if type(src) == "string" then
      names[vim.fn.fnamemodify(src, ":t")] = true
    end
  end
  for name, p in pairs(Config.plugins) do
    local tagged = names[name] or p.nimblevim_module == mod.id
    for _, fid in ipairs(p._.frags or {}) do
      local frag = Config.spec.meta.fragments:get(fid)
      tagged = tagged or (frag and frag.spec.nimblevim_module == mod.id)
    end
    if tagged then
      out[name] = p
    end
  end
  local missing = {}
  for name in pairs(names) do
    if not out[name] then
      missing[#missing + 1] = name
    end
  end
  return out, missing
end

-- Events that fire once, at startup: a plugin switched on later that waits on one never loads.
local PAST = { VeryLazy = true, ["User VeryLazy"] = true, VimEnter = true, UIEnter = true }

local function armed(p)
  if p._.loaded then
    return "loaded"
  end
  for id in pairs((p._.handlers or {}).event or {}) do
    if PAST[id] then
      return nil
    end
  end
  for kind, values in pairs(p._.handlers or {}) do
    if next(values) then
      return "waiting on its " .. kind
    end
  end
  -- Loaded by lazy.nvim when a key first requires its Lua module. Its handlers must have been set up,
  -- and it has no event, command, file type or key of its own that should have armed one.
  if p.lazy == true and p._.handlers then
    for _, kind in ipairs({ "event", "cmd", "ft", "keys" }) do
      if #Plugin.values(p, kind, true) > 0 then
        return nil
      end
    end
    return "loading on first require"
  end
end

-- What a module switched on live must show at once, beyond its plugins and keys.
local function cmd(name)
  return function()
    return vim.fn.exists(":" .. name) == 2
  end
end
local WORKS = {
  ["editor.finder"] = cmd("Telescope"),
  ["editor.tree"] = cmd("Neotree"),
  ["editor.lsp"] = cmd("Mason"),
  ["editor.format"] = cmd("ConformInfo"),
  ["editor.editing"] = cmd("Rename"),
  ["editor.session"] = cmd("NimbleSession"),
  ["editor.terminal"] = function()
    return vim.fn.maparg("<leader>/", "n") ~= ""
  end,
  ["editor.outline"] = cmd("Outline"),
  ["editor.buffers"] = function()
    return require("nimblevim.ui.bar").show.tabs and t.bar().text:find("   1  ", 1, true) ~= nil
  end,
  ["git.fugitive"] = cmd("Git"),
  ["git.diffview"] = cmd("DiffviewOpen"),
  ["ui.statusline"] = function()
    return require("nimblevim.ui.bar").show.status and t.bar().text:find("NORMAL", 1, true) ~= nil
  end,
  ["ui.dashboard"] = cmd("NimbleStart"),
  ["ui.messages"] = function()
    return package.loaded["noice"] ~= nil and cmd("Noice")()
  end,
  ["ui.breadcrumbs"] = function()
    return vim.wo[file_win].winbar ~= ""
  end,
  ["ui.scrollbar"] = cmd("ScrollbarShow"),
  ["ui.colorizer"] = cmd("ColorizerToggle"),
  ["tools.repl"] = cmd("IronRepl"),
  ["tools.test"] = cmd("Neotest"),
  ["tools.diagnostics-list"] = cmd("Trouble"),
  ["tools.markdown-render"] = cmd("RenderMarkdown"),
  ["ai.sidekick"] = cmd("Sidekick"),
  ["ai.copilot"] = cmd("Copilot"),
  ["ai.claudecode"] = cmd("ClaudeCode"),
}

local function keys_tab(mod)
  t.keys("2")
  local lines = panel.lines()
  local head
  for i, line in ipairs(lines) do
    local title = line:match("^  [\192-\255][\128-\191]* (.*)$")
    if title and (vim.startswith(title, mod.name:upper() .. "  ") or title == mod.name:upper()) then
      head = i
      break
    end
  end
  local body = {}
  for i = (head or #lines) + 1, #lines do
    if lines[i] == "" then
      break
    end
    body[#body + 1] = lines[i]
  end
  t.keys("1")
  return head and lines[head], body
end

local first, rest = {}, {}
for _, id in ipairs(ORDER) do
  table.insert(modules.get(id).default and rest or first, id)
end
local pulled = {}

for _, id in ipairs(vim.list_extend(first, rest)) do
  local mod = modules.get(id)
  local name = mod.name
  open()
  local i, line = row_of(name)
  t.check(name .. ": its row is shown", i ~= nil, vim.inspect(panel.lines()))
  vim.v.errmsg = ""
  if modules.running(id) then
    pulled[#pulled + 1] = id
    t.check(
      name .. " was pulled in by an earlier module's needs",
      line:match("^  " .. ON .. " " .. vim.pesc(row_name(id, name)) .. "[%d keys]*$")
        and require("nimblevim.panel.restart").module_state(id) == "on, live",
      line
    )
  else
    t.check(name .. " reads off", line:match("^  " .. OFF .. " .*%soff$") ~= nil, line)
    vim.api.nvim_win_set_cursor(panel.info().win, { i, 0 })
    t.keys(" ")
    local closed = not panel.is_open()
    t.check(name .. ": the panel stays open", not closed)
    local msg = panel.info().message or ""
    t.check(name .. ": the message", msg == name .. " is on", msg)
    t.check(name .. " is saved as on", modules.is_on(id))
  end
  t.check(name .. " is running", modules.running(id))
  _, line = row_of(name)
  t.check(
    name .. ": its row reads on, live",
    line
      and line:match("^  " .. ON .. " " .. vim.pesc(row_name(id, name)) .. "[%d keys]*$")
      and require("nimblevim.panel.restart").module_state(id) == "on, live",
    line or vim.inspect(panel.lines())
  )

  local plugins, missing = plugins_of(mod)
  t.check(name .. ": lazy.nvim knows every plugin it names", #missing == 0, table.concat(missing, ", "))
  for pname, p in pairs(plugins) do
    t.check(("%s: %s is installed"):format(name, pname), p._.installed)
    t.check(("%s: %s is %s"):format(name, pname, armed(p) or "neither loaded nor armed"), armed(p) ~= nil)
  end
  if WORKS[id] then
    t.check(name .. " works now", t.wait(5000, WORKS[id]))
  end

  local declared = registry.list(id)
  t.check(name .. ": its keys are all in the registry", #declared >= #(mod.keys or {}), #declared)
  local active = vim.tbl_filter(function(r)
    return r.owner == id
  end, (require("nimblevim.panel.keys").rows()))
  for _, r in ipairs(active) do
    t.check(("%s: %s is active in the Keys tab"):format(name, r.label), r.active, r.status)
  end
  if #active > 0 then
    local head, body = keys_tab(mod)
    t.check(name .. ": the Keys tab lists it as on, live", head and head:match("on, live$") ~= nil, head)
    for _, r in ipairs(active) do
      local shown = vim.iter(body):any(function(l)
        return vim.startswith(l, "    " .. r.label .. " ")
      end)
      t.check(("%s: the Keys tab shows %s"):format(name, r.label), shown, vim.inspect(body))
    end
  end
  for _, k in ipairs(declared) do
    if k.set then
      -- From the file's window: the panel's own buffer keys hide the global ones.
      local map = vim.api.nvim_win_call(file_win, function()
        return vim.fn.maparg(k.lhs, k.mode, false, true)
      end)
      t.check(("%s: %s %s is mapped"):format(name, k.mode, k.lhs), map.desc == k.desc, map.desc or "unmapped")
    else
      t.check(("%s: %s %s is Neovim's own"):format(name, k.mode, k.lhs), k.builtin)
    end
  end
  t.check(name .. ": no Vim error", vim.v.errmsg == "", vim.v.errmsg)
  t.check(name .. ": no error message", #all_errors() == 0, table.concat(all_errors(), "\n"))
end

t.check("all 45 run", vim.iter(ORDER):all(modules.running))
t.check(
  "none waits for a restart",
  #require("nimblevim.panel.restart").pending() == 0,
  vim.inspect(require("nimblevim.panel.restart").pending())
)
t.check("no plugin is left to install", t.wait_lazy(120000))
local log = io.open(t.root .. "/logs/all_modules.pulled", "w")
if log then
  log:write(table.concat(pulled, "\n") .. "\n")
  log:close()
end
panel.close()
