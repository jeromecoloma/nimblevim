-- The Settings tab: the core options, then each module's settings, grouped by module.
-- A setting is { label, desc, default, choices?, apply?, live? }. apply(value) puts a change into
-- effect in this session; live = true means the setting is read each time it is used. Without
-- either, a change waits for a restart.
local modules = require("nimblevim.modules")
local restart = require("nimblevim.panel.restart")
local state = require("nimblevim.state")
local ui = require("nimblevim.panel.ui")

local M = { id = "settings", title = "Settings" }

M.CORE = "core"

local first_value = {} -- "<id>.<key>" -> { value } before the first change this session
local waiting = {} -- "<id>.<key>" -> true while a change waits for a restart

local function first_line(text)
  return (tostring(text):match("^[^\n]*"))
end

local function options()
  return require("nimblevim.config.options")
end

-- "php_version" -> "Php version", for a setting without a label.
local function words(key)
  local text = tostring(key):gsub("[_%-]", " ")
  return (text:gsub("^%l", string.upper))
end

function M.label(key, def)
  return type(def.label) == "string" and def.label or words(key)
end

-- Core first, then the modules with settings in the Modules tab's order.
-- { { id, name, settings = { { key, def }, ... } }, ... }
function M.groups()
  local function sorted(settings)
    local list = {}
    for key, def in pairs(settings or {}) do
      list[#list + 1] = { key = key, def = def }
    end
    table.sort(list, function(a, b)
      return M.label(a.key, a.def) < M.label(b.key, b.def)
    end)
    return list
  end
  local out = { { id = M.CORE, name = "Core options", settings = sorted(options().settings) } }
  for _, g in ipairs(require("nimblevim.panel.modules").grouped()) do
    for _, mod in ipairs(g.list) do
      if type(mod.settings) == "table" and next(mod.settings) then
        out[#out + 1] = { id = mod.id, name = mod.name, settings = sorted(mod.settings) }
      end
    end
  end
  return out
end

function M.values(id)
  if id == M.CORE then
    local out = {}
    for key in pairs(options().settings) do
      out[key] = options().get(key)
    end
    return out
  end
  return modules.settings(id)
end

local function def_of(id, key)
  local settings = id == M.CORE and options().settings or (modules.get(id) or {}).settings
  return settings and settings[key]
end

local function name_of(id)
  if id == M.CORE then
    return "Core options"
  end
  local mod = modules.get(id)
  return mod and mod.name or id
end

function M.show(value)
  if type(value) == "boolean" then
    return value and "yes" or "no"
  elseif type(value) == "table" then
    return (vim.inspect(value, { newline = " ", indent = "" }))
  elseif value == "" then
    return "(empty)"
  end
  return tostring(value)
end

-- How Enter changes the setting: "cycle", "flip", "number", "text", or nil when the panel cannot.
function M.kind(def)
  if type(def.choices) == "table" and #def.choices > 0 then
    return "cycle"
  elseif type(def.default) == "boolean" then
    return "flip"
  elseif type(def.default) == "number" then
    return "number"
  elseif type(def.default) == "string" then
    return "text"
  end
end

local function running(id, snap)
  return id == M.CORE or (snap and snap.running[id]) or (not snap and modules.running(id))
end

-- The setting's state: "in use", "after restart" while a change waits for one, or "off" while its
-- module is off.
function M.when(id, key, snap)
  if waiting[id .. "." .. key] then
    return "after restart"
  elseif not running(id, snap) then
    return "off"
  end
  return "in use"
end

local WHEN_HL = {
  ["in use"] = "NimblePanelOn",
  ["after restart"] = "NimblePanelPending",
  ["off"] = "NimblePanelOff",
}

local function shown_value(s, value)
  return M.show(value), vim.deep_equal(value, s.def.default) and "  (default)" or ""
end

local function row(group, s, value, when, value_w)
  local shown, tail = shown_value(s, value)
  local label = M.label(s.key, s.def)
  local desc = type(s.def.desc) == "string" and s.def.desc or ""
  if not (s.def.apply or s.def.live) then
    desc = desc .. (desc ~= "" and "; " or "") .. "a change needs a restart"
  end
  local gap = string.rep(" ", math.max(0, value_w - ui.width(shown .. tail)))
  return {
    name = label,
    name_hl = when == "off" and "NimblePanelDim" or nil,
    detail = {
      { shown, "NimblePanelKey" },
      { tail .. gap, "NimblePanelDim" },
      { desc ~= "" and "  " .. desc or "", "NimblePanelDim" },
    },
    state = when,
    state_hl = WHEN_HL[when],
    item = { id = group.id .. ":" .. s.key, module = group.id, key = s.key },
    search = table.concat({ label, s.key, group.name, group.id, shown, desc }, " "),
  }
end

function M.render(ctx)
  local snap = restart.snapshot()
  local groups = M.groups()
  if ctx.arg ~= nil then
    local found = vim.iter(groups):any(function(g)
      return g.id == ctx.arg
    end)
    if found then
      local id = ctx.arg
      ctx.select(function(item)
        return item.module == id
      end)
    else
      ctx.message(name_of(ctx.arg) .. " has no settings")
    end
  end
  local value_w = 0
  for _, g in ipairs(groups) do
    local values = M.values(g.id)
    for _, s in ipairs(g.settings) do
      local shown, tail = shown_value(s, values[s.key])
      value_w = math.max(value_w, ui.width(shown .. tail))
    end
  end
  local lines = {}
  for _, g in ipairs(groups) do
    ui.section(lines, g.name, not running(g.id, snap) and "off" or nil, ctx.width)
    local values = M.values(g.id)
    for _, s in ipairs(g.settings) do
      lines[#lines + 1] = { row = row(g, s, values[s.key], M.when(g.id, s.key, snap), value_w) }
    end
  end
  return ui.rows(ctx.width, lines)
end

-- Saves value, puts it into effect when the setting allows, and says in the message when it applies.
function M.set(ctx, id, key, value)
  local def = def_of(id, key)
  if not def then
    return
  end
  local label = M.label(key, def)
  local slot = id .. "." .. key
  local old = M.values(id)[key]
  if first_value[slot] == nil then
    first_value[slot] = { value = old }
  end
  if not state.set_setting(id, key, value, def.default) then
    return ctx.message(label .. " could not be saved to " .. state.path(), "warn")
  end
  local text = label .. " is " .. M.show(value)
  if not running(id) then
    waiting[slot] = nil
    restart.mark("setting:" .. slot, nil)
    return ctx.message(text .. ", used when " .. name_of(id) .. " is switched on")
  end
  local now, err = def.live == true, nil
  if def.apply then
    local ok, e = pcall(def.apply, value)
    now, err = ok, not ok and e or nil
  end
  if now or vim.deep_equal(value, first_value[slot].value) then
    waiting[slot] = nil
    restart.mark("setting:" .. slot, nil)
  else
    waiting[slot] = true
    restart.mark("setting:" .. slot, name_of(id) .. ", " .. label .. ": " .. M.show(value))
  end
  if now then
    return ctx.message(text .. ", in use now")
  elseif err then
    return ctx.message(
      text .. " after restart. " .. restart.how() .. " (could not apply it now: " .. first_line(err) .. ")",
      "warn"
    )
  elseif waiting[slot] then
    return ctx.message(text .. " after restart. " .. restart.how())
  end
  ctx.message(text .. ", in use")
end

local function selected(item)
  if type(item) ~= "table" or not item.key then
    return
  end
  local def = def_of(item.module, item.key)
  return def and item, def
end

-- Enter or Space: next choice, flip yes/no, or ask for a number or text.
function M.change(ctx, item)
  local it, def = selected(item)
  if not it then
    return
  end
  local label = M.label(it.key, def)
  local value = M.values(it.module)[it.key]
  local kind = M.kind(def)
  if kind == "cycle" then
    local i = 0
    for n, choice in ipairs(def.choices) do
      if vim.deep_equal(choice, value) then
        i = n
      end
    end
    return M.set(ctx, it.module, it.key, def.choices[i % #def.choices + 1])
  elseif kind == "flip" then
    return M.set(ctx, it.module, it.key, value ~= true)
  elseif not kind then
    return ctx.message(label .. " cannot be changed here: edit it in " .. state.path(), "warn")
  end
  vim.ui.input({ prompt = label .. ": ", default = value ~= nil and tostring(value) or "" }, function(input)
    if input == nil then
      return
    end
    input = vim.trim(input)
    local new = input
    if kind == "number" then
      new = tonumber(input)
      if not new then
        ctx.message(label .. " must be a number, not changed", "warn")
        return ctx.redraw()
      end
    end
    M.set(ctx, it.module, it.key, new)
    ctx.redraw()
  end)
end

function M.reset(ctx, item)
  local it, def = selected(item)
  if not it then
    return
  end
  local raw = vim.tbl_get(state.read(), "settings", it.module, it.key)
  if raw == nil or vim.deep_equal(raw, def.default) then
    return ctx.message(M.label(it.key, def) .. " is already the default")
  end
  M.set(ctx, it.module, it.key, vim.deepcopy(def.default))
end

local function changeable(ctx)
  local it, def = selected(ctx.item())
  return it and M.kind(def) ~= nil
end

local function differs(ctx)
  local it, def = selected(ctx.item())
  return it and not vim.deep_equal(M.values(it.module)[it.key], def.default)
end

M.keys = {
  ["<Space>"] = {
    desc = function(ctx)
      return changeable(ctx) and "change" or nil
    end,
    fn = M.change,
    saves = true,
  },
  ["<CR>"] = { fn = M.change, saves = true },
  d = {
    desc = function(ctx)
      return differs(ctx) and "default" or nil
    end,
    fn = M.reset,
    saves = true,
  },
}

M.footer = { "<Space>", "d" }

return M
