-- The Health tab: missing tools and programs, plugin updates, plugins gone quiet upstream, and
-- Nimble Vim's own checks. The checks live in nimblevim.health, shared with :checkhealth nimblevim.
local health = require("nimblevim.health")
local ui = require("nimblevim.panel.ui")

local M = { id = "health", title = "Health" }

local LEVEL_HL = {
  ok = "NimblePanelOn",
  info = "NimblePanelDim",
  busy = "NimblePanelLive",
  warn = "NimblePanelWarn",
  error = "NimblePanelWarn",
}

local current -- ctx of the open panel, for redraws when background results arrive
local queued = false
local was_checking = false
local asked -- the tool i was pressed on, until Mason is done with it

health.listen(function()
  if queued or not current then
    return
  end
  queued = true
  vim.defer_fn(function()
    queued = false
    local panel = require("nimblevim.panel")
    if not (current and panel.is_open() and panel.info().tab == M.id) then
      return
    end
    local u = health.updates_state()
    if was_checking and u.state == "done" then
      local n = #u.names
      current.message(
        n == 0 and "Every plugin is up to date" or ("%d plugin%s can be updated"):format(n, n == 1 and "" or "s")
      )
    end
    was_checking = u.state == "running"
    local s = asked and health.tool_state(asked)
    if s == "installed" then
      current.message(asked .. " is installed")
      asked = nil
    elseif s == "failed" then
      current.message("Mason could not install " .. asked .. ": :MasonLog says why", "warn")
      asked = nil
    end
    current.redraw()
  end, 30)
end)

local function row(r, hl)
  return {
    { r.name, r.level == "info" and "NimblePanelDim" or nil },
    right = { { r.status or "", hl or LEVEL_HL[r.level] } },
    item = { id = r.id, row = r },
    search = table.concat({ r.status or "", r.name, r.todo or "", r.text or "" }, " "),
  }
end

local KIND = {
  tool = "A tool Mason installs",
  program = "A program on your PATH",
  quiet = "A plugin with no upstream commit in over a year",
  update = "A plugin with an update",
  updates = "Plugin updates",
}

local LABEL_W = 12

-- The details of a check: its status, what kind of thing it is, what for, what to do.
function M.details(_, item)
  local r = type(item) == "table" and item.row
  if not r then
    return {}
  end
  local lines = {
    { { r.name, "NimblePanelHeading" }, right = { { r.status or "", LEVEL_HL[r.level] } } },
    { KIND[r.kind] or "A Nimble Vim check", hl = "NimblePanelDim" },
    "",
  }
  if r.text and r.text ~= "" then
    lines[#lines + 1] = ui.field(r.kind == "tool" and "Used by" or "About", LABEL_W, r.text)
  end
  if r.path then
    lines[#lines + 1] = ui.field("Found at", LABEL_W, r.path)
  end
  local todo = r.todo or r.advice
  if todo and todo ~= "" then
    lines[#lines + 1] = ui.field("What to do", LABEL_W, todo)
  end
  return lines
end

-- "N things to look at", or "all good".
function M.summary(ctx)
  local n = ctx.state.look or 0
  if n == 0 then
    return "all good", "NimblePanelOn"
  end
  return ("%d thing%s to look at"):format(n, n == 1 and "" or "s"), "NimblePanelWarn"
end

M.list_width = 60

local cols = 80 -- body width of the current render

local function heading(lines, title, summary)
  ui.section(lines, title, summary, cols)
end

local function note(lines, text)
  lines[#lines + 1] = { ui.trunc(text, cols), hl = "NimblePanelDim" }
end

local function counts(rows)
  local by, order = {}, {}
  for _, r in ipairs(rows) do
    if not by[r.status] then
      by[r.status] = 0
      order[#order + 1] = r.status
    end
    by[r.status] = by[r.status] + 1
  end
  local rank = { installed = 1, found = 1, installing = 2, failed = 3, missing = 4 }
  table.sort(order, function(a, b)
    return (rank[a] or 5) < (rank[b] or 5)
  end)
  return table.concat(
    vim.tbl_map(function(s)
      return by[s] .. " " .. s
    end, order),
    ", "
  )
end

local function scan(ctx)
  ctx.state.plugins = health.plugins()
  if ctx.state.plugins then
    health.scan(ctx.state.plugins)
  end
end

function M.render(ctx)
  current = ctx
  local st = ctx.state
  if not st.checked then
    st.checked = true
    st.programs = health.programs_check()
    st.nimble = health.nimble()
    scan(ctx)
  end
  local width = ctx.width
  cols = width
  local lines = {}

  local tools = health.tools()
  st.installable = vim.iter(tools):any(function(r)
    return r.installable
  end)
  heading(lines, "TOOLS", counts(tools))
  if #tools == 0 then
    note(lines, "No running module installs tools.")
  end
  for _, r in ipairs(tools) do
    lines[#lines + 1] = row(r)
  end

  heading(lines, "PROGRAMS ON YOUR PATH", counts(st.programs))
  for _, r in ipairs(st.programs) do
    lines[#lines + 1] = row(r)
  end

  heading(lines, "PLUGIN UPDATES")
  st.updates = 0
  for _, r in ipairs(health.updates()) do
    if r.kind == "update" then
      st.updates = st.updates + 1
    end
    lines[#lines + 1] = row(r)
  end

  local plugins = st.plugins
  if not plugins then
    heading(lines, "GONE QUIET")
    note(lines, "lazy.nvim is not loaded.")
  else
    local quiet = health.quiet(plugins)
    local done, total = health.scan_progress()
    local summary = ("%d of %d plugins: no upstream commit in over a year"):format(#quiet, #plugins)
    if health.scanning() then
      summary = ("reading the plugins' history: %d of %d"):format(done, total)
    end
    heading(lines, "GONE QUIET", summary)
    if #quiet > 0 then
      local due = vim.iter(quiet):any(function(r)
        return not r.kept
      end)
      note(
        lines,
        (due and "Due for replacement before version 1." or "Each one is kept on purpose.")
          .. " Dates as of the last download."
      )
    elseif not health.scanning() then
      note(lines, "None.")
    end
    for _, r in ipairs(quiet) do
      lines[#lines + 1] = row(r, "NimblePanelPending")
    end
  end

  heading(lines, "NIMBLE VIM")
  for _, r in ipairs(st.nimble) do
    lines[#lines + 1] = row(r)
  end
  st.look = 0
  for _, line in ipairs(lines) do
    local r = line.item and line.item.row
    if r and r.kind ~= "quiet" and (r.level == "warn" or r.level == "error") then
      st.look = st.look + 1
    end
  end
  return lines
end

local function install(ctx, item)
  local r = type(item) == "table" and item.row
  if not (r and r.kind == "tool") then
    return ctx.message("Put the cursor on a missing tool, then press i")
  end
  if r.status == "installed" or r.status == "installing" then
    return ctx.message(r.tool .. " is " .. r.status)
  end
  local ok, why = health.install(r.tool)
  if not ok then
    return ctx.message(why, "warn")
  end
  asked = r.tool
  ctx.message("Installing " .. r.tool .. " with Mason…")
end

local function check(ctx)
  local ok, why = health.check_updates()
  if not ok then
    return ctx.message(why, "warn")
  end
  was_checking = true
  ctx.message("Checking for plugin updates…")
end

local function update_all(ctx)
  if vim.fn.exists(":Lazy") ~= 2 then
    return ctx.message("lazy.nvim is not loaded", "warn")
  end
  ctx.close()
  vim.cmd("Lazy update")
end

local function again(ctx)
  ctx.state.checked = nil
  ctx.message("Checked again")
end

M.keys = {
  i = {
    desc = function(ctx)
      local item = ctx.item()
      return type(item) == "table" and item.row and item.row.installable and "install" or nil
    end,
    fn = install,
  },
  u = {
    desc = function()
      return health.updates_state().state ~= "running" and "check updates" or nil
    end,
    fn = check,
  },
  U = {
    desc = function(ctx)
      return (ctx.state.updates or 0) > 0 and "update all" or nil
    end,
    fn = update_all,
  },
  r = { desc = "check again", fn = again },
}

M.footer = { "i", "u", "U", "r", "/" }

return M
