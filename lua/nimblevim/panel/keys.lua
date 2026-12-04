-- The Keys tab: every active key in the key registry, under its owner; "a" shows the inactive ones
-- too, marked.
local keys = require("nimblevim.keys")
local icons = require("nimblevim.ui.icons")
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
  [""] = "NimblePanelDim",
  ["replaces a key"] = "NimblePanelLive",
  ["off after restart"] = "NimblePanelPending",
  ["on after restart"] = "NimblePanelPending",
}

local LABEL_W = 12

-- The tag at the right of a row: its modes unless only normal, and its status.
local function tag(r)
  local parts = {}
  local modes = ui.modes(r.modes)
  if modes ~= "normal" then
    parts[#parts + 1] = modes
  end
  if r.status ~= "" then
    parts[#parts + 1] = r.status
  end
  return table.concat(parts, " · ")
end

local function item_of(r)
  return { id = table.concat({ r.owner, r.lhs, r.raw_desc }, "\n"), owner = r.owner, lhs = r.lhs }
end

local function label_cell(label)
  return ui.width(label) < LABEL_W and ui.pad(label, LABEL_W) or (label .. " ")
end

-- Active keys only, unless ctx.state.all ("a" switches).
function M.render(ctx)
  local all, states = M.rows()
  local rows = ctx.state.all and all or vim.tbl_filter(function(r)
    return r.active
  end, all)
  local count = {}
  for _, r in ipairs(rows) do
    count[r.owner] = (count[r.owner] or 0) + 1
  end
  local lines, owner = {}, nil
  for _, r in ipairs(rows) do
    if r.owner ~= owner then
      owner = r.owner
      local s = states[owner]
      local summary = ("%d key%s"):format(count[owner], count[owner] == 1 and "" or "s")
      if owner == "core" then
        summary = summary .. ", always on"
      end
      local mod = modules.get(owner)
      ui.section(lines, owner_name(owner), s ~= "on" and s or summary, ctx.width, mod and icons.heading(mod.group))
    end
    local dim = not r.active
    lines[#lines + 1] = {
      { ui.INDENT },
      { label_cell(r.label), dim and "NimblePanelOff" or "NimblePanelKey" },
      { r.desc, dim and "NimblePanelOff" or nil },
      right = { { tag(r), STATUS_HL[r.status] or "NimblePanelDim", r.status == "" and "NimblePanelSelPlain" or nil } },
      item = item_of(r),
      search = table.concat({ r.label, r.lhs, r.desc, owner_name(r.owner) }, " "),
    }
  end
  if #lines == 0 then
    local text = #all > 0 and "No key does anything now: a shows them all" or "No keys are registered"
    lines[1] = { text, hl = "NimblePanelDim" }
  end
  return lines
end

local WORKS = {
  [""] = "yes, nothing of yours replaces it",
  ["replaced by yours"] = "no, a key of yours replaces it",
  ["not built yet"] = "not built yet",
  ["not set"] = "no, nothing is behind it",
  ["off"] = "no, its module is off",
  ["off after restart"] = "until a restart",
  ["on after restart"] = "after a restart",
}

local DETAIL_W = 14

-- The details of a key: what it does, its modes, where it comes from, whether it works.
function M.details(_, item)
  if type(item) ~= "table" then
    return {}
  end
  local all, states = M.rows()
  local r = vim.iter(all):find(function(row)
    return item_of(row).id == item.id
  end)
  if not r then
    return {}
  end
  local lines = {
    { r.label, hl = "NimbleKey" },
    { r.desc },
    "",
    ui.field("Mode", DETAIL_W, ui.modes(r.modes)),
  }
  local s = states[r.owner]
  local from = { { owner_name(r.owner) } }
  if r.owner ~= "core" and r.owner ~= "user" then
    local on = vim.startswith(s, "on")
    vim.list_extend(from, { { "  " }, ui.check(on), { s, on and "NimblePanelOn" or "NimblePanelDim" } })
  end
  lines[#lines + 1] = ui.field("From", DETAIL_W, from)
  local works = WORKS[r.status]
  if not works and r.status == "replaces a key" then
    local instead = r.desc:match("%((instead of the .-)%)$")
    works = instead and ("yes, " .. instead) or "yes"
  elseif not works then
    works = "yes, " .. r.status .. " key"
  end
  lines[#lines + 1] = ui.field("Works", DETAIL_W, works)
  local others = vim.tbl_filter(function(o)
    return o.owner == r.owner and o ~= r
  end, all)
  if #others > 0 then
    lines[#lines + 1] = ""
    lines[#lines + 1] = ui.title("More from " .. owner_name(r.owner), #others)
    for _, o in ipairs(others) do
      lines[#lines + 1] = { { ui.INDENT }, { ui.pad(o.label, DETAIL_W), "NimblePanelKey" }, { o.desc }, cut = true }
    end
  end
  return lines
end

function M.summary(ctx)
  return ctx.state.all and "every key, working or not" or "keys that work now"
end

M.list_width = 80
M.list_min = 44
M.placeholder = "type a key or what it does"
M.more = "more"
M.scroll = "list"

M.keys = {
  ["<CR>"] = {
    desc = "go to its module",
    fn = function(ctx, item)
      if type(item) ~= "table" then
        return
      end
      if not modules.get(item.owner) then
        return ctx.message(owner_name(item.owner) .. " keys belong to no module")
      end
      local owner = item.owner
      ctx.select(function(it)
        return it.id == owner
      end)
      ctx.switch("modules")
    end,
  },
  a = {
    desc = function(ctx)
      return ctx.state.all and "only keys that work" or "every key, working or not"
    end,
    fn = function(ctx)
      ctx.state.all = not ctx.state.all
      ctx.message(ctx.state.all and "Every key, marked when it does nothing now" or "Only the keys that work now")
    end,
  },
}
M.footer = { "<CR>", "a", "/", "[" }

return M
