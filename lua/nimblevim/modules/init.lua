-- The module loader: finds modules/<group>/<name>.lua and builds the plugin list from nimble.json.
local state = require("nimblevim.state")

local M = {}

local cache ---@type table[]?
local by_id = {}
local skipped = {} -- { id, path, why } for each module file that did not load
local warned = {}

local function warn(msg)
  if not warned[msg] then
    warned[msg] = true
    vim.notify("Nimble Vim: " .. msg, vim.log.levels.WARN)
  end
end

-- The runtimepath first, then this folder, which lazy.nvim has not put on the runtimepath while it imports specs.
local function files()
  local own = vim.fs.dirname(debug.getinfo(1, "S").source:sub(2))
  local found, seen = {}, {}
  local paths = vim.api.nvim_get_runtime_file("lua/nimblevim/modules/*/*.lua", true)
  vim.list_extend(paths, vim.fn.glob(own .. "/*/*.lua", true, true))
  for _, path in ipairs(paths) do
    local real = vim.uv.fs_realpath(path) or path
    if not seen[real] then
      seen[real] = true
      found[#found + 1] = path
    end
  end
  return found
end

local function list_of(t, kind)
  return type(t) == "table" and vim.islist(t) and vim.iter(t):all(function(v)
    return type(v) == kind
  end)
end

local function problem(mod, id)
  if type(mod) ~= "table" then
    return "returned " .. type(mod) .. ", not a table"
  elseif mod.id ~= id then
    return ("id is %s, expected %q"):format(vim.inspect(mod.id), id)
  elseif type(mod.name) ~= "string" then
    return "name must be a string"
  elseif type(mod.group) ~= "string" then
    return "group must be a string"
  elseif type(mod.default) ~= "boolean" then
    return "default must be true or false"
  elseif mod.needs ~= nil and not list_of(mod.needs, "string") then
    return "needs must be a list of module ids"
  elseif mod.tools ~= nil and not list_of(mod.tools, "string") then
    return "tools must be a list of names"
  elseif mod.keys ~= nil and not list_of(mod.keys, "table") then
    return "keys must be a list of key entries"
  elseif mod.plugins ~= nil and type(mod.plugins) ~= "function" then
    return "plugins must be a function"
  elseif mod.settings ~= nil then
    if type(mod.settings) ~= "table" then
      return "settings must be a table"
    end
    for key, s in pairs(mod.settings) do
      if type(s) ~= "table" or s.default == nil then
        return ("setting %s needs a default"):format(tostring(key))
      end
    end
  end
end

local function load(path, id)
  local chunk, err = loadfile(path)
  if not chunk then
    return nil, err
  end
  local ok, mod = pcall(chunk)
  if not ok then
    return nil, mod
  end
  local bad = problem(mod, id)
  if bad then
    return nil, bad
  end
  return mod
end

function M.all()
  if cache then
    return cache
  end
  cache, by_id, skipped = {}, {}, {}
  for _, path in ipairs(files()) do
    local name = vim.fn.fnamemodify(path, ":t:r")
    local id = vim.fn.fnamemodify(path, ":h:t") .. "." .. name
    if name ~= "init" and not by_id[id] then
      local mod, err = load(path, id)
      if mod then
        by_id[id] = mod
        cache[#cache + 1] = mod
      else
        skipped[#skipped + 1] = { id = id, path = path, why = (tostring(err):gsub("\n.*", "")) }
        warn(("skipped module file %s: %s"):format(path, err))
      end
    end
  end
  table.sort(cache, function(a, b)
    return a.id < b.id
  end)
  return cache
end

-- The module files that did not load, and why: { { id, path, why }, ... }.
function M.skipped()
  M.all()
  return skipped
end

function M.get(id)
  M.all()
  return by_id[id]
end

local function stored(data, key)
  return type(data[key]) == "table" and data[key] or {}
end

local function on(mod, data)
  local value = stored(data, "modules")[mod.id]
  if type(value) == "boolean" then
    return value
  end
  return mod.default
end

local function merged(mod, data)
  local saved = stored(data, "settings")[mod.id]
  saved = type(saved) == "table" and saved or {}
  local out = {}
  for key, s in pairs(mod.settings or {}) do
    if saved[key] ~= nil then
      out[key] = vim.deepcopy(saved[key])
    else
      out[key] = vim.deepcopy(s.default)
    end
  end
  return out
end

function M.is_on(id)
  local mod = M.get(id)
  return mod ~= nil and on(mod, state.read())
end

function M.settings(id)
  local mod = M.get(id)
  return mod and merged(mod, state.read()) or {}
end

-- With report, a module saved as off that an on module still needs gets one warning.
local function enabled(data, report)
  local list, done, visiting = {}, {}, {}
  local function visit(mod, by)
    if report and by and stored(data, "modules")[mod.id] == false and not done[mod.id] then
      warn(("%s is off in nimble.json but stays on: %s needs it"):format(mod.id, by))
    end
    if done[mod.id] then
      return
    end
    if visiting[mod.id] then
      warn(("%s is part of a needs cycle"):format(mod.id))
      return
    end
    visiting[mod.id] = true
    for _, need in ipairs(mod.needs or {}) do
      if by_id[need] then
        visit(by_id[need], mod.id)
      else
        warn(("%s needs unknown module %s"):format(mod.id, need))
      end
    end
    visiting[mod.id] = nil
    done[mod.id] = true
    list[#list + 1] = mod
  end
  for _, mod in ipairs(M.all()) do
    if on(mod, data) then
      visit(mod)
    end
  end
  return list
end

-- On modules and what they need, each once, needs first.
function M.enabled()
  return enabled(state.read())
end

-- True when the module is in this session's plugin list: on, or pulled in by an on module's needs.
-- is_on() is only the saved choice.
function M.running(id)
  return vim.iter(M.enabled()):any(function(mod)
    return mod.id == id
  end)
end

local function is_plugin(s)
  return type(s) == "string" or (type(s) == "table" and (type(s[1]) == "string" or s.dir ~= nil or s.url ~= nil))
end

-- Each plugin spec carries nimblevim_module = <id>; lazy.nvim keeps unknown fields and ignores them.
function M.spec()
  local data = state.read()
  local out = {}
  for _, mod in ipairs(enabled(data, true)) do
    if mod.plugins then
      local ok, specs = pcall(mod.plugins, merged(mod, data))
      if ok and is_plugin(specs) then
        specs = { specs }
      end
      if not ok then
        warn(("%s plugins() failed: %s"):format(mod.id, specs))
      elseif type(specs) ~= "table" then
        warn(("%s plugins() must return a list of lazy.nvim specs"):format(mod.id))
      else
        for _, s in ipairs(specs) do
          if type(s) == "string" then
            s = { s }
          end
          if is_plugin(s) then
            s.nimblevim_module = mod.id
          end
          out[#out + 1] = s
        end
      end
    end
  end
  return out
end

-- Modules switched off last session are off for good from this start on. Only the first call in a
-- session does this: lazy.nvim re-reads the plugin list mid-session, and a module switched off this
-- session must keep its plugins until the restart.
local finished = false

function M.finish_pending()
  if finished then
    return {}
  end
  finished = true
  local data = state.read()
  local pending = stored(data, "off_after_restart")
  if #pending == 0 then
    return {}
  end
  local modules = stored(data, "modules")
  data.modules = modules
  for _, id in ipairs(pending) do
    local mod = M.get(id)
    if mod and mod.default == false then
      modules[id] = nil
    else
      modules[id] = false
    end
  end
  data.off_after_restart = nil
  state.write(data)
  return pending
end

local function result(ok, live, message)
  return { ok = ok, live = live, message = message }
end

-- Modules saved as on this session whose plugins could not be loaded yet.
local waiting = {}

-- Saves the module as on, then brings it and what it needs into this session: plugins, then keys.
function M.enable(id)
  local mod = M.get(id)
  if not mod then
    return result(false, false, "unknown module " .. tostring(id))
  end
  local data = state.read()
  local pending = vim.list_contains(stored(data, "off_after_restart"), id)
  if pending and not state.unmark_off_after_restart(id) then
    return result(false, false, "could not save " .. state.path())
  end
  if on(mod, data) and not waiting[id] then
    return result(true, true, id .. (pending and " stays on" or " is already on"))
  end

  local before = {}
  for _, m in ipairs(enabled(data)) do
    before[m.id] = true
  end
  if not on(mod, data) and not state.set_module(id, true, mod.default) then
    return result(false, false, "could not save " .. state.path())
  end
  -- A module still waiting from an earlier try is tried again only when this one needs it.
  local mine = {}
  local function need(m)
    if m and not mine[m.id] then
      mine[m.id] = true
      for _, n in ipairs(m.needs or {}) do
        need(by_id[n])
      end
    end
  end
  need(mod)
  local added, with_plugins = {}, {}
  for _, m in ipairs(M.enabled()) do
    if not before[m.id] or (waiting[m.id] and mine[m.id]) then
      added[#added + 1] = m
      if m.plugins then
        with_plugins[#with_plugins + 1] = m.id
      end
    end
  end
  if #with_plugins > 0 then
    local live, why = require("nimblevim.modules.live").add(with_plugins)
    if not live then
      for _, m in ipairs(added) do
        waiting[m.id] = true
      end
      return result(true, false, id .. " is saved as on, restart to finish (" .. why .. ")")
    end
  end

  local keys = require("nimblevim.keys")
  for _, m in ipairs(added) do
    waiting[m.id] = nil
    keys.declare(m.id, m.keys or {})
    keys.apply(m.id)
  end
  keys.apply("user")
  -- For core parts that show what a module owns, such as the top bar.
  vim.api.nvim_exec_autocmds("User", { pattern = "NimbleModuleOn", data = { id = id }, modeline = false })
  return result(true, true, id .. " is on")
end

-- The on modules that would still pull id in through needs after a restart.
function M.needed_by(id)
  local data = vim.deepcopy(state.read())
  data.modules = stored(data, "modules")
  for _, off in ipairs(stored(data, "off_after_restart")) do
    data.modules[off] = false
  end
  data.modules[id] = false
  local out = {}
  for _, m in ipairs(enabled(data)) do
    if vim.list_contains(m.needs or {}, id) then
      out[#out + 1] = m.id
    end
  end
  return out
end

-- Nothing is torn down: the module stays loaded until the next start.
function M.disable(id)
  if not M.get(id) then
    warn("cannot switch off unknown module " .. tostring(id))
    return false
  end
  if not M.is_on(id) or #M.needed_by(id) > 0 then
    return false
  end
  return state.mark_off_after_restart(id)
end

return M
