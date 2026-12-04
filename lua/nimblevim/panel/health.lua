-- The Health tab: missing tools and programs, plugin updates, plugins gone quiet upstream, and
-- Nimble Vim's own checks, grouped by need: what needs a look, what is all good, what is worth
-- knowing. The checks live in nimblevim.health, shared with :checkhealth nimblevim.
local health = require("nimblevim.health")
local icons = require("nimblevim.ui.icons")
local ui = require("nimblevim.panel.ui")

local M = { id = "health", title = "Health" }

-- A status's icon, and the colour of its text: the status colour, muted for what is only worth
-- knowing.
local STATUS = {
  ok = { "diagnostic.ok" },
  info = { "diagnostic.info", "NimblePanelDim" },
  busy = { "mark.running" },
  warn = { "diagnostic.warning" },
  error = { "diagnostic.error" },
}

-- The mark of a row inside a section: found or installed, else missing, else its status icon.
local MARK = { ok = "mark.present", info = "mark.absent" }

local function text_hl(lv)
  local s = STATUS[lv] or STATUS.info
  return s[2] or icons.get(s[1]).hl
end

local function status(lv, text)
  return { ui.icon((STATUS[lv] or STATUS.info)[1]), { text or "", text_hl(lv) } }
end

local function mark(lv)
  return ui.icon(MARK[lv] or (STATUS[lv] or STATUS.info)[1])
end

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

local function plural(n, word)
  return ("%d %s%s"):format(n, word, n == 1 and "" or "s")
end

-- Where a row goes: "look" (needs a look), "ok" (all good) or "info" (worth knowing). Updates not
-- checked yet need a look too.
local function need(r)
  if r.kind == "quiet" then
    return "info"
  elseif r.level == "warn" or r.level == "error" or r.level == "busy" then
    return "look"
  elseif r.kind == "updates" and r.status == "not checked" then
    return "look"
  end
  return r.level == "ok" and "ok" or "info"
end

-- How a row shows: a quiet plugin kept on purpose is only worth knowing, one due for replacement
-- is a warning.
local function level(r)
  if r.kind == "quiet" then
    return r.kept and "info" or "warn"
  end
  return need(r) == "look" and r.level == "info" and "warn" or r.level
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

-- The sections of the list, and the kinds of check in each, in order.
local SECTIONS = { { "look", "Needs a look" }, { "ok", "All good" }, { "info", "Worth knowing" } }
local KINDS = { "tool", "program", "updates", "update", "nimble", "quiet" }

local CATEGORY = {
  tool = { name = "Tools", about = "Tools Mason installs for the modules that are on" },
  program = { name = "Programs on your PATH", about = "Programs Nimble Vim runs from your PATH" },
  optional = {
    name = "Optional programs",
    about = "Programs Nimble Vim works without, and uses when they are on your PATH",
  },
  updates = { name = "Plugin updates", about = "lazy.nvim's check for new commits upstream" },
  update = { name = "Plugins with updates", about = "Plugins lazy.nvim can update: U updates them all" },
  nimble = { name = "Nimble Vim", about = "Nimble Vim's own checks: Neovim, nimble.json, modules and keys" },
  quiet = { name = "Plugins gone quiet", about = "Plugins with no upstream commit in over a year" },
}

local KIND = {
  tool = "A tool Mason installs",
  program = "A program on your PATH",
  quiet = "A plugin with no upstream commit in over a year",
  update = "A plugin with an update",
  updates = "lazy.nvim's check for new commits",
}

local function category(kind, section)
  if kind == "program" and section == "info" then
    return CATEGORY.optional
  end
  return CATEGORY[kind]
end

local function summary_of(kind, section, rows)
  if kind == "nimble" and section == "ok" then
    return plural(#rows, "check") .. " ok"
  elseif kind == "update" then
    return plural(#rows, "plugin")
  end
  return counts(rows)
end

-- The quiet plugins: their rows, the category's summary and its section.
local function quiet(st)
  local plugins = st.plugins
  if not plugins then
    return { rows = {}, summary = "lazy.nvim is not loaded", section = "info", due = 0 }
  end
  local rows = health.quiet(plugins)
  local done, total = health.scan_progress()
  local out = { rows = rows, section = "info", due = 0 }
  if health.scanning() then
    out.summary = ("reading their history: %d of %d"):format(done, total)
  elseif #rows == 0 then
    out.summary, out.section = ("none of %d"):format(#plugins), "ok"
  else
    out.due = #vim.tbl_filter(function(r)
      return not r.kept
    end, rows)
    out.summary = ("%d of %d, "):format(#rows, #plugins)
      .. (out.due == 0 and "kept on purpose" or (out.due .. " due for replacement"))
  end
  return out
end

local function search(r)
  return table.concat({ r.status or "", r.name, r.todo or "", r.text or "" }, " ")
end

-- The muted icon of a kind of check, as its section heading has it.
local function kind_icon(kind, section)
  return ui.icon(icons.heading(category(kind or "nimble", section).name))
end

-- A row of its own: a blank lead, its kind's icon, the name, the status at the right.
local function flat(r, section)
  return {
    { ui.INDENT },
    kind_icon(r.kind, section),
    { r.name },
    right = status(level(r), r.status),
    item = { id = r.id, row = r },
    search = search(r),
  }
end

-- A row inside an open category: its mark, the name, and the status when it is not plain ok.
local function child(r, parent)
  local lv = level(r)
  local line = {
    { "    " },
    mark(lv),
    { r.name, lv == "info" and "NimblePanelDim" or nil },
    item = { id = r.id, row = r, parent = parent.id },
    search = parent.name .. " " .. search(r),
  }
  if lv ~= "ok" then
    line.right = { { r.status or "", text_hl(lv) } }
  end
  return line
end

function M.render(ctx)
  current = ctx
  local st = ctx.state
  st.sections = st.sections or {}
  if not st.checked then
    st.checked = true
    st.programs = health.programs_check()
    st.nimble = health.nimble()
    st.plugins = health.plugins()
    if st.plugins then
      health.scan(st.plugins)
    end
  end

  local tools = health.tools()
  st.installable = vim.iter(tools):any(function(r)
    return r.installable
  end)
  local updates = health.updates()
  st.updates = #vim.tbl_filter(function(r)
    return r.kind == "update"
  end, updates)

  local by = { look = {}, ok = {}, info = {} }
  for _, list in ipairs({ tools, st.programs, updates, st.nimble }) do
    for _, r in ipairs(list) do
      local s = need(r)
      if s == "look" then
        table.insert(by.look, r)
      else
        local kind = r.kind or "nimble"
        by[s][kind] = by[s][kind] or {}
        table.insert(by[s][kind], r)
      end
    end
  end
  local q = quiet(st)

  local lines = {}
  -- While filtering every category is open, so the filter finds the rows inside.
  local open_all = ctx.query ~= ""
  local function add_category(kind, section, rows, summary, summary_level)
    local cat = category(kind, section)
    if #rows == 1 and rows[1].name == cat.name then
      lines[#lines + 1] = flat(rows[1], section)
      return
    end
    local item = {
      id = "section:" .. section .. ":" .. kind,
      category = true,
      name = cat.name,
      about = cat.about,
      rows = rows,
      summary = summary or summary_of(kind, section, rows),
      summary_level = summary_level or (section == "ok" and "ok" or "info"),
      quiet = kind == "quiet" and q or nil,
    }
    local open = #rows > 0 and (open_all or st.sections[item.id])
    local texts = { cat.name, item.summary }
    for _, r in ipairs(rows) do
      texts[#texts + 1] = search(r)
    end
    lines[#lines + 1] = {
      #rows == 0 and { "  " } or ui.icon(open and "chevron.open" or "chevron.closed"),
      kind_icon(kind, section),
      { cat.name },
      right = status(item.summary_level, item.summary),
      item = item,
      search = table.concat(texts, " "),
    }
    if open then
      for _, r in ipairs(rows) do
        lines[#lines + 1] = child(r, item)
      end
    end
  end

  st.look = #by.look
  for _, s in ipairs(SECTIONS) do
    local section, title = s[1], s[2]
    local before = #lines
    ui.section(lines, title, section == "look" and tostring(#by.look) or nil, ctx.width)
    local heading = #lines
    if section == "look" then
      for _, r in ipairs(by.look) do
        lines[#lines + 1] = flat(r, section)
      end
    else
      for _, kind in ipairs(KINDS) do
        if kind == "quiet" then
          if q.section == section then
            add_category(kind, section, q.rows, q.summary, q.due > 0 and "warn" or nil)
          end
        elseif kind == "tool" and section == "ok" and #tools == 0 then
          add_category(kind, section, {}, "no running module installs tools", "info")
        elseif by[section][kind] then
          add_category(kind, section, by[section][kind])
        end
      end
    end
    -- A section with nothing in it is left out.
    if #lines == heading then
      for i = #lines, before + 1, -1 do
        lines[i] = nil
      end
    end
  end
  return lines
end

local LABEL_W = 14

-- Label rows, the label on the first one only.
local function fields(lines, label, values)
  for i, v in ipairs(values) do
    lines[#lines + 1] = ui.field(i == 1 and label or "", LABEL_W, v)
  end
end

-- The details of a category: what it holds, then its rows.
local function category_details(item)
  local lines = {
    { { item.name, "NimblePanelHeading" }, right = status(item.summary_level, item.summary) },
    { item.about, hl = "NimblePanelDim" },
  }
  if item.quiet and #item.rows > 0 then
    local note = item.quiet.due > 0 and "Due for replacement before version 1." or "Each one is kept on purpose."
    lines[#lines + 1] = { note .. " Dates as of the last download.", hl = "NimblePanelDim" }
  end
  if #item.rows > 0 then
    lines[#lines + 1] = ""
  end
  for _, r in ipairs(item.rows) do
    local lv = level(r)
    local line = { mark(lv), { r.name } }
    if lv ~= "ok" then
      line.right = status(lv, r.status)
    end
    lines[#lines + 1] = line
  end
  return lines
end

-- The details of a check: its status, what kind of thing it is, what for, used by, what to do.
function M.details(_, item)
  if type(item) ~= "table" then
    return {}
  end
  if item.category then
    return category_details(item)
  end
  local r = item.row
  if not r then
    return {}
  end
  local lv = level(r)
  local lines = {
    {
      { r.name, "NimblePanelHeading" },
      right = { mark(lv), { r.status or "", text_hl(lv) } },
    },
    { KIND[r.kind] or "A Nimble Vim check", hl = "NimblePanelDim" },
    "",
  }
  if r.kind == "program" then
    fields(lines, "What for", { r.why or r.text })
  elseif r.kind == "quiet" then
    fields(lines, "Last commit", { r.status })
  elseif r.text and r.text ~= "" and r.kind ~= "tool" then
    fields(lines, "About", { r.text })
  end
  if r.by and #r.by > 0 then
    fields(lines, "Used by", vim.tbl_map(health.name_of, r.by))
  end
  if r.kind == "quiet" and r.kept then
    fields(lines, "Kept", { ((health.kept_quiet[r.plugin] or ""):gsub("^kept: ", "")) })
  end
  local todo = r.todo or r.advice
  if r.kind == "quiet" and not r.kept then
    todo = "replace it before version 1"
  end
  if todo and todo ~= "" then
    fields(lines, "What to do", { todo })
  end
  if #lines == 3 then
    lines[3] = nil
  end
  return lines
end

-- "N things to look at", or "all good".
function M.summary(ctx)
  local n = ctx.state.look or 0
  if n == 0 then
    return status("ok", "all good")
  end
  return status("warn", ("%d thing%s to look at"):format(n, n == 1 and "" or "s"))
end

M.list_width = 58
M.list_min = 53

-- Enter opens or closes a category, and on a row inside one closes it. When narrow, it opens and
-- closes the details of the other rows, under them.
local function toggle(ctx, item)
  if type(item) ~= "table" then
    return
  end
  local st = ctx.state
  if item.category then
    if #item.rows > 0 then
      st.sections[item.id] = not st.sections[item.id] or nil
    end
  elseif item.parent and not ctx.narrow then
    local parent = item.parent
    st.sections[parent] = nil
    ctx.select(function(it)
      return type(it) == "table" and it.id == parent
    end)
  elseif ctx.narrow then
    ctx.open(item, not ctx.is_open(item))
  end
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
  ["<CR>"] = {
    desc = function(ctx)
      local item = ctx.item()
      if type(item) ~= "table" then
        return nil
      elseif (item.category and #item.rows > 0) or (item.parent and not ctx.narrow) then
        return "open/close a section"
      elseif ctx.narrow and not item.category then
        return "open/close"
      end
    end,
    fn = toggle,
  },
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

M.footer = { "<CR>", "i", "u", "U", "r", "/" }

return M
