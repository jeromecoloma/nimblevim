-- The Presets tab: one row per preset, what it changes beside it, Enter (twice) to apply it.
-- A preset is a whole set of on and off: the modules it names, every other module at its default.
-- Switching on goes through modules.enable (live), switching off through modules.disable (after
-- restart), the same as Space in the Modules tab.
local modules = require("nimblevim.modules")
local restart = require("nimblevim.panel.restart")
local state = require("nimblevim.state")
local ui = require("nimblevim.panel.ui")

local M = { id = "presets", title = "Presets" }

M.defaults = {
  name = "Defaults",
  desc = "Every module at its default; settings stay",
  on = {},
  off = {},
}

local USER_FILE = "lua/user/presets.lua"

local function first_line(text)
  return (tostring(text):match("^[^\n]*"))
end

local function strings(list)
  return list == nil
    or (
      type(list) == "table"
      and vim.islist(list)
      and vim.iter(list):all(function(v)
        return type(v) == "string"
      end)
    )
end

local function problem(p)
  if type(p) ~= "table" then
    return "is not a table"
  elseif type(p.name) ~= "string" or vim.trim(p.name) == "" then
    return "has no name"
  elseif p.desc ~= nil and type(p.desc) ~= "string" then
    return "desc must be text"
  elseif not strings(p.on) then
    return "on must be a list of module ids"
  elseif not strings(p.off) then
    return "off must be a list of module ids"
  end
end

-- Your presets from lua/user/presets.lua, and a line for each one that was skipped.
function M.user()
  local path = vim.api.nvim_get_runtime_file(USER_FILE, false)[1]
  if not path then
    return {}, {}
  end
  local chunk, err = loadfile(path)
  local ok, res = chunk ~= nil, err
  if chunk then
    ok, res = pcall(chunk)
  end
  if not ok then
    return {}, { USER_FILE .. " failed: " .. first_line(res) }
  end
  if res == nil then
    return {}, {}
  end
  if type(res) ~= "table" or not vim.islist(res) then
    return {}, { USER_FILE .. " must return a list of presets" }
  end
  local out, problems = {}, {}
  for i, p in ipairs(res) do
    local bad = problem(p)
    if bad then
      local name = type(p) == "table" and type(p.name) == "string" and p.name ~= "" and ('"' .. p.name .. '"')
        or tostring(i)
      problems[#problems + 1] = ("%s: preset %s %s, skipped"):format(USER_FILE, name, bad)
    else
      out[#out + 1] = { name = p.name, desc = p.desc, on = p.on or {}, off = p.off or {}, user = true }
    end
  end
  return out, problems
end

-- The built-in presets, Defaults, then yours. Yours replaces a built-in of the same name.
function M.list()
  local user, problems = M.user()
  local taken = {}
  for _, p in ipairs(user) do
    taken[p.name] = true
  end
  local out = {}
  for _, p in ipairs(vim.list_extend(vim.deepcopy(require("nimblevim.presets")), { M.defaults })) do
    if not taken[p.name] then
      out[#out + 1] = { name = p.name, desc = p.desc, on = p.on or {}, off = p.off or {} }
    end
  end
  return vim.list_extend(out, user), problems
end

-- Every module in the Modules tab's order.
local function ordered()
  local out = {}
  for _, g in ipairs(require("nimblevim.panel.modules").grouped()) do
    vim.list_extend(out, g.list)
  end
  return out
end

-- What each module will be after a restart: its saved choice, with pending switch-offs counted.
local function saved(data, list)
  local mods = type(data.modules) == "table" and data.modules or {}
  local off = type(data.off_after_restart) == "table" and data.off_after_restart or {}
  local out = {}
  for _, mod in ipairs(list) do
    local v = mods[mod.id]
    if type(v) ~= "boolean" then
      v = mod.default
    end
    out[mod.id] = v and not vim.list_contains(off, mod.id)
  end
  return out
end

-- The modules running when `on` are on: those and what they need.
local function running(on)
  local run = {}
  local function visit(id)
    if run[id] then
      return
    end
    run[id] = true
    local mod = modules.get(id)
    for _, need in ipairs(mod and mod.needs or {}) do
      if modules.get(need) then
        visit(need)
      end
    end
  end
  for id, v in pairs(on) do
    if v then
      visit(id)
    end
  end
  return run
end

---What applying the preset would change now, in the Modules tab's order:
---{ on = ids, off = ids, stays = { { id, by = ids } }, unknown = ids }.
---stays: switched off by the preset but kept on, because a module that stays on needs it.
function M.diff(preset)
  local list = ordered()
  local now = saved(state.read(), list)
  local target, unknown = {}, {}
  for _, mod in ipairs(list) do
    target[mod.id] = mod.default
  end
  for _, pair in ipairs({ { preset.on, true }, { preset.off, false } }) do
    for _, id in ipairs(pair[1] or {}) do
      if target[id] == nil then
        if not vim.list_contains(unknown, id) then
          unknown[#unknown + 1] = id
        end
      else
        target[id] = pair[2]
      end
    end
  end
  local run = running(target)
  local d = { on = {}, off = {}, stays = {}, unknown = unknown }
  for _, mod in ipairs(list) do
    local id = mod.id
    if target[id] and not now[id] then
      d.on[#d.on + 1] = id
    elseif not target[id] and now[id] then
      if run[id] then
        local by = {}
        for _, other in ipairs(list) do
          if run[other.id] and other.id ~= id and vim.list_contains(other.needs or {}, id) then
            by[#by + 1] = other.id
          end
        end
        d.stays[#d.stays + 1] = { id = id, by = by }
      else
        d.off[#d.off + 1] = id
      end
    end
  end
  return d
end

function M.in_use(preset)
  local d = M.diff(preset)
  return #d.on == 0 and #d.off == 0
end

---Applies the preset. Returns { on_now, on_later, off, stays = { { id, by } }, failed, unknown }.
function M.apply(preset)
  local d = M.diff(preset)
  local r = { on_now = {}, on_later = {}, off = {}, stays = {}, failed = {}, unknown = d.unknown }
  for _, id in ipairs(d.on) do
    local res = modules.enable(id)
    restart.record(id, res)
    if res.ok and res.live then
      r.on_now[#r.on_now + 1] = id
    elseif res.ok then
      r.on_later[#r.on_later + 1] = id
    else
      r.failed[#r.failed + 1] = id
    end
  end
  -- A module another switched-off module needs can only go once that one has.
  local left = vim.list_extend(
    vim.list_slice(d.off),
    vim.tbl_map(function(s)
      return s.id
    end, d.stays)
  )
  local progress = true
  while progress and #left > 0 do
    progress = false
    local rest = {}
    for _, id in ipairs(left) do
      if modules.disable(id) then
        restart.record(id, nil)
        r.off[#r.off + 1] = id
        progress = true
      else
        rest[#rest + 1] = id
      end
    end
    left = rest
  end
  for _, id in ipairs(left) do
    local by = modules.needed_by(id)
    if #by > 0 then
      r.stays[#r.stays + 1] = { id = id, by = by }
    else
      r.failed[#r.failed + 1] = id
    end
  end
  return r
end

local function name_of(id)
  local mod = modules.get(id)
  return mod and mod.name or id
end

local function names(ids)
  return table.concat(vim.tbl_map(name_of, ids), ", ")
end

---One line for the message: "Python: 2 on now, 5 off after restart", then what did not go as asked.
---@return string text, string level
function M.report(preset, r)
  local head = ("%s: %d on now, %d off after restart"):format(preset.name, #r.on_now, #r.off)
  if #r.on_later > 0 then
    head = head .. (", %d on after restart"):format(#r.on_later)
  end
  local parts = { head }
  for _, s in ipairs(r.stays) do
    parts[#parts + 1] = ("%s stays on: needed by %s"):format(name_of(s.id), names(s.by))
  end
  if #r.failed > 0 then
    parts[#parts + 1] = "Could not save " .. names(r.failed)
  end
  if #r.unknown > 0 then
    parts[#parts + 1] = (#r.unknown == 1 and "Skipped unknown module " or "Skipped unknown modules ")
      .. table.concat(r.unknown, ", ")
  end
  local warn = #r.on_later > 0 or #r.stays > 0 or #r.failed > 0 or #r.unknown > 0
  return table.concat(parts, ". "), warn and "warn" or "info"
end

local function presets(ctx)
  if not ctx.state.list then
    ctx.state.list, ctx.state.problems = M.list()
  end
  return ctx.state.list, ctx.state.problems
end

local function find(ctx, name)
  for _, p in ipairs((presets(ctx))) do
    if p.name == name then
      return p
    end
  end
end

local function count(d)
  if #d.on == 0 and #d.off == 0 then
    return "in use"
  end
  local parts = {}
  if #d.on > 0 then
    parts[#parts + 1] = #d.on .. " on"
  end
  if #d.off > 0 then
    parts[#parts + 1] = #d.off .. " off"
  end
  return table.concat(parts, ", ")
end

local function row(ctx, p)
  local c = count(M.diff(p))
  local item = { id = "preset:" .. p.name, name = p.name }
  local right = c == "in use" and { { c, "NimblePanelOn" } } or { { c, "NimblePanelDim", "NimblePanelSelPlain" } }
  if ctx.narrow and ctx.is_open(item) then
    right[#right + 1] = { "  " }
    right[#right + 1] = ui.icon("chevron.open")
  end
  return {
    { ui.INDENT },
    { p.name },
    right = right,
    item = item,
    search = p.name .. " " .. (p.desc or ""),
  }
end

local function list(ctx)
  local all, problems = presets(ctx)
  local lines = {}
  ui.section(lines, "Presets", nil, ctx.width)
  local user = {}
  for _, p in ipairs(all) do
    if p.user then
      user[#user + 1] = p
    else
      lines[#lines + 1] = row(ctx, p)
    end
  end
  ui.section(lines, "Yours", nil, ctx.width)
  for i, text in ipairs(problems) do
    lines[#lines + 1] =
      { { ui.INDENT }, { text, "NimblePanelWarn" }, item = { id = "problem:" .. i, problem = text } }
  end
  if #user == 0 and #problems == 0 then
    lines[#lines + 1] = { { ui.INDENT }, { "none yet", "NimblePanelDim" } }
    lines[#lines + 1] = { { ui.INDENT }, { "add your own in " .. USER_FILE, "NimblePanelDim" } }
  end
  for _, p in ipairs(user) do
    lines[#lines + 1] = row(ctx, p)
  end
  return lines
end

local LABEL_W = 14

-- A module the preset changes: a checkbox for what it will be, its icon and name, muted when off.
local function module_row(id, on, indent, extra)
  local line = { { indent }, ui.check(on) }
  vim.list_extend(line, require("nimblevim.panel.modules").name_pieces(id, not on and "NimblePanelDim" or nil))
  if extra then
    line[#line + 1] = { extra, "NimblePanelDim" }
  end
  return line
end

-- What the preset changes, and the question once Enter was pressed on it.
function M.details(ctx, item)
  if type(item) == "table" and item.problem then
    return { { "Not a preset", hl = "NimblePanelHeading" }, { item.problem, hl = "NimblePanelWarn" } }
  end
  local p = type(item) == "table" and item.name and find(ctx, item.name)
  if not p then
    return {}
  end
  if ctx.state.confirm ~= p.name then
    ctx.state.confirm = nil
  end
  local d = M.diff(p)
  local lines = { { p.name, hl = "NimblePanelHeading" } }
  if p.desc and p.desc ~= "" then
    lines[#lines + 1] = { p.desc, hl = "NimblePanelDim" }
  end
  if #d.on == 0 and #d.off == 0 then
    lines[#lines + 1] = ""
    lines[#lines + 1] = { "Nothing to change: this preset is in use", hl = "NimblePanelOn" }
  elseif ctx.state.confirm then
    lines[#lines + 1] = ""
    lines[#lines + 1] = { ("Apply %s? enter yes, esc no"):format(p.name), hl = "NimblePanelFilter" }
  end
  local function section(title, ids, on, extra)
    if #ids == 0 then
      return
    end
    lines[#lines + 1] = ""
    lines[#lines + 1] = ui.title(title, #ids)
    for _, id in ipairs(ids) do
      lines[#lines + 1] = module_row(type(id) == "table" and id.id or id, on, ui.INDENT, extra and extra(id))
    end
  end
  section("Switches on, now", d.on, true)
  section("Switches off, after a restart", d.off, false)
  section("Stays on, another module needs it", d.stays, true, function(st)
    return "  needed by " .. names(st.by)
  end)
  if #d.unknown > 0 then
    lines[#lines + 1] = ""
    lines[#lines + 1] = ui.title("Not a module, skipped", #d.unknown)
    for _, id in ipairs(d.unknown) do
      lines[#lines + 1] = { { ui.INDENT }, { id, "NimblePanelWarn" } }
    end
  end
  local left = #modules.all() - #d.on - #d.off - #d.stays
  lines[#lines + 1] = ""
  lines[#lines + 1] = ui.field("Leaves alone", LABEL_W, ("the other %d modules and every setting"):format(left))
  return lines
end

-- Narrow: the same under the row, as compact as the Modules tab's: the question, then one row per
-- module it changes, then what the marks mean and what it leaves alone on one muted line.
function M.inline(ctx, item)
  local p = type(item) == "table" and item.name and find(ctx, item.name)
  if not p then
    return M.details(ctx, item)
  end
  local d = M.diff(p)
  local lines = {}
  if ctx.state.confirm == p.name then
    lines[#lines + 1] = { ("Apply %s? enter yes, esc no"):format(p.name), hl = "NimblePanelFilter" }
  end
  if p.desc and p.desc ~= "" then
    lines[#lines + 1] = { p.desc, hl = "NimblePanelDim" }
  end
  if #d.on == 0 and #d.off == 0 then
    lines[#lines + 1] = { "Nothing to change: this preset is in use", hl = "NimblePanelOn" }
    return lines
  end
  for _, id in ipairs(d.on) do
    lines[#lines + 1] = module_row(id, true, "")
  end
  for _, id in ipairs(d.off) do
    lines[#lines + 1] = module_row(id, false, "")
  end
  for _, st in ipairs(d.stays) do
    lines[#lines + 1] = module_row(st.id, true, "", "  needed by " .. names(st.by))
  end
  for _, id in ipairs(d.unknown) do
    lines[#lines + 1] = { id .. ": not a module, skipped", hl = "NimblePanelWarn" }
  end
  local left = #modules.all() - #d.on - #d.off - #d.stays
  lines[#lines + 1] = {
    ui.check(true),
    { "on now · ", "NimblePanelDim" },
    ui.check(false),
    { ("off after a restart · leaves %d other modules and every setting"):format(left), "NimblePanelDim" },
  }
  return lines
end

function M.summary(ctx)
  for _, p in ipairs((presets(ctx))) do
    if M.in_use(p) then
      return p.name .. " in use"
    end
  end
  return "no preset in use"
end

M.list_width = 50
M.render = list

local function apply(ctx, item)
  local p = type(item) == "table" and item.name and find(ctx, item.name)
  ctx.state.confirm = nil
  ctx.open(item, false)
  if not p then
    return
  end
  if M.in_use(p) then
    return ctx.message(p.name .. " is already in use")
  end
  ctx.message("Applying " .. p.name .. "…")
  ctx.redraw()
  local text, level = M.report(p, M.apply(p))
  ctx.message(text, level)
end

-- Enter asks once: the details ask, a second Enter (or y) applies, Esc or n does not.
local function ask(ctx, item)
  local p = type(item) == "table" and item.name and find(ctx, item.name)
  if not p then
    return
  end
  if ctx.state.confirm == p.name then
    return apply(ctx, item)
  end
  if M.in_use(p) then
    return ctx.message(p.name .. " is already in use")
  end
  ctx.state.confirm = p.name
  ctx.open(item)
end

local function cancel(ctx, item)
  ctx.state.confirm = nil
  ctx.open(item, false)
end

-- y applies only the preset that was asked about; on another row it cancels.
local function yes(ctx, item)
  if type(item) == "table" and item.name and item.name == ctx.state.confirm then
    return apply(ctx, item)
  end
  cancel(ctx, item)
end

function M.keys(ctx)
  local keys = {
    ["<CR>"] = { desc = "apply (asks once)", fn = ask, saves = true },
    ["<Space>"] = { fn = ask, saves = true },
  }
  if ctx.state.confirm then
    keys["<CR>"].desc = "yes"
    keys.y = { fn = yes, saves = true }
    keys.n = { fn = cancel }
    keys["<Esc>"] = { desc = "no", fn = cancel }
  end
  return keys
end

function M.footer(ctx)
  if ctx.state.confirm then
    return { "<CR>", "<Esc>", filter = false }
  end
  return { "<CR>", "/" }
end

return M
