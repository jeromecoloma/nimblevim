-- The Presets tab: one row per preset, Enter to see what it changes and apply it.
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

local function row(p, name_w, width)
  local c = count(M.diff(p))
  return ui.row(width, {
    name = p.name,
    name_w = name_w,
    detail = { { p.desc or "", "NimblePanelDim" } },
    state = c,
    state_hl = c == "in use" and "NimblePanelOn" or "NimblePanelPending",
    item = { id = "preset:" .. p.name, name = p.name },
    search = p.name .. " " .. (p.desc or ""),
  })
end

local function list(ctx)
  local all, problems = presets(ctx)
  local name_w = 8
  for _, p in ipairs(all) do
    name_w = math.max(name_w, ui.width(p.name))
  end
  name_w = math.min(name_w, 22)
  local lines = {}
  ui.section(lines, "Presets", nil, ctx.width)
  local user = {}
  for _, p in ipairs(all) do
    if p.user then
      user[#user + 1] = p
    else
      lines[#lines + 1] = row(p, name_w, ctx.width)
    end
  end
  ui.section(lines, "Yours", #user == 0 and #problems == 0 and ("add your own in " .. USER_FILE) or nil, ctx.width)
  for _, text in ipairs(problems) do
    lines[#lines + 1] = { "   " .. text, hl = "NimblePanelWarn" }
  end
  for _, p in ipairs(user) do
    lines[#lines + 1] = row(p, name_w, ctx.width)
  end
  return lines
end

local function details(ctx, p)
  local d = M.diff(p)
  local lines = {}
  local function add(line)
    if type(line) == "string" then
      line = { line }
    end
    line.item = { id = "detail:" .. (#lines + 1) }
    lines[#lines + 1] = line
  end
  local function section(title, ids, hl, extra)
    if #ids == 0 then
      return
    end
    add("")
    add({ (" %s (%d)"):format(title, #ids), hl = hl })
    for _, id in ipairs(ids) do
      local text = extra and extra(id)
      add({ { "   " .. name_of(type(id) == "table" and id.id or id) }, { text or "", "NimblePanelDim" } })
    end
  end
  add({ " " .. p.name, hl = "NimblePanelHeading" })
  if p.desc and p.desc ~= "" then
    add({ "   " .. p.desc, hl = "NimblePanelDim" })
  end
  local nothing = #d.on == 0 and #d.off == 0
  if nothing then
    add({ "   Nothing to change: this preset is in use", hl = "NimblePanelOn" })
  else
    add({ "   Apply it? enter yes, esc no", hl = "NimblePanelFilter" })
  end
  section("Switch on now", d.on, "NimblePanelOn")
  section("Switch off after restart", d.off, "NimblePanelPending")
  section("Stays on, another module needs it", d.stays, "NimblePanelHeading", function(s)
    return "   needed by " .. names(s.by)
  end)
  if #d.unknown > 0 then
    add("")
    add({ (" Not a module, skipped (%d)"):format(#d.unknown), hl = "NimblePanelWarn" })
    for _, id in ipairs(d.unknown) do
      add("   " .. id)
    end
  end
  return lines, nothing
end

function M.render(ctx)
  local p = ctx.state.detail and find(ctx, ctx.state.detail)
  if p then
    return (details(ctx, p)), { filter = false }
  end
  ctx.state.detail = nil
  return list(ctx)
end

local function back(ctx)
  local name = ctx.state.detail
  ctx.state.detail = nil
  ctx.select(function(item)
    return item.name == name
  end)
end

local function apply(ctx)
  local p = find(ctx, ctx.state.detail)
  if not p then
    return back(ctx)
  end
  if M.in_use(p) then
    back(ctx)
    return ctx.message(p.name .. " is already in use")
  end
  ctx.message("Applying " .. p.name .. "…")
  ctx.redraw()
  local text, level = M.report(p, M.apply(p))
  back(ctx)
  ctx.message(text, level)
end

local function nothing_to_do(ctx)
  local p = find(ctx, ctx.state.detail)
  return p and M.in_use(p)
end

function M.keys(ctx)
  if ctx.state.detail then
    return {
      ["<CR>"] = {
        desc = function(c)
          return nothing_to_do(c) and "back" or "apply"
        end,
        fn = function(c)
          if nothing_to_do(c) then
            return back(c)
          end
          apply(c)
        end,
        saves = true,
      },
      y = { fn = apply, saves = true },
      n = { fn = back },
      q = { fn = back },
      ["<BS>"] = { fn = back },
      ["<Esc>"] = { desc = "back", fn = back },
      ["/"] = { fn = function() end },
    }
  end
  local review = {
    desc = "review and apply",
    fn = function(c, item)
      if type(item) == "table" and item.name then
        c.state.detail = item.name
      end
    end,
  }
  return { ["<CR>"] = review, ["<Space>"] = { fn = review.fn } }
end

function M.footer(ctx)
  if ctx.state.detail then
    return nothing_to_do(ctx) and { "<CR>" } or { "<CR>", "<Esc>" }
  end
  return { "<CR>" }
end

return M
