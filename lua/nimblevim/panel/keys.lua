-- The Keys tab: every active key in the key registry, under its owner; "a" shows the inactive ones
-- too, marked.
local keys = require("nimblevim.keys")
local modules = require("nimblevim.modules")
local ui = require("nimblevim.panel.ui")

local M = { id = "keys", title = "Keys" }

local COVERS = { [""] = { "n", "x", "s", "o" }, v = { "x", "s" }, ["!"] = { "i", "c" } }

local function shares_mode(a, b)
  for _, x in ipairs(COVERS[a] or { a }) do
    for _, y in ipairs(COVERS[b] or { b }) do
      if x == y then
        return true
      end
    end
  end
  return false
end

local function normalise(lhs)
  local leader = vim.g.mapleader or "\\"
  return vim.keycode((lhs:gsub("<[Ll][Ee][Aa][Dd][Ee][Rr]>", function()
    return leader
  end)))
end

local function owner_name(owner)
  if owner == "core" then
    return "Core"
  elseif owner == "user" then
    return "Yours"
  end
  local mod = modules.get(owner)
  return mod and mod.name or owner
end

-- Owners in panel order: Core, the modules as the Modules tab lists them, Yours, then the rest.
local function owner_order(seen)
  local out = {}
  local function add(owner)
    if seen[owner] and not vim.list_contains(out, owner) then
      out[#out + 1] = owner
    end
  end
  add("core")
  for _, g in ipairs(require("nimblevim.panel.modules").grouped()) do
    for _, mod in ipairs(g.list) do
      add(mod.id)
    end
  end
  add("user")
  local rest = vim.tbl_keys(seen)
  table.sort(rest)
  for _, owner in ipairs(rest) do
    add(owner)
  end
  return out
end

-- A terminal sends Ctrl-/ as Ctrl-_, so modules declare a <C-_> twin of each <C-/> key. The panel
-- shows the pair as the one <C-/> key.
local function twin_of(lhs)
  local other, n = lhs:gsub("<[Cc]%-_>", "<C-/>")
  return n > 0 and other or nil
end

-- The registry's keys, one row per key and owner with its modes together, <C-_> twins folded into
-- their <C-/> key: { owner, lhs, label, desc, modes, set, builtin }. owner limits it to one owner.
function M.registry(owner)
  local list = keys.list(owner)
  local has = {}
  for _, r in ipairs(list) do
    has[table.concat({ r.owner, r.mode, r.lhs }, "\n")] = true
  end
  local out, last = {}, nil
  for _, r in ipairs(list) do
    local twin = twin_of(r.lhs)
    if not (twin and has[table.concat({ r.owner, r.mode, twin }, "\n")]) then
      if
        last
        and last.owner == r.owner
        and last.lhs == r.lhs
        and last.raw_desc == r.desc
        and last.set == r.set
        and last.builtin == r.builtin
      then
        last.modes[#last.modes + 1] = r.mode
      else
        local label, desc = ui.key(r.lhs, r.desc)
        last = {
          owner = r.owner,
          lhs = r.lhs,
          label = label,
          desc = desc,
          raw_desc = r.desc,
          set = r.set,
          builtin = r.builtin,
          modes = { r.mode },
        }
        out[#out + 1] = last
      end
    end
  end
  return out
end

-- The registry's rows (see registry()) under their owners in panel order, each with its status:
-- "" (does its job), "Neovim's own" (or "<plugin>'s own" for builtin = "<plugin>"), "not built yet", "replaced by yours", "replaces a key" (yours),
-- "not set", or the module's state when that is not plain on: "off", "off after restart",
-- "on after restart"; and active = true when the key does something now.
function M.rows()
  local by_owner, seen = {}, {}
  for _, r in ipairs(M.registry()) do
    if not by_owner[r.owner] then
      by_owner[r.owner] = {}
      seen[r.owner] = true
    end
    table.insert(by_owner[r.owner], r)
  end

  local restart = require("nimblevim.panel.restart")
  local snap = restart.snapshot()
  local running = snap.running

  local yours = {}
  for _, r in ipairs(by_owner.user or {}) do
    if r.set then
      yours[#yours + 1] = { row = r, key = normalise(r.lhs) }
    end
  end
  local function replaced_by(r)
    local key = normalise(r.lhs)
    for _, u in ipairs(yours) do
      if u.key == key then
        for _, a in ipairs(r.modes) do
          for _, b in ipairs(u.row.modes) do
            if shares_mode(a, b) then
              return u.row
            end
          end
        end
      end
    end
  end

  local out, states = {}, {}
  for _, owner in ipairs(owner_order(seen)) do
    local own = owner == "core" or owner == "user"
    local s = not own and restart.module_state(owner, snap) or "on"
    states[owner] = s
    local active_owner = own or running[owner] == true
    for _, r in ipairs(by_owner[owner]) do
      local status
      local own_key = r.builtin and (type(r.builtin) == "string" and r.builtin or "Neovim") .. "'s own"
      if owner == "user" then
        status = r.set and "" or "not set"
      elseif s == "off" or s == "on after restart" then
        status = s
      elseif own_key then
        status = own_key
      elseif not r.set then
        status = "not built yet"
      elseif s == "off after restart" then
        status = s
      else
        status = ""
      end
      local by = owner ~= "user" and active_owner and r.set and replaced_by(r)
      if by then
        status = "replaced by yours"
        by.replaces = by.replaces or owner
      end
      r.status = status
      r.active = status == "" or status == own_key or status == "off after restart"
      out[#out + 1] = r
    end
  end
  for _, r in ipairs(out) do
    if r.replaces then
      r.status = "replaces a key"
      r.desc = r.desc .. " (instead of the " .. owner_name(r.replaces) .. " key)"
    end
  end
  return out, states
end

local STATUS_HL = {
  [""] = nil,
  ["Neovim's own"] = "NimblePanelDim",
  ["replaces a key"] = "NimblePanelLive",
  ["off after restart"] = "NimblePanelPending",
  ["on after restart"] = "NimblePanelPending",
}

-- The description keeps this much room before the modes column is dropped.
local DESC_MIN = 20
local MODES_W = 16

-- Active keys only, unless ctx.state.all ("a" switches).
function M.render(ctx)
  local all, states = M.rows()
  local rows = ctx.state.all and all or vim.tbl_filter(function(r)
    return r.active
  end, all)
  local w = ctx.width
  local specs = {}
  local mode_w, modes = 0, true
  for _, r in ipairs(rows) do
    mode_w = math.max(mode_w, ui.width(ui.modes(r.modes)))
    local dim = not r.active
    specs[#specs + 1] = {
      r = r,
      name = r.label,
      name_hl = dim and "NimblePanelOff" or "NimblePanelKey",
      detail = function()
        return {
          { modes and ui.pad(ui.modes(r.modes), mode_w) .. "  " or "", "NimblePanelDim" },
          { r.desc, dim and "NimblePanelOff" or nil },
        }
      end,
      state = r.status,
      state_hl = STATUS_HL[r.status] or (dim and "NimblePanelOff" or "NimblePanelDim"),
      item = { id = table.concat({ r.owner, r.lhs, r.raw_desc }, "\n"), owner = r.owner, lhs = r.lhs },
      search = table.concat({ r.label, r.lhs, r.desc, owner_name(r.owner) }, " "),
    }
  end
  local cols = ui.columns(w, specs)
  -- The modes column is cut to MODES_W before it is dropped.
  if cols.detail < mode_w + 2 + DESC_MIN then
    mode_w = math.min(mode_w, MODES_W)
  end
  modes = cols.detail >= mode_w + 2 + DESC_MIN
  local lines, owner = {}, nil
  for _, spec in ipairs(specs) do
    local r = spec.r
    if r.owner ~= owner then
      owner = r.owner
      local s = states[owner]
      ui.section(lines, owner_name(owner), s ~= "on" and s or nil, w)
    end
    lines[#lines + 1] = ui.row(w, spec, cols)
  end
  if #lines == 0 then
    local text = #all > 0 and " No key does anything now: a shows them all" or " No keys are registered"
    lines[1] = { text, hl = "NimblePanelDim" }
  end
  return lines
end

M.keys = {
  a = {
    desc = function(ctx)
      return ctx.state.all and "active only" or "all keys"
    end,
    fn = function(ctx)
      ctx.state.all = not ctx.state.all
      ctx.message(ctx.state.all and "Every key, marked when it does nothing now" or "Only the keys that work now")
    end,
  },
}
M.footer = { "a" }

return M
