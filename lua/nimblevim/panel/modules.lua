-- The Modules tab: every module under its group, Space to switch it, Enter for details.
local modules = require("nimblevim.modules")
local restart = require("nimblevim.panel.restart")
local ui = require("nimblevim.panel.ui")

local M = { id = "modules", title = "Modules" }

-- The plan's groups and order. Modules it does not list come after, by name.
M.groups = { "Editor", "Languages", "Git", "Look", "Tools", "AI" }
M.order = {
  "editor.finder",
  "editor.tree",
  "editor.syntax",
  "editor.lsp",
  "editor.format",
  "editor.completion",
  "editor.editing",
  "editor.jump",
  "editor.multicursor",
  "editor.buffers",
  "editor.session",
  "editor.terminal",
  "editor.outline",
  "editor.remote-copy",
  "keys.mac-option",
  "lang.php",
  "lang.web",
  "lang.python",
  "lang.dart",
  "lang.rust",
  "lang.markdown",
  "lang.data",
  "lang.shell",
  "lang.lua",
  "git.signs",
  "git.fugitive",
  "git.diffview",
  "ui.statusline",
  "ui.dashboard",
  "ui.indent",
  "ui.messages",
  "ui.breadcrumbs",
  "ui.scrollbar",
  "ui.colorizer",
  "ui.rainbow",
  "ui.illuminate",
  "tools.repl",
  "tools.test",
  "tools.php-refactor",
  "tools.diagnostics-list",
  "tools.markdown-render",
  "tools.tag-jump",
  "ai.sidekick",
  "ai.copilot",
  "ai.claudecode",
}

-- { { name = "Editor", list = { mod, ... } }, ... } in the plan's order.
function M.grouped()
  local rank = {}
  for i, id in ipairs(M.order) do
    rank[id] = i
  end
  local by_group, names = {}, {}
  for _, mod in ipairs(modules.all()) do
    if not by_group[mod.group] then
      by_group[mod.group] = {}
      names[#names + 1] = mod.group
    end
    table.insert(by_group[mod.group], mod)
  end
  local grank = {}
  for i, g in ipairs(M.groups) do
    grank[g] = i
  end
  table.sort(names, function(a, b)
    local ra, rb = grank[a] or math.huge, grank[b] or math.huge
    if ra ~= rb then
      return ra < rb
    end
    return a < b
  end)
  local out = {}
  for _, g in ipairs(names) do
    local list = by_group[g]
    table.sort(list, function(a, b)
      local ra, rb = rank[a.id] or math.huge, rank[b.id] or math.huge
      if ra ~= rb then
        return ra < rb
      end
      return a.name < b.name
    end)
    out[#out + 1] = { name = g, list = list }
  end
  return out
end

-- A module's keys as labels, one per key, in the order declared: the keys the registry took, as
-- the Keys tab names them.
function M.key_labels(mod)
  local out, seen = {}, {}
  for _, r in ipairs(require("nimblevim.panel.keys").registry(mod.id)) do
    if not seen[r.label] then
      seen[r.label] = true
      out[#out + 1] = r.label
    end
  end
  return out
end

-- As many labels as fit in w cells, then "+N" for the rest.
local function fit(labels, w)
  local keys = ""
  for i, label in ipairs(labels) do
    local more = i < #labels and ("  +" .. (#labels - i)) or ""
    local next_keys = keys == "" and label or (keys .. "  " .. label)
    if ui.width(next_keys .. more) > w then
      return keys == "" and "+" .. #labels or (keys .. "  +" .. (#labels - i + 1))
    end
    keys = next_keys
  end
  return keys
end

local STATE_HL = {
  ["on"] = "NimblePanelOn",
  ["on, needed"] = "NimblePanelOn",
  ["on, live"] = "NimblePanelLive",
  ["on after restart"] = "NimblePanelPending",
  ["off after restart"] = "NimblePanelPending",
  ["off"] = "NimblePanelOff",
}

local function checked(s)
  return vim.startswith(s, "on")
end

local function name_of(id)
  local mod = modules.get(id)
  return mod and mod.name or id
end

local function names(ids)
  return table.concat(vim.tbl_map(name_of, ids), ", ")
end

local function row(mod, s)
  local labels = M.key_labels(mod)
  local hl = STATE_HL[s] or "NimblePanelOff"
  return {
    lead = { checked(s) and "[x] " or "[ ] ", hl },
    name = mod.name,
    name_hl = s == "off" and "NimblePanelDim" or nil,
    detail = function(w)
      if #labels == 0 and mod.desc then
        return { { mod.desc, "NimblePanelDim" } }
      end
      return { { fit(labels, w), "NimblePanelKey" } }
    end,
    state = s,
    state_hl = hl,
    item = { id = mod.id },
    search = table.concat({ mod.name, mod.id, mod.group, table.concat(labels, " ") }, " "),
  }
end

local function list(ctx)
  local snap = restart.snapshot()
  local lines = {}
  for _, g in ipairs(M.grouped()) do
    ui.section(lines, g.name, nil, ctx.width)
    for _, mod in ipairs(g.list) do
      lines[#lines + 1] = { row = row(mod, restart.module_state(mod.id, snap)) }
    end
  end
  return ui.rows(ctx.width, lines)
end

local function plugin_names(mod)
  if not mod.plugins then
    return {}
  end
  local ok, specs = pcall(mod.plugins, modules.settings(mod.id))
  if not ok or type(specs) ~= "table" then
    return {}
  end
  if type(specs[1]) == "string" and #specs == 1 or specs.dir or specs.url then
    specs = { specs }
  end
  local out, seen = {}, {}
  local function add(s)
    local name = type(s) == "string" and s or (type(s) == "table" and (s[1] or s.name or s.url or s.dir))
    -- A virtual spec (editor.session's) downloads nothing.
    if type(s) == "table" and s.virtual then
      name = nil
    end
    if type(name) == "string" and not seen[name] then
      seen[name] = true
      out[#out + 1] = name
    end
    if type(s) == "table" and type(s.dependencies) == "table" then
      for _, d in ipairs(s.dependencies) do
        add(d)
      end
    elseif type(s) == "table" and type(s.dependencies) == "string" then
      add(s.dependencies)
    end
  end
  for _, s in ipairs(specs) do
    add(s)
  end
  return out
end

local function details(ctx, id)
  local mod = modules.get(id)
  if not mod then
    return { { " Unknown module " .. tostring(id), hl = "NimblePanelWarn" } }
  end
  local s = restart.module_state(id)
  local lines = {}
  local n = 0
  local function add(line)
    n = n + 1
    if type(line) == "string" then
      line = { line }
    end
    line.item = { id = "detail:" .. n, module = id }
    lines[#lines + 1] = line
  end
  local function heading(text)
    add({ "" })
    add({ " " .. text, hl = "NimblePanelHeading" })
  end
  add({ { " " .. mod.name, "NimblePanelHeading" }, { "   " .. s, STATE_HL[s] } })
  add({
    ("   %s, in %s, %s by default"):format(mod.id, mod.group, mod.default and "on" or "off"),
    hl = "NimblePanelDim",
  })
  local about = mod.desc or mod.description
  if type(about) == "string" and about ~= "" then
    add("   " .. about)
  end

  heading("Needs")
  if #(mod.needs or {}) == 0 then
    add({ "   nothing else", hl = "NimblePanelDim" })
  end
  local needs = {}
  for _, need in ipairs(mod.needs or {}) do
    local other = modules.get(need)
    local ns = other and restart.module_state(need) or "unknown"
    needs[#needs + 1] = { row = { name = other and other.name or need, state = ns, state_hl = STATE_HL[ns] } }
  end
  for _, line in ipairs(ui.rows(ctx.width, needs)) do
    add(line)
  end
  local by = modules.running(id) and modules.needed_by(id) or {}
  if #by > 0 then
    add({ "   needed by " .. names(by), hl = "NimblePanelDim" })
  end

  heading("Tools it installs")
  add({
    "   " .. (#(mod.tools or {}) > 0 and table.concat(mod.tools, ", ") or "none"),
    hl = #(mod.tools or {}) == 0 and "NimblePanelDim" or nil,
  })

  heading("Keys")
  local registered = require("nimblevim.panel.keys").registry(id)
  if #registered == 0 then
    add({ "   none", hl = "NimblePanelDim" })
  end
  local built = {}
  for _, key in ipairs(mod.keys or {}) do
    if type(key) == "table" and type(key[2]) == "string" and (key[3] ~= nil or key.builtin) then
      built[key[2]] = true
    end
  end
  local label_w, mode_w = 0, 0
  for _, r in ipairs(registered) do
    label_w = math.max(label_w, ui.width(r.label))
    mode_w = math.max(mode_w, ui.width(ui.modes(r.modes)))
  end
  for _, r in ipairs(registered) do
    add({
      { "   " .. ui.pad(r.label, label_w) .. "  ", "NimblePanelKey" },
      { ui.pad(ui.modes(r.modes), mode_w) .. "  ", "NimblePanelDim" },
      { r.desc },
      { built[r.lhs] and "" or "  (not built yet)", "NimblePanelOff" },
    })
  end

  heading("Plugins")
  local plugins = plugin_names(mod)
  if #plugins == 0 then
    add({ "   none", hl = "NimblePanelDim" })
  end
  for _, p in ipairs(plugins) do
    add("   " .. p)
  end

  local settings = require("nimblevim.panel.settings")
  local group = vim.iter(settings.groups()):find(function(g)
    return g.id == id
  end)
  if group then
    heading("Settings")
    local values = modules.settings(id)
    for _, st in ipairs(group.settings) do
      local value = values[st.key]
      add({
        { "   " .. settings.label(st.key, st.def) .. ": " },
        { settings.show(value), "NimblePanelKey" },
        { vim.deep_equal(value, st.def.default) and "  (default)" or "", "NimblePanelDim" },
      })
    end
  end
  return lines
end

function M.render(ctx)
  if ctx.state.detail then
    return details(ctx, ctx.state.detail), { filter = false }
  end
  return list(ctx)
end

local function module_id(ctx, item)
  return ctx.state.detail or (type(item) == "table" and item.module or (item and item.id))
end

-- Space: on goes through modules.enable now; off is marked and waits for a restart.
function M.toggle(ctx, item)
  local id = module_id(ctx, item)
  local mod = id and modules.get(id)
  if not mod then
    return
  end
  local s = restart.module_state(id)
  if checked(s) then
    local by = modules.needed_by(id)
    if #by > 0 then
      return ctx.message(mod.name .. " stays on: needed by " .. names(by), "warn")
    end
    if not modules.is_on(id) then
      return ctx.message(mod.name .. " is on only because another module needs it", "warn")
    end
    if not modules.disable(id) then
      return ctx.message(mod.name .. " could not be saved as off", "warn")
    end
    restart.record(id, nil)
    return ctx.message(mod.name .. " is off after restart. " .. restart.how())
  end
  ctx.message("Switching on " .. mod.name .. "…")
  ctx.redraw()
  local r = modules.enable(id)
  restart.record(id, r)
  local text = r.message:gsub("^" .. vim.pesc(id), mod.name)
  if r.ok and not r.live then
    local why = r.message:match("%((.*)%)$")
    text = mod.name .. " is on after restart. " .. restart.how() .. (why and " (" .. why .. ")" or "")
  end
  ctx.message(text, (r.ok and r.live) and "info" or "warn")
end

local function default_differs(id)
  local mod = id and modules.get(id)
  return mod and checked(restart.module_state(id)) ~= mod.default
end

-- d: back to the module's default, on or off.
function M.reset(ctx, item)
  local id = module_id(ctx, item)
  local mod = id and modules.get(id)
  if not mod then
    return
  end
  if not default_differs(id) then
    return ctx.message(("%s is already at its default (%s)"):format(mod.name, mod.default and "on" or "off"))
  end
  M.toggle(ctx, item)
end

local function has_settings(id)
  local mod = id and modules.get(id)
  return mod and type(mod.settings) == "table" and next(mod.settings) ~= nil
end

local function back(ctx)
  local id = ctx.state.detail
  ctx.state.detail = nil
  ctx.select(function(item)
    return item.id == id
  end)
end

function M.keys(ctx)
  local keys = {
    ["<Space>"] = { desc = "toggle", fn = M.toggle, saves = true },
    d = {
      desc = function(c)
        return default_differs(module_id(c, c.item())) and "default" or nil
      end,
      fn = M.reset,
      saves = true,
    },
    s = {
      desc = function(c)
        return has_settings(module_id(c, c.item())) and "settings" or nil
      end,
      fn = function(c, item)
        local id = module_id(c, item)
        if id then
          c.switch("settings", id)
        end
      end,
    },
  }
  if ctx.state.detail then
    local b = { desc = "back", fn = back }
    keys["<CR>"], keys.q, keys["<BS>"], keys["<Esc>"] = { fn = back }, { fn = back }, { fn = back }, b
    keys["/"] = { fn = function() end }
  else
    keys["<CR>"] = {
      desc = "details",
      fn = function(c, item)
        if type(item) == "table" and item.id then
          c.state.detail = item.id
        end
      end,
    }
  end
  return keys
end

function M.footer(ctx)
  if ctx.state.detail then
    return { "<Space>", "s", "d", "<Esc>" }
  end
  return { "<Space>", "<CR>", "s", "d" }
end

return M
