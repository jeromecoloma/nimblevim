-- The Modules tab: every module under its group, Space to switch it, the details of the row beside.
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

-- A language module's file-type icon, beside its name wherever the panel lists it.
M.icons = {
  ["lang.php"] = "file.php",
  ["lang.web"] = "file.js",
  ["lang.python"] = "file.python",
  ["lang.dart"] = "file.dart",
  ["lang.rust"] = "file.rust",
  ["lang.markdown"] = "file.markdown",
  ["lang.data"] = "file.docker",
  ["lang.shell"] = "file.shell",
  ["lang.lua"] = "file.lua",
}

-- The module's name as pieces, after its icon when it has one.
function M.name_pieces(id, hl)
  local mod = modules.get(id)
  local out = {}
  if M.icons[id] then
    out[1] = ui.icon(M.icons[id])
  end
  out[#out + 1] = { mod and mod.name or id, hl }
  return out
end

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

local function count(n, one, many)
  return ("%d %s"):format(n, n == 1 and one or many)
end

-- A checkbox and the name, with the state at the right when it is not plain on. Narrow: the key
-- count there, or an open chevron on the row whose details are open.
-- The state as the list shows it, short enough to leave the longest name whole: the dot already
-- says on or off, the details say the rest. Nothing for a module that is simply on.
M.short = {
  ["on, needed"] = { "needed", "NimblePanelDim" },
  ["on after restart"] = { "restart", "NimblePanelPending" },
  ["off after restart"] = { "restart", "NimblePanelPending" },
  ["off"] = { "off", "NimblePanelDim" },
}

local function row(ctx, mod, s)
  local labels = M.key_labels(mod)
  local item = { id = mod.id }
  local right
  if ctx.narrow and ctx.is_open(item) then
    right = { ui.icon("chevron.open") }
  elseif M.short[s] then
    right = { M.short[s] }
  elseif ctx.narrow and #labels > 0 then
    right = { { count(#labels, "key", "keys"), "NimblePanelDim" } }
  end
  local line = { ui.check(checked(s)) }
  vim.list_extend(line, M.name_pieces(mod.id, s == "off" and "NimblePanelDim" or nil))
  line.right = right
  line.item = item
  line.search = table.concat({ mod.name, mod.id, mod.group, table.concat(labels, " ") }, " ")
  return line
end

local function list(ctx)
  local snap = restart.snapshot()
  local lines = {}
  for _, g in ipairs(M.grouped()) do
    local on = 0
    for _, mod in ipairs(g.list) do
      on = on + (checked(restart.module_state(mod.id, snap)) and 1 or 0)
    end
    ui.section(lines, g.name, ("%d of %d on"):format(on, #g.list), ctx.width)
    for _, mod in ipairs(g.list) do
      lines[#lines + 1] = row(ctx, mod, restart.module_state(mod.id, snap))
    end
  end
  return lines
end

function M.summary()
  local snap = restart.snapshot()
  local all, on = modules.all(), 0
  for _, mod in ipairs(all) do
    on = on + (checked(restart.module_state(mod.id, snap)) and 1 or 0)
  end
  return ("%d of %d on"):format(on, #all)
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

-- The keys the registry took, with "(not built yet)" on the ones nothing is behind.
local function key_rows(mod, w, indent)
  local built = {}
  for _, key in ipairs(mod.keys or {}) do
    if type(key) == "table" and type(key[2]) == "string" and (key[3] ~= nil or key.builtin) then
      built[key[2]] = true
    end
  end
  local out = {}
  for _, r in ipairs(require("nimblevim.panel.keys").registry(mod.id)) do
    out[#out + 1] = {
      { indent },
      { ui.pad(r.label, w), "NimblePanelKey" },
      { r.desc, not built[r.lhs] and "NimblePanelDim" or nil },
      { built[r.lhs] and "" or "  (not built yet)", "NimblePanelDim" },
    }
  end
  return out
end

local LABEL_W = 14

local function settings_of(id)
  local settings = require("nimblevim.panel.settings")
  local group = vim.iter(settings.groups()):find(function(g)
    return g.id == id
  end)
  local out = {}
  if group then
    local values = modules.settings(id)
    for _, st in ipairs(group.settings) do
      local value = values[st.key]
      out[#out + 1] = {
        { settings.label(st.key, st.def) .. "  " },
        { settings.show(value), "NimblePanelValue" },
        { vim.deep_equal(value, st.def.default) and "  (default)" or "", "NimblePanelDim" },
      }
    end
  end
  return out
end

-- The details: name and state, what it is, its keys, what it needs, installs and sets, its plugins.
function M.details(_, item)
  local id = type(item) == "table" and item.id
  local mod = id and modules.get(id)
  if not mod then
    return {}
  end
  local s = restart.module_state(id)
  local on = checked(s)
  local lines = {
    {
      { mod.name, "NimblePanelHeading" },
      right = { ui.check(on), { s, STATE_HL[s] } },
    },
    { ("%s · %s · %s by default"):format(mod.id, mod.group, mod.default and "on" or "off"), hl = "NimblePanelDim" },
  }
  local about = mod.desc or mod.description
  if type(about) == "string" and about ~= "" then
    lines[#lines + 1] = { about, hl = "NimblePanelDim" }
  end
  local keys = key_rows(mod, LABEL_W, ui.INDENT)
  lines[#lines + 1] = ""
  lines[#lines + 1] = ui.title("Keys", #keys)
  vim.list_extend(lines, keys)

  lines[#lines + 1] = ""
  local needs = {}
  for _, need in ipairs(mod.needs or {}) do
    local other = modules.get(need)
    local ns = other and restart.module_state(need) or "unknown"
    needs[#needs + 1] = (other and other.name or need) .. (ns ~= "on" and (" (" .. ns .. ")") or "")
  end
  lines[#lines + 1] = ui.field("Needs", LABEL_W, #needs > 0 and table.concat(needs, ", ") or "nothing else")
  local by = modules.running(id) and modules.needed_by(id) or {}
  if #by > 0 then
    lines[#lines + 1] = ui.field("Needed by", LABEL_W, names(by))
  end
  local tools = mod.tools or {}
  lines[#lines + 1] = ui.field("Installs", LABEL_W, #tools > 0 and table.concat(tools, ", ") or "no tools")
  local settings = settings_of(id)
  if #settings == 0 then
    lines[#lines + 1] = ui.field("Settings", LABEL_W, "none")
  end
  for i, st in ipairs(settings) do
    lines[#lines + 1] = ui.field(i == 1 and "Settings" or "", LABEL_W, st)
  end

  local plugins = plugin_names(mod)
  lines[#lines + 1] = ""
  lines[#lines + 1] = ui.title("Plugins", #plugins)
  if #plugins == 0 then
    lines[#lines + 1] = { { ui.INDENT }, { "none", "NimblePanelDim" } }
  end
  for _, p in ipairs(plugins) do
    lines[#lines + 1] = { { ui.INDENT }, { p, "NimblePanelDim" } }
  end
  return lines
end

-- The details under the row, when the panel is narrow: shorter, one line for the rest.
function M.inline(_, item)
  local id = type(item) == "table" and item.id
  local mod = id and modules.get(id)
  if not mod then
    return {}
  end
  local lines = {
    { ("%s · %s by default"):format(mod.id, mod.default and "on" or "off"), hl = "NimblePanelDim" },
  }
  local about = mod.desc or mod.description
  if type(about) == "string" and about ~= "" then
    lines[#lines + 1] = { about, hl = "NimblePanelDim" }
  end
  vim.list_extend(lines, key_rows(mod, LABEL_W, ""))
  local needs = vim.tbl_map(name_of, mod.needs or {})
  local tools = mod.tools or {}
  lines[#lines + 1] = {
    table.concat({
      "needs " .. (#needs > 0 and table.concat(needs, ", ") or "nothing else"),
      "installs " .. (#tools > 0 and table.concat(tools, ", ") or "no tools"),
      count(#plugin_names(mod), "plugin", "plugins"),
    }, " · "),
    hl = "NimblePanelDim",
  }
  return lines
end

M.list_width = 50
M.render = list

local function module_id(_, item)
  return type(item) == "table" and item.id or nil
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

function M.keys()
  return {
    ["<Space>"] = { desc = "toggle", fn = M.toggle, saves = true },
    d = { desc = "default", fn = M.reset, saves = true },
    s = {
      desc = "settings",
      fn = function(c, item)
        local id = module_id(c, item)
        if id then
          c.switch("settings", id)
        end
      end,
    },
  }
end

function M.footer(ctx)
  if ctx.narrow then
    return { "<Space>", "<CR>", "s", "/", "[" }
  end
  return { "<Space>", "s", "d", "/", "[", "<C-d>" }
end

return M
