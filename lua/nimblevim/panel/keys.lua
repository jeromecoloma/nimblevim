-- The Keys tab: every key in the key registry, under its owner, marked when it does nothing now.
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

-- The registry's rows, one per key and owner with its modes together, each with its status:
-- "" (does its job), "Neovim's own", "not built yet", "replaced by yours", "replaces a key" (yours),
-- "not set", or the module's state when that is not plain on: "off", "off after restart",
-- "on after restart".
function M.rows()
  local by_owner, seen = {}, {}
  for _, r in ipairs(keys.list()) do
    local list = by_owner[r.owner]
    if not list then
      list = {}
      by_owner[r.owner] = list
      seen[r.owner] = true
    end
    local last = list[#list]
    if last and last.lhs == r.lhs and last.desc == r.desc and last.set == r.set and last.builtin == r.builtin then
      last.modes[#last.modes + 1] = r.mode
    else
      list[#list + 1] =
        { owner = r.owner, lhs = r.lhs, desc = r.desc, set = r.set, builtin = r.builtin, modes = { r.mode } }
    end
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
      if owner == "user" then
        status = r.set and "" or "not set"
      elseif s == "off" or s == "on after restart" then
        status = s
      elseif r.builtin then
        status = "Neovim's own"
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
      r.active = status == "" or status == "Neovim's own" or status == "off after restart"
      r.label = ui.label(r.lhs)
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

function M.render(ctx)
  local rows, states = M.rows()
  local w = ctx.width
  local mode_w = w >= 70 and 16 or 0
  local lines, owner = {}, nil
  for _, r in ipairs(rows) do
    if r.owner ~= owner then
      owner = r.owner
      local s = states[owner]
      ui.section(lines, owner_name(owner), s ~= "on" and s or nil, w)
    end
    local dim = not r.active
    lines[#lines + 1] = ui.row(w, {
      name = r.label,
      name_w = 16,
      name_hl = dim and "NimblePanelOff" or "NimblePanelKey",
      detail = {
        { mode_w > 0 and ui.pad(ui.modes(r.modes), mode_w) .. "  " or "", "NimblePanelDim" },
        { r.desc, dim and "NimblePanelOff" or nil },
      },
      state = r.status,
      state_hl = STATUS_HL[r.status] or (dim and "NimblePanelOff" or "NimblePanelDim"),
      item = { id = table.concat({ r.owner, r.lhs, r.desc }, "\n"), owner = r.owner, lhs = r.lhs },
      search = table.concat({ r.label, r.lhs, r.desc, owner_name(r.owner) }, " "),
    })
  end
  if #lines == 0 then
    lines[1] = { " No keys are registered", hl = "NimblePanelDim" }
  end
  return lines
end

M.keys = {}
M.footer = {}

return M
