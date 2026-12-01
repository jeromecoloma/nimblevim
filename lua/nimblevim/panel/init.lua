--[[
The Nimble panel: one floating window that shows one tab at a time.

  require("nimblevim.panel").open(tab?, arg?)   -- ,m  ,k  :Nimble [tab]; switches tab when open
  require("nimblevim.panel").close()

The frame draws the window, the tab bar (in the title), the filter and message line (the window
bar) and the footer (keys that work on this tab). It owns the cursor, scrolling, the "/" filter,
the redraw after every key, and closing. A tab only says what to show and what its keys do.

TABS. lua/nimblevim/panel/<id>.lua returns:

  {
    id = "settings",                 -- what open() and :Nimble take; listed in M.tabs
    title = "Settings",              -- the name in the tab bar
    render = function(ctx) return lines, opts end,
    keys = { [lhs] = key, ... },     -- or function(ctx) returning that table
    footer = { lhs, ... },           -- or function(ctx): which keys the footer lists, in order
    match = function(item, query) return boolean end,  -- optional, see FILTER
  }

render(ctx) returns a list of lines, top to bottom. A line is a string, or a table:

  { "text", hl = "Group" }                        -- one piece of text, optional highlight
  { { "[x] ", "NimblePanelOn" }, { "Finder" } }   -- pieces, each { text, highlight? }

and a table line may also carry:

  item = <any value>  -- makes the line an item: the cursor stops on it, keys get it, the filter
                      -- applies to it. Give a table item an `id` field: after a redraw the
                      -- cursor goes back to the item with the same id.
  heading = true      -- a group heading: the filter keeps it only while an item under it is kept
  search = "text"     -- what the filter looks in for the typed text, ignoring case (default: the
                      -- line's text)

opts (optional): { filter = false } shows these lines unfiltered (a details view, say). The query
is kept and applies again on the next render without it.

FILTER. "/" then typing narrows the lines as you type; Enter keeps the filter, Esc clears it. The
frame keeps the items whose `search` (or text) contains the typed text, ignoring case, and the
headings above them; other lines without an item are dropped. A tab's match(item, query) replaces
that test. Tabs never filter themselves; ctx.query is only for showing it.

A key is { desc = "toggle", fn = function(ctx, item) end, label = "space", saves = true }:
  desc   the footer text; a function(ctx) returning the text, or nil to hide it for now. The footer
         is worked out again whenever the cursor moves, so desc can look at ctx.item(): list a key
         only where it does something.
  fn     runs with the item under the cursor (nil when the cursor is on no item). An error in it
         is shown as the message, never raised. The frame redraws after it returns.
  label  how the footer names the key (default: "<Space>" -> "space", "<CR>" -> "enter")
  saves  the key writes nimble.json: while that file cannot be read, the frame refuses the key and
         says why, so a broken file is never overwritten

The same key does the same thing in every tab: Space switches or changes the row, Enter opens it
(details, a review) or changes it where there is nothing to open, d puts it back to its default,
Esc and q go back from a details view or close the panel.

Rows: build item rows with ui.row(width, { lead?, name, detail, state }), or lay out a tab's rows
together with ui.rows(width, lines) (each row given as { row = { ... } }), and headings with
ui.section(lines, title, summary), so every tab has the same columns: the state sits in the
right-hand column, as wide as the longest state, in the same words ("on", "off", "off after
restart", "in use", ...).
lhs is written as in vim.keymap.set: "<Space>", "<CR>", "s", "R". A tab key wins over a frame key
with the same lhs.

Frame keys: j k <Down> <Up> gg G move between items; <Tab> <S-Tab> and 1-5 switch tabs; "/" filters;
R restarts when something waits for a restart (footer "R restart (N pending)"; with a job still
running in a terminal it asks for a second R; started without bin/nv, the footer says
"N pending: quit and start again" instead); q closes; <Esc> clears the filter, or closes when
there is none; editing keys (x d i p u ...) say the panel cannot be edited. The window bar shows the filter, else the message, else what is wrong with
nimble.json.

ctx is the same table for every call while the panel is open:
  ctx.tab                 id of the tab shown
  ctx.arg                 what open() or ctx.switch() passed, on the first render after it only;
                          nil on later redraws (the Modules tab's "s" opens Settings with
                          ctx.arg = the module id)
  ctx.state               a table kept for this tab until the panel closes
  ctx.query               the filter text, "" when there is none
  ctx.width, ctx.height   size of the body in cells
  ctx.item()              the item under the cursor, or nil
  ctx.message(text, level?)  one line under the tab bar; level "warn" shows it as a warning.
                          Cleared when the next key with an fn runs or the tab changes.
  ctx.switch(tab, arg?)   show another tab
  ctx.select(fn)          after the next redraw, put the cursor on the first item for which
                          fn(item) is true
  ctx.redraw()            render again now (to show a message before slow work, say)
  ctx.close()
  ctx.restart()           restart Nimble Vim into the same files, or say in the message why not

Things that wait for a restart: switching a module on or off goes through
require("nimblevim.modules").enable / .disable, then
require("nimblevim.panel.restart").record(id, result) for enable. Any other change that waits
for a restart: require("nimblevim.panel.restart").mark(key, "PHP version: 8.3") (text nil to
unmark). The R count and the module states ("on", "on, live", "on, needed", "on after restart",
"off", "off after restart") come from there: restart.module_state(id), restart.pending().
panel/modules.lua has grouped(): the modules under the plan's groups, in the plan's order.

Highlight groups (each links to a standard group, see panel/ui.lua): NimblePanelHeading, Key, Dim,
On, Live, Pending, Off, Warn, Message, Filter. panel/ui.lua also has row, rows, columns, section, pad,
trunc, label, key, modes.
]]
local ui = require("nimblevim.panel.ui")

local M = {}

M.tabs = { "modules", "keys", "settings", "presets", "health" }

local READ_ONLY = vim.split("x X d D c C s S r J u U p P o O i I a A ~ > < = <Del> <Insert> <C-r>", " ")

local ns = vim.api.nvim_create_namespace("nimblevim.panel")
local P -- the open panel, nil when closed
local ctx

local function tab_module(id)
  return require("nimblevim.panel." .. id)
end

local function tab_index(id)
  for i, name in ipairs(M.tabs) do
    if name == id then
      return i
    end
  end
end

local function first_line(text)
  return (tostring(text):gsub("\r", ""):match("^[^\n]*"))
end

local function key_of(item)
  if type(item) == "table" and item.id ~= nil then
    return item.id
  end
  return item
end

local function tab_keys(tab)
  local keys = tab.keys
  if type(keys) == "function" then
    keys = keys(ctx)
  end
  return keys or {}
end

local function tab_footer(tab)
  local footer = tab.footer
  if type(footer) == "function" then
    footer = footer(ctx)
  end
  return footer or {}
end

-- Lines as { chunks = { { text, hl }, ... }, text, item, heading, search }.
local function normalise(lines)
  local out = {}
  for _, line in ipairs(lines or {}) do
    local n
    if type(line) == "string" then
      n = { chunks = { { line } } }
    elseif type(line) == "table" then
      n = { item = line.item, heading = line.heading, search = line.search }
      if type(line[1]) == "table" then
        n.chunks = {}
        for _, c in ipairs(line) do
          n.chunks[#n.chunks + 1] = { tostring(c[1] or ""), c[2] }
        end
      else
        n.chunks = { { tostring(line[1] or ""), line.hl } }
      end
    end
    if n then
      local parts = {}
      for i, c in ipairs(n.chunks) do
        c[1] = c[1]:gsub("\n", " ")
        parts[i] = c[1]
      end
      n.text = table.concat(parts)
      out[#out + 1] = n
    end
  end
  return out
end

local function matches(tab, line, query)
  if tab.match then
    local ok, res = pcall(tab.match, line.item, ctx.query)
    return ok and res
  end
  return (line.search or line.text):lower():find(query, 1, true) ~= nil
end

local function filtered(tab, lines, query)
  local needle = vim.trim(query):lower()
  local out, heading = {}, nil
  for _, line in ipairs(lines) do
    if line.heading then
      heading = line
    elseif line.item ~= nil and matches(tab, line, needle) then
      if heading then
        out[#out + 1] = heading
        heading = nil
      end
      out[#out + 1] = line
    end
  end
  if #out == 0 then
    local text = (' Nothing matches "%s"'):format(query)
    out[1] = { chunks = { { text, "NimblePanelDim" } }, text = text }
  end
  return out
end

local function size()
  local cols = vim.o.columns
  local rows = vim.o.lines - vim.o.cmdheight
  local width = math.max(1, math.min(cols - 4, 160))
  local height = math.max(2, math.min(rows - 4, 40))
  height = math.max(1, math.min(height, rows - 2))
  return width,
    height,
    math.max(0, math.floor((rows - height - 2) / 2)),
    math.max(0, math.floor((cols - width - 2) / 2))
end

-- The title: " Nimble Vim ───── [Modules]  Keys  Settings  Presets  Health ", cut to the width.
local function title(width)
  local cur = tab_index(P.tab)
  local function tabs(sep)
    local chunks, w = {}, 0
    for i, id in ipairs(M.tabs) do
      local name = tab_module(id).title or id
      local text = (i == 1 and " " or sep) .. (i == cur and "[" .. name .. "]" or name)
      chunks[#chunks + 1] = { text, i == cur and "NimblePanelTitle" or "NimblePanelTab" }
      w = w + ui.width(text)
    end
    chunks[#chunks + 1] = { " ", "NimblePanelTab" }
    return chunks, w + 1
  end
  local name = " Nimble Vim "
  for _, sep in ipairs({ "  ", " " }) do
    local chunks, w = tabs(sep)
    if ui.width(name) + w + 1 <= width then
      table.insert(chunks, 1, { name, "NimblePanelTitle" })
      table.insert(chunks, 2, { string.rep("─", width - ui.width(name) - w - 1), "NimblePanelBorder" })
      return chunks
    end
  end
  for _, sep in ipairs({ "  ", " " }) do
    local chunks, w = tabs(sep)
    if w <= width then
      return chunks
    end
  end
  local short = ("[%s] %d/%d"):format(tab_module(P.tab).title or P.tab, cur, #M.tabs)
  return { { ui.trunc(short, width), "NimblePanelTitle" } }
end

local function footer(width)
  local tab = tab_module(P.tab)
  local keys = tab_keys(tab)
  local hints = {}
  for _, lhs in ipairs(tab_footer(tab)) do
    local key = keys[lhs]
    local desc = key and key.desc
    if type(desc) == "function" then
      desc = desc(ctx)
    end
    if desc then
      hints[#hints + 1] = { key.label or ui.label(lhs), desc }
    end
  end
  if not keys["/"] and P.filter_on then
    hints[#hints + 1] = { "/", "filter" }
  end
  local tail = {}
  local r = require("nimblevim.panel.restart")
  local pending = #r.pending()
  if pending > 0 and not keys.R then
    if r.can() then
      tail[#tail + 1] = { "R", ("restart (%d pending)"):format(pending), "NimblePanelPending" }
    else
      tail[#tail + 1] = { "", ("%d pending: quit and start again"):format(pending), "NimblePanelPending" }
    end
  end
  if P.query ~= "" and P.filter_on and not keys["<Esc>"] then
    tail[#tail + 1] = { "esc", "clear filter" }
  end
  if not keys.q then
    tail[#tail + 1] = { "q", "close" }
  end
  -- A hint with no key ("") is a note: only its text.
  local function width_of(list)
    local w = 2
    for i, h in ipairs(list) do
      w = w + ui.width(h[1]) + (h[1] ~= "" and 1 or 0) + ui.width(h[2]) + (i > 1 and 3 or 0)
    end
    return w
  end
  while #hints > 0 and width_of(vim.list_extend(vim.list_slice(hints), tail)) > width do
    table.remove(hints)
  end
  vim.list_extend(hints, tail)
  local chunks = { { " ", "NimblePanelFooter" } }
  for i, h in ipairs(hints) do
    if h[1] ~= "" then
      chunks[#chunks + 1] = { h[1], "NimblePanelKey" }
    end
    local text = (h[1] ~= "" and " " or "") .. h[2] .. (i < #hints and "   " or " ")
    chunks[#chunks + 1] = { text, h[3] or "NimblePanelFooter" }
  end
  local used = 0
  for i, c in ipairs(chunks) do
    local left = width - used
    if ui.width(c[1]) > left then
      c[1] = ui.trunc(c[1], left)
      for j = #chunks, i + 1, -1 do
        chunks[j] = nil
      end
      break
    end
    used = used + ui.width(c[1])
  end
  return chunks
end

local function winbar(width)
  local parts, used = {}, 0
  local function add(text, hl)
    text = ui.trunc(text, width - used)
    if text ~= "" then
      parts[#parts + 1] = "%#" .. hl .. "#" .. text:gsub("%%", "%%%%")
      used = used + ui.width(text)
    end
  end
  local text, level = P.message, P.level
  if not text and M.problem() then
    text, level = M.problem() .. ": fix it first, nothing is saved until then", "warn"
  end
  if P.filter_on then
    if P.filtering then
      add(" / " .. P.query .. "_", "NimblePanelFilter")
    elseif P.query ~= "" then
      add(" / " .. P.query, "NimblePanelFilter")
    elseif not text then
      add(" / type to filter", "NimblePanelDim")
    end
  end
  if text then
    add((used > 0 and "   " or " ") .. text, level == "warn" and "NimblePanelWarn" or "NimblePanelMessage")
  end
  return table.concat(parts) .. "%#NimblePanelBar#"
end

local function valid()
  return P and vim.api.nvim_win_is_valid(P.win) and vim.api.nvim_buf_is_valid(P.buf)
end

-- Footer keys can depend on the item under the cursor, so the footer follows the cursor.
local function refresh_footer()
  if valid() then
    vim.api.nvim_win_set_config(P.win, { footer = footer((size())), footer_pos = "left" })
  end
end

local function item_lines()
  local out = {}
  for i, line in ipairs(P.lines) do
    if line.item ~= nil then
      out[#out + 1] = i
    end
  end
  return out
end

local function cursor_row()
  return vim.api.nvim_win_get_cursor(P.win)[1]
end

local function set_row(row)
  row = math.max(1, math.min(row, #P.lines))
  vim.api.nvim_win_set_cursor(P.win, { row, 0 })
  local key = P.lines[row] and P.lines[row].item ~= nil and key_of(P.lines[row].item)
  if key ~= nil then
    P.cursor[P.tab] = key
  end
end

local function move(step)
  local rows = item_lines()
  if #rows == 0 then
    return
  end
  local cur = cursor_row()
  local target
  if step == "first" then
    target = rows[1]
  elseif step == "last" then
    target = rows[#rows]
  elseif step > 0 then
    target = vim.iter(rows):find(function(r)
      return r > cur
    end) or rows[#rows]
  else
    target = vim.iter(rows):rev():find(function(r)
      return r < cur
    end) or rows[1]
  end
  set_row(target)
  refresh_footer()
  -- Moving to the first item also shows the heading above it.
  if target == rows[1] then
    vim.api.nvim_win_call(P.win, function()
      vim.fn.winrestview({ topline = 1 })
    end)
  end
end

local function map_keys()
  local tab = tab_module(P.tab)
  local wanted = {}
  for lhs in pairs(P.frame) do
    wanted[lhs] = true
  end
  for lhs in pairs(tab_keys(tab)) do
    wanted[lhs] = true
  end
  for lhs in pairs(P.mapped) do
    if not wanted[lhs] then
      pcall(vim.keymap.del, "n", lhs, { buffer = P.buf })
      P.mapped[lhs] = nil
    end
  end
  for lhs in pairs(wanted) do
    if not P.mapped[lhs] then
      vim.keymap.set("n", lhs, function()
        M.press(lhs)
      end, { buffer = P.buf, nowait = true, silent = true, desc = "Nimble panel" })
      P.mapped[lhs] = true
    end
  end
end

local function draw()
  if not valid() then
    return
  end
  local tab = tab_module(P.tab)
  local old_row
  if P.drawn == P.tab then
    old_row = cursor_row()
    local line = P.lines[old_row]
    if line and line.item ~= nil then
      P.cursor[P.tab] = key_of(line.item)
    end
  end
  local width, height = size()
  ctx.tab, ctx.query = P.tab, P.query
  ctx.arg = P.args[P.tab]
  P.args[P.tab] = nil
  P.state[P.tab] = P.state[P.tab] or {}
  ctx.state = P.state[P.tab]
  ctx.width, ctx.height = width, math.max(1, height - 1)

  local ok, lines, opts = xpcall(tab.render, debug.traceback, ctx)
  if not ok then
    lines, opts =
      { { "This tab could not be shown: " .. first_line(lines), hl = "NimblePanelWarn" } }, { filter = false }
  end
  opts = type(opts) == "table" and opts or {}
  P.filter_on = opts.filter ~= false
  lines = normalise(lines)
  if P.filter_on and P.query ~= "" then
    lines = filtered(tab, lines, P.query)
  end
  if #lines == 0 then
    lines = { { chunks = { { "" } }, text = "" } }
  end
  P.lines = lines

  local text = vim.tbl_map(function(l)
    return l.text
  end, lines)
  vim.bo[P.buf].modifiable = true
  vim.api.nvim_buf_set_lines(P.buf, 0, -1, false, text)
  vim.bo[P.buf].modifiable = false
  vim.bo[P.buf].modified = false
  vim.api.nvim_buf_clear_namespace(P.buf, ns, 0, -1)
  for i, line in ipairs(lines) do
    local col = 0
    for _, c in ipairs(line.chunks) do
      if c[2] and #c[1] > 0 then
        vim.api.nvim_buf_set_extmark(P.buf, ns, i - 1, col, { end_col = col + #c[1], hl_group = c[2] })
      end
      col = col + #c[1]
    end
  end

  local config = vim.api.nvim_win_get_config(P.win)
  if config.width ~= width or config.height ~= height or P.resized then
    P.resized = false
    local _, _, row, col = size()
    vim.api.nvim_win_set_config(P.win, { relative = "editor", width = width, height = height, row = row, col = col })
  end
  vim.api.nvim_win_set_config(P.win, {
    title = title(width),
    title_pos = "left",
    footer = footer(width),
    footer_pos = "left",
  })
  vim.wo[P.win].winbar = height >= 2 and winbar(width) or ""

  map_keys()

  -- Back to the item the cursor was on, else the next item from the same row, else the first.
  local want = P.cursor[P.tab]
  local rows = item_lines()
  local target
  for _, r in ipairs(rows) do
    if want ~= nil and key_of(lines[r].item) == want then
      target = r
      break
    end
  end
  if P.pick then
    for _, r in ipairs(rows) do
      local ok, hit = pcall(P.pick, lines[r].item)
      if ok and hit then
        target = r
        break
      end
    end
    P.pick = nil
  end
  if not target and #rows > 0 then
    target = old_row and vim.iter(rows):find(function(r)
      return r >= old_row
    end) or rows[1]
  end
  set_row(target or 1)
  if target and target == rows[1] then
    vim.api.nvim_win_call(P.win, function()
      vim.fn.winrestview({ topline = 1 })
    end)
  end
  P.drawn = P.tab
  refresh_footer()
end

local function message(text, level)
  if not P then
    return
  end
  P.message = text and first_line(text) or nil
  P.level = level
  if valid() then
    vim.wo[P.win].winbar = winbar((size()))
  end
end

local function switch(id, arg)
  if not P or not tab_index(id) then
    return
  end
  if id ~= P.tab then
    P.query = ""
    P.message = nil
  end
  P.tab = id
  if arg ~= nil then
    P.args[id] = arg
  end
  draw()
end

local function current_item()
  if not valid() then
    return nil
  end
  local line = P.lines[cursor_row()]
  return line and line.item
end

local function cycle(step)
  local i = tab_index(P.tab) + step
  switch(M.tabs[(i - 1) % #M.tabs + 1])
end

-- Typed text filters the items as it is typed. Enter keeps the filter, Esc clears it.
local function filter_prompt()
  P.filtering = true
  draw()
  vim.cmd.redraw()
  local esc, cr = vim.keycode("<Esc>"), vim.keycode("<CR>")
  local bs, ch_h, ch_u, ch_w = vim.keycode("<BS>"), vim.keycode("<C-h>"), vim.keycode("<C-u>"), vim.keycode("<C-w>")
  local down = { [vim.keycode("<Down>")] = true, [vim.keycode("<C-n>")] = true, [vim.keycode("<C-j>")] = true }
  local up = { [vim.keycode("<Up>")] = true, [vim.keycode("<C-p>")] = true, [vim.keycode("<C-k>")] = true }
  while valid() do
    local ok, ch = pcall(vim.fn.getcharstr)
    if not ok or ch == esc then
      P.query = ""
      break
    elseif ch == cr then
      break
    elseif ch == bs or ch == ch_h then
      P.query = vim.fn.strcharpart(P.query, 0, vim.fn.strchars(P.query) - 1)
    elseif ch == ch_u then
      P.query = ""
    elseif ch == ch_w then
      P.query = P.query:gsub("%S*%s*$", "")
    elseif down[ch] then
      move(1)
    elseif up[ch] then
      move(-1)
    elseif ch:byte(1) >= 32 and ch:byte(1) ~= 0x80 then
      P.query = P.query .. ch
      P.cursor[P.tab] = nil
    end
    if not (down[ch] or up[ch]) then
      draw()
    end
    vim.cmd.redraw()
  end
  if P then
    P.filtering = false
    draw()
  end
end

local function restart()
  local r = require("nimblevim.panel.restart")
  if #r.pending() == 0 then
    return message("Nothing waits for a restart")
  end
  local why = r.blocked()
  if why then
    return message(why, "warn")
  end
  local jobs = r.terminals()
  if #jobs > 0 and not P.restart_ok then
    P.restart_ok = true
    return message(
      ("%s still running in a terminal: R again restarts and ends it"):format(table.concat(jobs, ", ")),
      "warn"
    )
  end
  M.close()
  local _, err = r.restart()
  if err then
    vim.notify("Nimble Vim: " .. err, vim.log.levels.WARN)
  end
end

local function frame_keys()
  local keys = {
    q = M.close,
    ["<Esc>"] = function()
      if P.query ~= "" and P.filter_on then
        P.query = ""
        draw()
      else
        M.close()
      end
    end,
    ["<Tab>"] = function()
      cycle(1)
    end,
    ["<S-Tab>"] = function()
      cycle(-1)
    end,
    ["/"] = filter_prompt,
    R = restart,
    j = function()
      move(1)
    end,
    k = function()
      move(-1)
    end,
    gg = function()
      move("first")
    end,
    G = function()
      move("last")
    end,
  }
  keys["<Down>"], keys["<Up>"] = keys.j, keys.k
  -- Editing keys say what to do instead of Vim's "E21: Cannot make changes".
  local function read_only()
    message("The panel cannot be edited: space changes the row, q closes")
  end
  for _, lhs in ipairs(READ_ONLY) do
    keys[lhs] = keys[lhs] or read_only
  end
  for i = 1, #M.tabs do
    keys[tostring(i)] = function()
      switch(M.tabs[i])
    end
  end
  return keys
end

-- Runs the key lhs as if typed in the panel. Used by the panel's own mappings and by tests.
function M.press(lhs)
  if not valid() then
    return
  end
  local tab = tab_module(P.tab)
  local key = tab_keys(tab)[lhs]
  if lhs ~= "R" then
    P.restart_ok = nil
  end
  if key and key.fn and key.saves and M.problem() then
    P.message, P.level = "Not saved: " .. M.problem() .. ", fix it first", "warn"
    return draw()
  end
  if key and key.fn then
    P.message = nil
    local ok, err = xpcall(key.fn, debug.traceback, ctx, current_item())
    if not ok then
      P.message, P.level = first_line(err), "warn"
    end
    if valid() then
      draw()
    end
  elseif P.frame[lhs] then
    P.frame[lhs]()
  end
end

-- What is wrong with nimble.json, in plain words, or nil.
function M.problem()
  local why = require("nimblevim.state").problem()
  if not why then
    return nil
  elseif why == "not a JSON object" then
    return "nimble.json is not a JSON object"
  end
  local at = why:match("at character (%d+)")
  return "nimble.json is not valid JSON" .. (at and (" (character " .. at .. ")") or "")
end

function M.is_open()
  return valid() == true
end

function M.close()
  local p = P
  P = nil
  if not p then
    return
  end
  require("nimblevim.state").shown(false)
  pcall(vim.api.nvim_del_augroup_by_id, p.group)
  if vim.api.nvim_win_is_valid(p.win) then
    pcall(vim.api.nvim_win_close, p.win, true)
  end
  if vim.api.nvim_buf_is_valid(p.buf) then
    pcall(vim.api.nvim_buf_delete, p.buf, { force = true })
  end
end

---@param tab? string one of M.tabs, default "modules"
---@param arg? any passed to the tab as ctx.arg
function M.open(tab, arg)
  tab = tab or (P and P.tab) or "modules"
  if not tab_index(tab) then
    vim.notify(("Nimble Vim: no panel tab %q (%s)"):format(tab, table.concat(M.tabs, ", ")), vim.log.levels.WARN)
    return
  end
  if valid() then
    vim.api.nvim_set_current_win(P.win)
    return switch(tab, arg)
  end
  M.close()
  ui.highlights()

  local buf = vim.api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = "wipe"
  vim.bo[buf].swapfile = false
  vim.bo[buf].filetype = "nimblepanel"
  pcall(vim.api.nvim_buf_set_name, buf, "Nimble panel")
  vim.b[buf].miniindentscope_disable = true
  local width, height, row, col = size()
  local ok, win = pcall(vim.api.nvim_open_win, buf, true, {
    relative = "editor",
    width = width,
    height = height,
    row = row,
    col = col,
    style = "minimal",
    border = "rounded",
    zindex = 50,
  })
  if not ok then
    pcall(vim.api.nvim_buf_delete, buf, { force = true })
    vim.notify("Nimble Vim: could not open the panel: " .. tostring(win), vim.log.levels.WARN)
    return
  end
  vim.wo[win].cursorline = true
  vim.wo[win].wrap = false
  vim.wo[win].scrolloff = 1
  vim.wo[win].sidescrolloff = 0
  vim.wo[win].winhighlight = table.concat({
    "Normal:NimblePanelNormal",
    "NormalFloat:NimblePanelNormal",
    "FloatBorder:NimblePanelBorder",
    "FloatTitle:NimblePanelTitle",
    "FloatFooter:NimblePanelFooter",
    "CursorLine:NimblePanelCursorLine",
    "WinBar:NimblePanelBar",
    "WinBarNC:NimblePanelBar",
  }, ",")

  local group = vim.api.nvim_create_augroup("nimblevim_panel", { clear = true })
  P = {
    win = win,
    buf = buf,
    group = group,
    tab = tab,
    query = "",
    args = { [tab] = arg },
    state = {},
    cursor = {},
    mapped = {},
    lines = {},
  }
  require("nimblevim.state").shown(true)
  P.frame = frame_keys()
  ctx = {
    item = current_item,
    message = message,
    switch = switch,
    close = M.close,
    restart = restart,
    redraw = function()
      draw()
      vim.cmd.redraw()
    end,
    select = function(fn)
      if P then
        P.pick = fn
      end
    end,
  }

  vim.api.nvim_create_autocmd("VimResized", {
    group = group,
    callback = function()
      if P then
        P.resized = true
        draw()
      end
    end,
  })
  vim.api.nvim_create_autocmd("CursorMoved", { group = group, buffer = buf, callback = refresh_footer })
  vim.api.nvim_create_autocmd("WinLeave", {
    group = group,
    buffer = buf,
    callback = function()
      vim.schedule(function()
        -- A dialog opened from the panel (ui/input.lua, ui/pick.lua) goes over it.
        if P and P.win == win and vim.api.nvim_get_current_win() ~= win and vim.w.nimble_over ~= win then
          M.close()
        end
      end)
    end,
  })
  local function closed()
    if P and P.win == win then
      vim.schedule(M.close)
    end
  end
  vim.api.nvim_create_autocmd("WinClosed", { group = group, pattern = tostring(win), callback = closed })
  vim.api.nvim_create_autocmd("BufWipeout", { group = group, buffer = buf, callback = closed })
  draw()
end

-- For tests: the body as text, the panel's window and buffer, and the filter.
function M.lines()
  if not valid() then
    return {}
  end
  return vim.api.nvim_buf_get_lines(P.buf, 0, -1, false)
end

function M.info()
  if not P then
    return nil
  end
  return { win = P.win, buf = P.buf, tab = P.tab, query = P.query, message = P.message, level = P.level }
end

function M.filter(query)
  if valid() then
    P.query = query or ""
    P.cursor[P.tab] = nil
    draw()
  end
end

return M
