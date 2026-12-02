-- The Settings tab: the core options, then each module's settings, grouped by module.
-- A setting is { label, desc, default, choices?, apply?, live? }. apply(value) puts a change into
-- effect in this session; live = true means the setting is read each time it is used. Without
-- either, a change waits for a restart.
local icons = require("nimblevim.ui.icons")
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

local function shown_value(s, value)
  return M.show(value), vim.deep_equal(value, s.def.default) and "  (default)" or ""
end

local function row(ctx, group, s, value, when)
  local shown = M.show(value)
  local label = M.label(s.key, s.def)
  local desc = type(s.def.desc) == "string" and s.def.desc or ""
  local hl = when == "off" and "NimblePanelDim"
    or when == "after restart" and "NimblePanelPending"
    or "NimblePanelValue"
  local item = { id = group.id .. ":" .. s.key, module = group.id, key = s.key }
  local right = { { shown, hl } }
  -- A yes/no setting is a checkbox too: "no" muted beside the empty one.
  if type(value) == "boolean" then
    right = { ui.check(value), { shown, value and hl or "NimblePanelDim" } }
  end
  if ctx.narrow and ctx.is_open(item) then
    right[#right + 1] = { "  " }
    right[#right + 1] = ui.icon("chevron.open")
  end
  return {
    { ui.INDENT },
    { label, when == "off" and "NimblePanelDim" or nil },
    right = right,
    item = item,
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
  local lines = {}
  for _, g in ipairs(groups) do
    local mod = modules.get(g.id)
    ui.section(
      lines,
      g.name,
      not running(g.id, snap) and "module is off" or nil,
      ctx.width,
      mod and icons.heading(mod.group)
    )
    local values = M.values(g.id)
    for _, s in ipairs(g.settings) do
      lines[#lines + 1] = row(ctx, g, s, values[s.key], M.when(g.id, s.key, snap))
    end
  end
  return lines
end

local LABEL_W = 14

-- The choices with the one in use marked, or the value when there are no choices. Each row starts
-- after indent.
local function choice_lines(ctx, def, value, indent)
  local lines = {}
  local kind = M.kind(def)
  local choices = kind == "cycle" and def.choices or kind == "flip" and { true, false } or nil
  if not choices then
    local shown, tail = shown_value({ def = def }, value)
    lines[#lines + 1] = ui.field("Value", LABEL_W, { { shown, "NimblePanelValue" }, { tail, "NimblePanelDim" } })
    if kind then
      local key = ctx and ctx.narrow and "space" or "enter"
      lines[#lines + 1] = ui.field("", LABEL_W, key .. " types a new value", "NimblePanelDim")
    end
    return lines, false
  end
  for _, choice in ipairs(choices) do
    local chosen = vim.deep_equal(choice, value)
    local notes = {}
    if chosen then
      notes[#notes + 1] = "in use"
    end
    if vim.deep_equal(choice, def.default) then
      notes[#notes + 1] = "the default"
    end
    lines[#lines + 1] = {
      { indent },
      ui.icon(chosen and "mark.chosen" or "mark.not_chosen"),
      { ui.pad(M.show(choice), LABEL_W), chosen and "NimblePanelHeading" or nil },
      { table.concat(notes, " · "), "NimblePanelDim" },
    }
  end
  return lines, true
end

local function effect_of(item, def)
  if not running(item.module) then
    return "when " .. name_of(item.module) .. " is switched on"
  elseif M.when(item.module, item.key) == "after restart" then
    return "after a restart, R restarts"
  end
  return (def.apply or def.live) and "at once" or "after a restart"
end

local function saved_in(item)
  return ("nimble.json, under settings.%s.%s"):format(item.module, item.key)
end

local function setting(item)
  if type(item) ~= "table" or not item.key then
    return
  end
  local def = def_of(item.module, item.key)
  return def, def and M.values(item.module)[item.key]
end

-- The details of a setting: what it does, its choices, when a change takes effect, where it is
-- saved.
function M.details(ctx, item)
  local def, value = setting(item)
  if not def then
    return {}
  end
  local lines = { { M.label(item.key, def), hl = "NimblePanelHeading" } }
  if type(def.desc) == "string" and def.desc ~= "" then
    lines[#lines + 1] = { def.desc, hl = "NimblePanelDim" }
  end
  lines[#lines + 1] = ""
  local rows, choices = choice_lines(ctx, def, value, ui.INDENT)
  if choices then
    lines[#lines + 1] = ui.title("Choices")
  end
  vim.list_extend(lines, rows)
  lines[#lines + 1] = ""
  lines[#lines + 1] = ui.field("Takes effect", LABEL_W, effect_of(item, def))
  lines[#lines + 1] = ui.field("Saved in", LABEL_W, saved_in(item))
  return lines
end

-- Narrow: the details under the row, as compact as the Modules tab's: what it does, the choices,
-- then when and where on one muted line.
function M.inline(ctx, item)
  local def, value = setting(item)
  if not def then
    return {}
  end
  local lines = {}
  if type(def.desc) == "string" and def.desc ~= "" then
    lines[#lines + 1] = { def.desc, hl = "NimblePanelDim" }
  end
  vim.list_extend(lines, (choice_lines(ctx, def, value, "")))
  local where = ("takes effect %s · saved in %s"):format(effect_of(item, def), saved_in(item))
  lines[#lines + 1] = { where, hl = "NimblePanelDim" }
  return lines
end

-- "everything at its default" or how many settings nimble.json changes.
function M.summary()
  local changed = 0
  for _, g in ipairs(M.groups()) do
    local values = M.values(g.id)
    for _, s in ipairs(g.settings) do
      if not vim.deep_equal(values[s.key], s.def.default) then
        changed = changed + 1
      end
    end
  end
  return changed == 0 and "everything at its default" or ("%d changed"):format(changed)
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

local CHANGE = { cycle = "next choice", flip = "switch", number = "type a value", text = "type a value" }

-- Enter changes the row too, except when narrow, where it opens and closes the row's details.
function M.keys(ctx)
  local keys = {
    ["<Space>"] = {
      desc = function(c)
        local it, def = selected(c.item())
        return it and CHANGE[M.kind(def)] or nil
      end,
      fn = M.change,
      saves = true,
    },
    d = { desc = "default", fn = M.reset, saves = true },
  }
  if not ctx.narrow then
    keys["<CR>"] = { fn = M.change, saves = true }
  end
  return keys
end

M.footer = { "<Space>", "<CR>", "d", "/", "[" }
M.list_width = 50

return M
