--[[
The Nimble panel: a framed window that shows one tab at a time.

  require("nimblevim.panel").open(tab?, arg?)   -- ,m  ,k  :Nimble [tab]; switches tab when open
  require("nimblevim.panel").close()

  ┌──────────────────────────────────────────────────────────────────────┐
  │  Nimble Vim   ▒* 1 Modules▒   * 2 Keys   * 3 Settings ...   37 of 45 on  │  header: tabs, summary
  ├───────────────────────────┬──────────────────────────────────────────┤
  │  ▒▒* type to filter▒▒▒▒▒  │  Finder                          [x] on  │  filter | details
  │                           │  editor.finder · Editor · on by default  │
  │  * EDITOR  15 of 15 on    │                                          │
  │▎ [x] Finder               │  * Keys  7                               │  list   | the row under
  │  [x] File tree            │    ...                                   │           the cursor
  │  * 16 more                │                                          │
  ├───────────────────────────┴──────────────────────────────────────────┤
  │  space toggle    s settings    / filter              ? help    q close  │  footer
  └──────────────────────────────────────────────────────────────────────┘
  (* an icon, [x] a checkbox: ui/icons.lua; ▎ marks the cursor row)

Three windows over a fading backdrop: the frame (border, header, rules, filter field, "N more" line
and footer, drawn as text), the list (the only one that takes the cursor) and the details. The
list gives up cells down to the tab's list_min to leave M.details_min cells for the details; when
even that does not fit, the list takes the whole width and Enter opens the details of a row inline,
under it. Details lines too long for the pane go on under the piece they overflow in.

The frame owns the cursor, scrolling, the "/" filter, the redraw after every key, the message
(shown in the footer's left side until the next key) and closing. A tab only says what to show and
what its keys do.

TABS. lua/nimblevim/panel/<id>.lua returns:

  {
    id = "settings",                 -- what open() and :Nimble take; listed in M.tabs
    title = "Settings",              -- the name in the tab bar
    render = function(ctx) return lines, opts end,     -- the list
    details = function(ctx, item) return lines end,    -- optional: the details of a row
    inline = function(ctx, item) return lines end,     -- optional: the narrow block (default details)
    summary = function(ctx) return text, hl? end,      -- optional: the header's right side
    keys = { [lhs] = key, ... },     -- or function(ctx) returning that table
    footer = { lhs, ... },           -- or function(ctx): which keys the footer lists, in order
    match = function(item, query) return boolean end,  -- optional, see FILTER
    list_width = 52,                 -- optional: the list column's width when details show beside it
    list_min = 44,                   -- optional: narrower list column allowed to keep the details
    placeholder = "type to filter",  -- optional: the filter field's text while it is empty
    more = "%d more",                -- optional: the line under a list that goes on, after its arrow
                                     -- icon; %d the items
    scroll = "list",                 -- optional: Ctrl-d Ctrl-u move the list even when the details
                                     -- show beside it
  }

render(ctx) returns the list's lines, top to bottom. A line is a string, or a table:

  { "text", hl = "Group" }                        -- one piece of text, optional highlight
  { { "● ", "NimblePanelOn" }, { "Finder" } }     -- pieces, each { text, highlight?, selected? }

and a table line may also carry:

  right = { { "off", "NimblePanelDim" } }  -- pieces (or a string) put against the right edge
  cut = true          -- in the details pane: cut the line with "…" instead of going on below
  item = <any value>  -- makes the line an item: the cursor stops on it, keys get it, the details
                      -- show it, the filter applies to it. Give a table item an `id` field: after
                      -- a redraw the cursor goes back to the item with the same id.
  heading = true      -- a group heading: the filter keeps it only while an item under it is kept;
                      -- [ and ] jump between headings
  search = "text"     -- what the filter looks in for the typed text, ignoring case (default: the
                      -- line's text)

The frame pads list lines: 3 cells on the left, 2 on the right, so ctx.width is the room for the
text. Details lines (from details() and inline()) take the same form, without item; the details
pane gives them ctx.details_width cells.

The cursor row is shown selected: its pieces in NimblePanelSel (bright, bold), key pieces
(NimblePanelKey) in NimblePanelSelKey, icons (NimbleIcon*) and coloured marks (On, Live, Pending,
Warn, Chosen) as they are, and the leaf bar in its first cell.
A piece's third value overrides that: a group, or false to keep the piece as it is.

opts (optional): { filter = false } shows these lines unfiltered. The query is kept and applies
again on the next render without it.

FILTER. "/" then typing narrows the lines as you type; Enter keeps the filter, Esc clears it. The
frame keeps the items whose `search` (or text) contains the typed text, ignoring case, and the
headings above them; other lines without an item are dropped. A tab's match(item, query) replaces
that test. Tabs never filter themselves; ctx.query is only for showing it.

A key is { desc = "toggle", fn = function(ctx, item) end, label = "space", saves = true }:
  desc   the footer text; a function(ctx) returning the text, or nil to hide it for now. The footer
         is worked out again whenever the cursor moves, so desc can look at ctx.item().
  fn     runs with the item under the cursor (nil when the cursor is on no item). An error in it
         is shown as the message, never raised. The frame redraws after it returns.
  label  how the footer names the key (default: "<Space>" -> "space", "<CR>" -> "enter")
  saves  the key writes nimble.json: while that file cannot be read, the frame refuses the key and
         says why, so a broken file is never overwritten

A footer list may also name the frame's keys: "/" (filter), "[" ("[ ] group"), "<C-d>" ("Ctrl-d
Ctrl-u scroll details", only while they scroll the details) and "<CR>" ("enter open/close", only
narrow). "/ filter" is added when the list does not name it, unless the list sets filter = false.
"? help" and "q close" sit at the right.

Rows: build item rows with ui.row(width, { lead?, name, detail, state }), or lay out a tab's rows
together with ui.rows(width, lines) (each row given as { row = { ... } }), and headings with
ui.section(lines, title, summary, width, icon?). Headings, titles and fields take their muted icon
from ui/icons.lua (icons.heading), or the role given. Details: ui.title("Keys", 7),
ui.field(label, width, value); rows under a title start after ui.INDENT. ui.check(on) is the
on/off checkbox, ui.icon(role) any icon, each with its space cell.
lhs is written as in vim.keymap.set: "<Space>", "<CR>", "s", "R". A tab key wins over a frame key
with the same lhs.

Frame keys: j k <Down> <Up> gg G move between items; <C-f> <C-b> a page down and up; [ ] to the
previous and next group; <Tab> <S-Tab> and 1-5 switch tabs; "/" filters; <C-d> <C-u> scroll the
details beside the list, unless the tab sets scroll = "list", else move half a page down and up;
<CR> opens and closes a row's details when narrow; ? shows every key of the tab; R restarts when
something waits for a restart (footer "R restart (N pending)"; with a job still running in a
terminal it opens a window over the panel that lists what waits and the programs a restart ends,
where R restarts and esc goes back; started without bin/nv, the footer says "N pending: quit and
start again" instead); q closes; <Esc> closes the help, else clears the filter, else closes; editing
keys (x d i p u ...) say the panel cannot be edited.

ctx is the same table for every call while the panel is open:
  ctx.tab                 id of the tab shown
  ctx.arg                 what open() or ctx.switch() passed, on the first render after it only;
                          nil on later redraws (the Modules tab's "s" opens Settings with
                          ctx.arg = the module id)
  ctx.state               a table kept for this tab until the panel closes
  ctx.query               the filter text, "" when there is none
  ctx.width, ctx.height   room for a list line's text, and the list's rows
  ctx.details_width       room for a details line (the list's width when narrow)
  ctx.narrow              true when the details open inline instead of beside the list
  ctx.is_open(item)       true when item's details are open inline
  ctx.open(item, open?)   open item's details inline (when narrow), or close them with open = false
  ctx.item()              the item under the cursor, or nil
  ctx.message(text, level?)  shown in the footer; level "warn" shows it as a warning. Cleared by
                          the next key or a tab change.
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

Highlight groups: see panel/ui.lua (M.groups) and theme/nimble.lua.
]]
local ui = require("nimblevim.panel.ui")
local keyrow = require("nimblevim.ui.keyrow")
local sidebar = require("nimblevim.ui.sidebar")

local M = {}

M.tabs = { "modules", "keys", "settings", "presets", "health" }

-- The panel's largest size, and the cells the details need to show beside the list.
M.max_width, M.max_height = 150, 44
M.details_min = 40

local LIST_WIDTH = 50
local LEFT, RIGHT = 2, 2 -- list padding
local DETAILS_PAD = 2
local PAD = 2 -- header and footer padding
local INLINE = "    " -- what the details open under a row start after

local READ_ONLY = vim.split("x X d D c C s S r J u U p P o O i I a A ~ > < = <Del> <Insert> <C-r>", " ")

-- How the cursor row shows a piece of each group: nil -> NimblePanelSel, false -> as it is.
local SELECTED = {
  NimblePanelKey = "NimblePanelSelKey",
  NimblePanelOn = false,
  NimblePanelLive = false,
  NimblePanelPending = false,
  NimblePanelWarn = false,
  NimblePanelChosen = false,
}

local ns = vim.api.nvim_create_namespace("nimblevim.panel")
local ns_sel = vim.api.nvim_create_namespace("nimblevim.panel.sel")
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

-- Ctrl-d and Ctrl-u scroll the details pane, rather than move the list.
local function scrolls_details()
  local tab = tab_module(P.tab)
  return P.l.wide and tab.details ~= nil and tab.scroll ~= "list"
end

local function tab_footer(tab)
  local footer = tab.footer
  if type(footer) == "function" then
    footer = footer(ctx)
  end
  return footer or {}
end

local function spaces(n)
  return string.rep(" ", math.max(0, n))
end

local function pieces(value, hl)
  if value == nil then
    return {}
  elseif type(value) ~= "table" then
    return { { tostring(value), hl } }
  elseif type(value[1]) == "table" then
    return value
  end
  return { value }
end

-- Lines as { chunks = { { text, hl, sel }, ... }, right = chunks, text, item, heading, search }.
local function normalise(lines)
  local out = {}
  for _, line in ipairs(lines or {}) do
    local n
    if type(line) == "string" then
      n = { chunks = { { line } }, right = {} }
    elseif type(line) == "table" then
      n = { item = line.item, heading = line.heading, search = line.search, cut = line.cut, right = {} }
      if type(line[1]) == "table" then
        n.chunks = {}
        for _, c in ipairs(line) do
          n.chunks[#n.chunks + 1] = { tostring(c[1] or ""), c[2], c[3] }
        end
      else
        n.chunks = { { tostring(line[1] or ""), line.hl } }
      end
      for _, c in ipairs(pieces(line.right)) do
        n.right[#n.right + 1] = { tostring(c[1] or ""), c[2], c[3] }
      end
    end
    if n then
      local parts = {}
      for _, list in ipairs({ n.chunks, n.right }) do
        for _, c in ipairs(list) do
          c[1] = c[1]:gsub("\n", " ")
          parts[#parts + 1] = c[1]
        end
      end
      n.text = table.concat(parts, " ")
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
    local text = ('Nothing matches "%s"'):format(query)
    out[1] = { chunks = { { text, "NimblePanelDim" } }, right = {}, text = text }
  end
  return out
end

-- Pieces cut to w cells, ending in "…" when something was cut.
local function cut(chunks, w)
  local out, used = {}, 0
  for _, c in ipairs(chunks) do
    local cw = ui.width(c[1])
    if used + cw <= w then
      out[#out + 1] = c
      used = used + cw
    else
      local text = ui.trunc(c[1], w - used)
      if text ~= "" then
        out[#out + 1] = { text, c[2], c[3] }
        used = used + ui.width(text)
      end
      break
    end
  end
  return out, used
end

-- A line's pieces in width cells: left padding, the text, and its right part against the right
-- padding. Nothing for an empty line, so no line ends in blanks.
local function lay(n, width, left, right)
  local room = math.max(0, width - left - right)
  local rchunks, rw = cut(n.right, room)
  local lchunks, lw = cut(n.chunks, math.max(0, room - (rw > 0 and rw + 1 or 0)))
  if rw == 0 and vim.trim(table.concat(vim.tbl_map(function(c)
    return c[1]
  end, lchunks))) == "" then
    return {}
  end
  local out = { { spaces(left) } }
  vim.list_extend(out, lchunks)
  if rw > 0 then
    out[#out + 1] = { spaces(room - lw - rw) }
    vim.list_extend(out, rchunks)
  end
  return out
end

-- The longest start of word that fits in w cells, up to its last "/" there, else its last "." or
-- "-", and the rest.
local function word_part(word, w)
  local chars, used, n = vim.fn.split(word, "\\zs"), 0, 0
  for i, ch in ipairs(chars) do
    used = used + ui.width(ch)
    if used > w then
      break
    end
    n = i
  end
  local at
  for _, mark in ipairs({ "/", ".", "-" }) do
    for i = n, 2, -1 do
      if not at and chars[i] == mark then
        at = i
      end
    end
  end
  n = math.max(1, at or n)
  return table.concat(chars, "", 1, n), table.concat(chars, "", n + 1)
end

-- A details line too long for width cells, as lines: the words that do not fit go on below, under
-- the start of the piece they are in (under the line's indent when that leaves too little room).
-- A line with a right part, or marked cut, is left to lay() to cut.
local function wrap(n, width)
  local w = 0
  for _, c in ipairs(n.chunks) do
    w = w + ui.width(c[1])
  end
  if n.cut or #n.right > 0 or w <= width then
    return { n }
  end
  local out, line, used, blank, indent = {}, {}, 0, true, nil
  local function put(text, c)
    line[#line + 1] = { text, c[2], c[3] }
    used = used + ui.width(text)
  end
  local function new_line()
    local parts = {}
    for _, c in ipairs(line) do
      parts[#parts + 1] = c[1]
    end
    out[#out + 1] = { chunks = line, right = {}, text = table.concat(parts) }
    line, used, blank = { { spaces(indent) } }, indent, true
  end
  for _, c in ipairs(n.chunks) do
    local start = used
    for gap, word in c[1]:gmatch("(%s*)(%S*)") do
      if word == "" then
        if gap ~= "" and used + ui.width(gap) <= width then
          put(gap, c)
        end
      else
        if used + ui.width(gap) + ui.width(word) > width then
          if not indent then
            indent = start + #c[1]:match("^%s*")
            if width - indent < math.min(20, math.floor(width / 2)) then
              indent = #n.text:match("^%s*")
            end
          end
          if not blank then
            new_line()
          end
          gap = ""
          while word ~= "" and ui.width(word) > width - used do
            local head, rest = word_part(word, width - used)
            put(head, c)
            new_line()
            word = rest
          end
        end
        put(gap .. word, c)
        blank = false
      end
    end
  end
  if not blank then
    new_line()
  end
  out[1].heading = n.heading
  return out
end

local function wrapped(lines, width)
  local out = {}
  for _, n in ipairs(lines) do
    vim.list_extend(out, wrap(n, width))
  end
  return out
end

-- Pieces to a string and their highlights { col_start, col_end, hl, sel } in bytes.
local function join(chunks)
  local text, hls, at = {}, {}, 0
  for _, c in ipairs(chunks) do
    text[#text + 1] = c[1]
    if #c[1] > 0 then
      hls[#hls + 1] = { at, at + #c[1], c[2], c[3] }
    end
    at = at + #c[1]
  end
  return table.concat(text), hls
end

local function set_lines(buf, text)
  vim.bo[buf].modifiable = true
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, text)
  vim.bo[buf].modifiable = false
  vim.bo[buf].modified = false
end

-- Writes laid-out lines to buf with their highlights. Each line gets .text and .hls.
local function write(buf, lines, width, left, right)
  local text = {}
  vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
  for i, n in ipairs(lines) do
    text[i], n.hls = join(lay(n, width, left, right))
  end
  set_lines(buf, text)
  for i, n in ipairs(lines) do
    if n.block then
      vim.api.nvim_buf_set_extmark(buf, ns, i - 1, 0, {
        end_row = i,
        hl_group = "NimblePanelOpen",
        hl_eol = true,
        priority = 50,
      })
    end
    for _, h in ipairs(n.hls) do
      if h[3] then
        vim.api.nvim_buf_set_extmark(buf, ns, i - 1, h[1], { end_col = h[2], hl_group = h[3], priority = 100 })
      end
    end
  end
  return text
end

-- Where everything goes, for the editor's size and the tab. Rows count from the first row inside
-- the border, columns from the first column inside it.
local function layout(tab)
  local cols = vim.o.columns
  local rows = vim.o.lines - vim.o.cmdheight
  -- Side margins of 6 from 108 columns, down to 1 at 98: room for the details at 100 columns.
  local mc = cols >= 40 and math.max(1, math.min(6, math.floor((cols - 96) / 2))) or 0
  local mr = rows >= 20 and 1 or 0
  local w = math.max(math.min(3, cols), math.min(cols - 2 * mc, M.max_width))
  local h = math.max(math.min(3, rows), math.min(rows - 2 * mr, M.max_height))
  local l = {
    width = w,
    height = h,
    row = math.max(0, math.floor((rows - h) / 2)),
    col = math.max(0, math.floor((cols - w) / 2)),
    iw = math.max(1, w - 2),
    ih = math.max(1, h - 2),
  }
  -- Header, rule, field, a blank row, the list, rule, footer; on a small screen the parts go in
  -- this order until the list has a row.
  local want = { header = true, top_rule = true, field = true, gap = true, bottom_rule = true, footer = true }
  local function fixed()
    local n = 0
    for _, v in pairs(want) do
      n = n + (v and 1 or 0)
    end
    return n
  end
  for _, part in ipairs({ "gap", "top_rule", "bottom_rule", "field", "header", "footer" }) do
    if l.ih - fixed() >= 1 then
      break
    end
    want[part] = false
  end
  local r = 0
  for _, part in ipairs({ "header", "top_rule", "field", "gap" }) do
    if want[part] then
      l[part] = r
      r = r + 1
    end
  end
  l.list = r
  local bottom = l.ih
  if want.footer then
    bottom = bottom - 1
    l.footer = bottom
  end
  if want.bottom_rule then
    bottom = bottom - 1
    l.bottom_rule = bottom
  end
  l.list_rows = math.max(1, bottom - l.list)
  l.body = l.field or l.list
  l.body_end = l.list + l.list_rows - 1

  local lw = tab.list_width or LIST_WIDTH
  if tab.list_min then
    lw = math.max(tab.list_min, math.min(lw, l.iw - 1 - M.details_min))
  end
  l.wide = l.iw >= lw + 1 + M.details_min
  l.list_w = l.wide and lw or l.iw
  if l.wide then
    l.details = { col = lw + 1 + DETAILS_PAD, width = l.iw - lw - 1 - 2 * DETAILS_PAD }
  end
  return l
end

local function valid()
  return P
    and vim.api.nvim_win_is_valid(P.win)
    and vim.api.nvim_buf_is_valid(P.buf)
    and vim.api.nvim_win_is_valid(P.fwin)
    and vim.api.nvim_win_is_valid(P.dwin)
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

local function current_item()
  if not valid() then
    return nil
  end
  local line = P.lines[cursor_row()]
  return line and line.item
end

-- Items below the last row the list shows.
local function more()
  local bottom = vim.api.nvim_win_call(P.win, function()
    return vim.fn.line("w$")
  end)
  local n = 0
  for i = bottom + 1, #P.lines do
    if P.lines[i].item ~= nil then
      n = n + 1
    end
  end
  return n
end

local function summary()
  local tab = tab_module(P.tab)
  if not tab.summary then
    return "", nil
  end
  local ok, text, hl = pcall(tab.summary, ctx)
  if not ok or (type(text) ~= "string" and type(text) ~= "table") then
    return {}
  end
  return pieces(text, hl or "NimblePanelDim")
end

-- The header: "Nimble Vim", the tabs with their icons (the current one as a chip), the tab's
-- summary at the right. On a narrow panel the name goes first, then the summary, then the names of
-- the other tabs.
local function header(iw)
  local icons = require("nimblevim.ui.icons")
  local cur = tab_index(P.tab)
  local right = summary()
  local right_w = 0
  for _, c in ipairs(right) do
    right_w = right_w + ui.width(c[1])
  end
  local function build(pad, gap, name, full, with_summary)
    local chunks, w = {}, 0
    local function add(s, group)
      chunks[#chunks + 1] = { s, group }
      w = w + ui.width(s)
    end
    add(spaces(pad))
    if name then
      add("Nimble Vim", "NimblePanelTitle")
      add(spaces(gap))
    end
    for i, id in ipairs(M.tabs) do
      if i > 1 then
        add(spaces(gap))
      end
      local title = tab_module(id).title or id
      local icon = full and icons.heading(title)
      if i == cur then
        add(" " .. (icon and icon.glyph .. " " or "") .. ("%d %s "):format(i, title), "NimblePanelTabActive")
      else
        if icon then
          add(icon.glyph .. " ", icon.hl)
        end
        add(tostring(i), "NimblePanelKey")
        if full then
          add(" " .. title, "NimblePanelTab")
        end
      end
    end
    if with_summary and right_w > 0 then
      local room = iw - pad - w - right_w
      if room < gap then
        return nil
      end
      add(spaces(room))
      for _, c in ipairs(right) do
        add(c[1], c[2])
      end
    end
    return w + pad <= iw and chunks or nil
  end
  -- The tabs come closer together before the name goes, then the summary.
  for _, want in ipairs({ { true, true }, { false, true }, { false, false } }) do
    for _, gap in ipairs({ 3, 2 }) do
      local chunks = build(PAD, gap, want[1], true, want[2])
      if chunks then
        return chunks
      end
    end
  end
  return build(1, 1, false, true, false)
    or build(1, 1, false, false, false)
    or { { ui.trunc((" %d %s "):format(cur, tab_module(P.tab).title or P.tab), iw), "NimblePanelTabActive" } }
end

local FRAME_HINTS = {
  ["/"] = { "/", "filter" },
  ["["] = { "[ ]", "group" },
  ["<C-d>"] = {
    "Ctrl-d Ctrl-u",
    function()
      return scrolls_details() and "scroll details" or nil
    end,
  },
  ["<CR>"] = {
    "enter",
    function()
      local tab = tab_module(P.tab)
      return not P.l.wide and (tab.details or tab.inline) and "open/close" or nil
    end,
  },
}

-- The footer: the message, or the keys that work on this tab, and help and close at the right.
local function footer(iw)
  local tab = tab_module(P.tab)
  local keys = tab_keys(tab)
  local right = {}
  right[#right + 1] = { "?", "help", right = true, keep = true }
  if not keys.q then
    right[#right + 1] = { "q", "close", right = true, keep = true }
  end
  local opts = { gap = keyrow.gap, pad = PAD, key_hl = "NimbleKey", label_hl = "NimblePanelDim" }
  local items = {}
  local function note(text, hl)
    local room = iw - keyrow.width(right, opts) - opts.gap
    items[#items + 1] = { text = ui.trunc(text, room), hl = hl, keep = true }
  end
  if P.message then
    note(P.message, P.level == "warn" and "NimblePanelWarn" or "NimblePanelMessage")
    return keyrow.chunks(vim.list_extend(items, right), iw, opts)
  end
  if M.problem() then
    note(M.problem() .. ": fix it first, nothing is saved until then", "NimblePanelWarn")
  end
  local listed = {}
  local shown = tab_footer(tab)
  for _, lhs in ipairs(shown) do
    listed[lhs] = true
    local key, label, desc = keys[lhs], nil, nil
    if key then
      label, desc = key.label or ui.label(lhs), key.desc
    elseif FRAME_HINTS[lhs] then
      label, desc = FRAME_HINTS[lhs][1], FRAME_HINTS[lhs][2]
    end
    if type(desc) == "function" then
      desc = desc(ctx)
    end
    if desc then
      items[#items + 1] = { label, desc }
    end
  end
  if P.filter_on and not listed["/"] and not keys["/"] and shown.filter ~= false then
    items[#items + 1] = { "/", "filter" }
  end
  if P.query ~= "" and P.filter_on and not keys["<Esc>"] then
    items[#items + 1] = { "esc", "clear filter" }
  end
  local r = require("nimblevim.panel.restart")
  local pending = #r.pending()
  if pending > 0 and not keys.R then
    if r.can() then
      items[#items + 1] =
        { "R", ("restart (%d pending)"):format(pending), label_hl = "NimblePanelPending", keep = true }
    else
      items[#items + 1] =
        { text = ("%d pending: quit and start again"):format(pending), hl = "NimblePanelPending", keep = true }
    end
  end
  items = vim.list_extend(items, right)
  -- Closer together on a narrow panel, before any key is left out.
  if keyrow.width(items, opts) > iw then
    opts.gap = 2
  end
  return keyrow.chunks(items, iw, opts)
end

-- Pieces filled or cut to exactly w cells.
local function fill(chunks, w)
  local out, used = cut(chunks, w)
  out[#out + 1] = { spaces(w - used) }
  return out
end

-- The frame's buffer: border, header, rules, filter field, divider, "N more" and footer.
local function draw_frame()
  local l = P.l
  local B, R = "NimblePanelBorder", "NimblePanelRule"
  local edge = require("nimblevim.ui.frame").border
  local lw = l.list_w
  local function rule(joint)
    local out = { { "├", B } }
    if l.wide then
      vim.list_extend(out, { { string.rep("─", lw), R }, { joint, R }, { string.rep("─", l.iw - lw - 1), R } })
    else
      out[#out + 1] = { string.rep("─", l.iw), R }
    end
    out[#out + 1] = { "┤", B }
    return out
  end
  local overflow = P.overflow and l.list + l.list_rows - 1
  local function list_part(r)
    if r == l.field then
      local fw = math.max(0, lw - 4)
      local text, hl = P.query, nil
      if P.filtering then
        text = P.query .. "▏"
      elseif P.query == "" then
        text, hl = P.placeholder, "NimblePanelDim"
      end
      local field = fill({ { "  " }, ui.icon("ui.filter"), { text, hl } }, fw)
      for _, c in ipairs(field) do
        c[3] = true
      end
      local out = { { spaces(math.min(2, lw)) } }
      vim.list_extend(out, field)
      out[#out + 1] = { spaces(lw - 2 - fw) }
      return fill(out, lw)
    elseif r == overflow then
      local n = more()
      if n == 0 then
        return { { spaces(lw) } }
      end
      local text = (tab_module(P.tab).more or "%d more"):format(n)
      return fill({ { spaces(LEFT) }, ui.icon("mark.more_below"), { text, "NimblePanelDim" } }, lw)
    end
    return { { spaces(lw) } }
  end
  local rows = { { { edge[1] .. edge[2]:rep(l.iw) .. edge[3], B } } }
  for r = 0, l.ih - 1 do
    local row
    if r == l.top_rule then
      row = rule("┬")
    elseif r == l.bottom_rule then
      row = rule("┴")
    else
      local inner
      if r == l.header then
        inner = fill(header(l.iw), l.iw)
      elseif r == l.footer then
        inner = fill(footer(l.iw), l.iw)
      elseif l.wide and r >= l.body and r <= l.body_end then
        inner = list_part(r)
        vim.list_extend(inner, { { "│", R }, { spaces(l.iw - lw - 1) } })
      elseif r >= l.body and r <= l.body_end then
        inner = list_part(r)
      else
        inner = { { spaces(l.iw) } }
      end
      row = { { edge[8], B } }
      vim.list_extend(row, inner)
      row[#row + 1] = { edge[4], B }
    end
    rows[#rows + 1] = row
  end
  rows[#rows + 1] = { { edge[7] .. edge[6]:rep(l.iw) .. edge[5], B } }

  local text, all = {}, {}
  for i, row in ipairs(rows) do
    text[i], all[i] = join(row)
  end
  set_lines(P.fbuf, text)
  vim.api.nvim_buf_clear_namespace(P.fbuf, ns, 0, -1)
  for i, hls in ipairs(all) do
    for _, h in ipairs(hls) do
      if h[4] == true then
        vim.api.nvim_buf_set_extmark(
          P.fbuf,
          ns,
          i - 1,
          h[1],
          { end_col = h[2], hl_group = "NimblePanelField", priority = 90 }
        )
      end
      if h[3] then
        vim.api.nvim_buf_set_extmark(P.fbuf, ns, i - 1, h[1], { end_col = h[2], hl_group = h[3], priority = 100 })
      end
    end
  end
end

-- The cursor row's pieces in their selected look.
local function select_row(row)
  vim.api.nvim_buf_clear_namespace(P.buf, ns_sel, 0, -1)
  local line = P.lines[row]
  if not (line and line.item ~= nil) then
    return
  end
  for _, h in ipairs(line.hls or {}) do
    local group = h[4]
    if group == nil then
      group = SELECTED[h[3] or ""]
      if group == nil then
        group = not vim.startswith(h[3] or "", "NimbleIcon") and "NimblePanelSel"
      end
    end
    if group then
      vim.api.nvim_buf_set_extmark(P.buf, ns_sel, row - 1, h[1], { end_col = h[2], hl_group = group, priority = 150 })
    end
  end
  vim.api.nvim_buf_set_extmark(P.buf, ns_sel, row - 1, 0, {
    virt_text = { { require("nimblevim.ui.mark").bar, "NimbleSelectBar" } },
    virt_text_pos = "overlay",
    virt_text_win_col = 0,
    priority = 10000,
  })
end

local function help_lines()
  local tab = tab_module(P.tab)
  local keys = tab_keys(tab)
  local lines = { ui.title("Keys in " .. (tab.title or P.tab)), "" }
  local function add(label, desc)
    lines[#lines + 1] = { { ui.INDENT }, { ui.pad(label, 16), "NimblePanelKey" }, { desc } }
  end
  local order = vim.tbl_keys(keys)
  table.sort(order)
  for _, lhs in ipairs(order) do
    local key = keys[lhs]
    local desc = key.desc
    if type(desc) == "function" then
      desc = desc(ctx)
    end
    if desc and key.fn then
      add(key.label or ui.label(lhs), desc)
    end
  end
  lines[#lines + 1] = ""
  add("j k", "move")
  add("gg G", "first, last row")
  add("Ctrl-f Ctrl-b", "page down, up")
  add("Ctrl-d Ctrl-u", scrolls_details() and "scroll the details" or "half a page down, up")
  add("[ ]", "previous, next group")
  add("/", "filter")
  if not P.l.wide and (tab.details or tab.inline) then
    add("enter", "open or close the details")
  end
  add("tab shift-tab", "next, previous tab")
  add("1-" .. #M.tabs, "go to a tab")
  if #require("nimblevim.panel.restart").pending() > 0 then
    add("R", "restart")
  end
  add("?", "close this help")
  add("esc", "close the help, clear the filter, or close")
  add("q", "close")
  return lines
end

-- The details pane: the help, or the details of the row under the cursor.
local function draw_details()
  local l = P.l
  if not l.wide then
    return
  end
  local lines, key = {}, nil
  if P.help then
    lines, key = help_lines(), "\0help"
  else
    local item = current_item()
    local tab = tab_module(P.tab)
    if item ~= nil and tab.details then
      key = key_of(item)
      local ok, res = xpcall(tab.details, debug.traceback, ctx, item)
      lines = ok and res or { { "The details could not be shown: " .. first_line(res), hl = "NimblePanelWarn" } }
    end
  end
  local view = P.details_key == key and vim.api.nvim_win_call(P.dwin, vim.fn.winsaveview)
  write(P.dbuf, wrapped(normalise(lines), l.details.width), l.details.width, 0, 0)
  vim.api.nvim_win_call(P.dwin, function()
    vim.fn.winrestview(view or { topline = 1, lnum = 1 })
  end)
  P.details_key = key
end

-- What follows the cursor: the selected look, the details, the footer and the "N more" line.
local function refresh()
  if not valid() then
    return
  end
  local row = cursor_row()
  local line = P.lines[row]
  if line and line.item ~= nil then
    P.cursor[P.tab] = key_of(line.item)
  end
  select_row(row)
  draw_details()
  draw_frame()
end

local function set_row(row)
  row = math.max(1, math.min(row, #P.lines))
  vim.api.nvim_win_set_cursor(P.win, { row, 0 })
  local key = P.lines[row] and P.lines[row].item ~= nil and key_of(P.lines[row].item)
  if key ~= nil then
    P.cursor[P.tab] = key
  end
end

-- Shows the first rows too, when the cursor is on the first item, so its heading shows.
local function top_if_first(row, rows)
  if row == rows[1] then
    vim.api.nvim_win_call(P.win, function()
      vim.fn.winrestview({ topline = 1 })
    end)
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
  top_if_first(target, rows)
  refresh()
end

-- Moves the cursor about rows down (up when negative) to an item, and the view by as much.
local function page(rows)
  local items = item_lines()
  if #items == 0 then
    return
  end
  local cur = cursor_row()
  local target
  if rows > 0 then
    target = vim.iter(items):find(function(r)
      return r >= cur + rows
    end) or items[#items]
  else
    target = vim.iter(items):rev():find(function(r)
      return r <= cur + rows
    end) or items[1]
  end
  local height = vim.api.nvim_win_get_height(P.win)
  local top = vim.api.nvim_win_call(P.win, function()
    return vim.fn.line("w0")
  end) + target - cur
  top = math.max(1, target - height + 1, math.min(top, target, #P.lines - height + 1))
  while top < target and P.lines[top].text == "" and not P.lines[top].block do
    top = top + 1
  end
  set_row(target)
  vim.api.nvim_win_call(P.win, function()
    vim.fn.winrestview({ topline = top })
  end)
  top_if_first(target, items)
  refresh()
end

-- The first item under each heading.
local function group_starts()
  local starts, after = {}, true
  for i, line in ipairs(P.lines) do
    if line.heading and line.text ~= "" then
      after = true
    elseif line.item ~= nil and after then
      starts[#starts + 1] = i
      after = false
    end
  end
  return starts
end

local function jump_group(step)
  local starts, cur = group_starts(), cursor_row()
  local target
  if step > 0 then
    target = vim.iter(starts):find(function(r)
      return r > cur
    end)
  else
    target = vim.iter(starts):rev():find(function(r)
      return r < cur
    end)
  end
  if target then
    set_row(target)
    top_if_first(target, item_lines())
    refresh()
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

local function place(win, config)
  config.relative = "editor"
  vim.api.nvim_win_set_config(win, config)
end

local function place_windows(l)
  local list_h = l.list_rows
  P.overflow = #P.lines > l.list_rows and l.list_rows > 1
  if P.overflow then
    list_h = l.list_rows - 1
  end
  place(P.bwin, require("nimblevim.ui.frame").cover())
  place(P.fwin, { row = l.row, col = l.col, width = l.width, height = l.height })
  place(P.win, { row = l.row + 1 + l.list, col = l.col + 1, width = l.list_w, height = list_h })
  if l.wide then
    place(P.dwin, {
      row = l.row + 1 + l.body,
      col = l.col + 1 + l.details.col,
      width = math.max(1, l.details.width),
      height = l.body_end - l.body + 1,
      hide = false,
    })
  else
    place(P.dwin, { row = 0, col = 0, width = 1, height = 1, hide = true })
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
  local l = layout(tab)
  P.l = l
  P.placeholder = tab.placeholder or "type to filter"
  ctx.tab, ctx.query = P.tab, P.query
  ctx.arg = P.args[P.tab]
  P.args[P.tab] = nil
  P.state[P.tab] = P.state[P.tab] or {}
  ctx.state = P.state[P.tab]
  ctx.width = math.max(1, l.list_w - LEFT - RIGHT)
  ctx.height = l.list_rows
  ctx.narrow = not l.wide
  ctx.details_width = l.wide and l.details.width or math.max(1, l.list_w - LEFT - RIGHT - #INLINE)

  local lines
  if P.help and not l.wide then
    lines = normalise(help_lines())
    P.filter_on = false
  else
    local ok, res, opts = xpcall(tab.render, debug.traceback, ctx)
    if not ok then
      res, opts = { { "This tab could not be shown: " .. first_line(res), hl = "NimblePanelWarn" } }, { filter = false }
    end
    opts = type(opts) == "table" and opts or {}
    P.filter_on = opts.filter ~= false
    lines = normalise(res)
    if P.filter_on and P.query ~= "" then
      lines = filtered(tab, lines, P.query)
    end
  end
  -- Narrow: the open row's details, inline under it.
  local open = P.open[P.tab]
  if not l.wide and open ~= nil and not P.help and (tab.inline or tab.details) then
    for i, line in ipairs(lines) do
      if line.item ~= nil and key_of(line.item) == open then
        local ok, res = xpcall(tab.inline or tab.details, debug.traceback, ctx, line.item)
        if not ok then
          res = { { "The details could not be shown: " .. first_line(res), hl = "NimblePanelWarn" } }
        end
        local block = normalise(res)
        for _, b in ipairs(block) do
          table.insert(b.chunks, 1, { INLINE })
          b.block = true
        end
        local next_line = lines[i + 1]
        if next_line and next_line.text ~= "" then
          block[#block + 1] = { chunks = {}, right = {}, text = "" }
        end
        for j, b in ipairs(block) do
          table.insert(lines, i + j, b)
        end
        break
      end
    end
  end
  if #lines == 0 then
    lines = { { chunks = {}, right = {}, text = "" } }
  end
  P.lines = lines
  write(P.buf, lines, l.list_w, LEFT, RIGHT)
  place_windows(l)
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
  if target then
    top_if_first(target, rows)
  end
  P.drawn = P.tab
  refresh()
end

local function message(text, level)
  if not P then
    return
  end
  P.message = text and first_line(text) or nil
  P.level = level
  if valid() then
    draw_frame()
  end
end

local function switch(id, arg)
  if not P or not tab_index(id) then
    return
  end
  if id ~= P.tab then
    P.query = ""
    P.message = nil
    P.help = false
  end
  P.tab = id
  if arg ~= nil then
    P.args[id] = arg
  end
  draw()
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
  local function go()
    M.close()
    local _, err = r.restart()
    if err then
      vim.notify("Nimble Vim: " .. err, vim.log.levels.WARN)
    end
  end
  local jobs = r.terminals()
  if #jobs > 0 then
    return r.ask(jobs, go)
  end
  go()
end

local function scroll_or_page(key, step)
  if scrolls_details() then
    vim.api.nvim_win_call(P.dwin, function()
      vim.cmd("normal! " .. vim.keycode(key))
    end)
  else
    page(step * math.max(1, math.floor(vim.api.nvim_win_get_height(P.win) / 2)))
  end
end

local function frame_keys()
  local keys = {
    q = M.close,
    ["<Esc>"] = function()
      if P.help then
        P.help = false
        draw()
      elseif P.query ~= "" and P.filter_on then
        P.query = ""
        draw()
      else
        M.close()
      end
    end,
    ["?"] = function()
      P.help = not P.help
      draw()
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
    ["]"] = function()
      jump_group(1)
    end,
    ["["] = function()
      jump_group(-1)
    end,
    ["<C-d>"] = function()
      scroll_or_page("<C-d>", 1)
    end,
    ["<C-u>"] = function()
      scroll_or_page("<C-u>", -1)
    end,
    ["<C-f>"] = function()
      page(math.max(1, vim.api.nvim_win_get_height(P.win) - 2))
    end,
    ["<C-b>"] = function()
      page(-math.max(1, vim.api.nvim_win_get_height(P.win) - 2))
    end,
    ["<CR>"] = function()
      local tab = tab_module(P.tab)
      local item = current_item()
      if P.l.wide or item == nil or not (tab.details or tab.inline) then
        return
      end
      local key = key_of(item)
      P.open[P.tab] = P.open[P.tab] ~= key and key or nil
      draw()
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
  P.message = nil
  if key and key.fn and key.saves and M.problem() then
    P.message, P.level = "Not saved: " .. M.problem() .. ", fix it first", "warn"
    return draw()
  end
  if key and key.fn then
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
  if valid() then
    draw_frame()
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

-- No terminal cursor while the list has focus: the band and the mark show the row. Its own entry of
-- 'guicursor' (ui/sidebar.lua), so the start screen's and the sidebars' entries stay as they are.
local function cursor(hide)
  sidebar.cursor(hide, "NimblePanelCursor")
end

function M.close()
  local p = P
  P = nil
  if not p then
    return
  end
  cursor(false)
  require("nimblevim.state").shown(false)
  pcall(vim.api.nvim_del_augroup_by_id, p.group)
  for _, win in ipairs({ p.win, p.dwin, p.fwin, p.bwin }) do
    if win and vim.api.nvim_win_is_valid(win) then
      pcall(vim.api.nvim_win_close, win, true)
    end
  end
  for _, buf in ipairs({ p.buf, p.dbuf, p.fbuf, p.bbuf }) do
    if buf and vim.api.nvim_buf_is_valid(buf) then
      pcall(vim.api.nvim_buf_delete, buf, { force = true })
    end
  end
end

local function scratch(filetype)
  local buf = vim.api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = "wipe"
  vim.bo[buf].swapfile = false
  vim.bo[buf].filetype = filetype
  vim.b[buf].miniindentscope_disable = true
  return buf
end

local function window(buf, enter, config, normal)
  local win = vim.api.nvim_open_win(
    buf,
    enter,
    vim.tbl_extend("force", {
      relative = "editor",
      row = 0,
      col = 0,
      width = 1,
      height = 1,
      style = "minimal",
      border = "none",
      focusable = enter,
      noautocmd = not enter,
    }, config)
  )
  vim.wo[win].wrap = false
  vim.wo[win].winhighlight = table.concat({
    "Normal:" .. normal,
    "NormalFloat:" .. normal,
    "EndOfBuffer:" .. normal,
    "CursorLine:NimblePanelCursorLine",
  }, ",")
  return win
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

  local buf = scratch("nimblepanel")
  pcall(vim.api.nvim_buf_set_name, buf, "Nimble panel")
  local bbuf, fbuf, dbuf = scratch("nimblepanelframe"), scratch("nimblepanelframe"), scratch("nimblepaneldetails")
  local ok, err = pcall(function()
    local bwin = window(bbuf, false, require("nimblevim.ui.frame").cover(48), "NimblePanelBackdrop")
    vim.wo[bwin].winblend = require("nimblevim.ui.frame").blend
    local fwin = window(fbuf, false, { zindex = 50 }, "NimblePanelNormal")
    local dwin = window(dbuf, false, { zindex = 51 }, "NimblePanelNormal")
    local win = window(buf, true, { zindex = 51 }, "NimblePanelNormal")
    return { win = win, fwin = fwin, dwin = dwin, bwin = bwin }
  end)
  if not ok then
    for _, b in ipairs({ buf, bbuf, fbuf, dbuf }) do
      pcall(vim.api.nvim_buf_delete, b, { force = true })
    end
    vim.notify("Nimble Vim: could not open the panel: " .. tostring(err), vim.log.levels.WARN)
    return
  end
  local wins = err
  local win = wins.win
  vim.wo[win].cursorline = true
  vim.wo[win].scrolloff = 0
  vim.wo[win].sidescrolloff = 0

  local group = vim.api.nvim_create_augroup("nimblevim_panel", { clear = true })
  P = {
    win = win,
    buf = buf,
    fwin = wins.fwin,
    fbuf = fbuf,
    dwin = wins.dwin,
    dbuf = dbuf,
    bwin = wins.bwin,
    bbuf = bbuf,
    group = group,
    tab = tab,
    query = "",
    args = { [tab] = arg },
    state = {},
    cursor = {},
    open = {},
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
    is_open = function(item)
      return P ~= nil and item ~= nil and P.open[P.tab] == key_of(item)
    end,
    open = function(item, open)
      if P then
        P.open[P.tab] = open ~= false and item ~= nil and key_of(item) or nil
      end
    end,
  }

  vim.api.nvim_create_autocmd("VimResized", {
    group = group,
    callback = function()
      if P then
        draw()
      end
    end,
  })
  local function focused()
    if P and P.win == win then
      cursor(vim.api.nvim_get_current_win() == win)
    end
  end
  vim.api.nvim_create_autocmd("ColorScheme", {
    group = group,
    callback = function()
      ui.highlights()
      focused()
    end,
  })
  -- Later: a dialog over the panel (panel/restart.lua) puts 'guicursor' back as it found it once
  -- focus is back here.
  vim.api.nvim_create_autocmd("WinEnter", {
    group = group,
    buffer = buf,
    callback = function()
      vim.schedule(focused)
    end,
  })
  vim.api.nvim_create_autocmd("CursorMoved", { group = group, buffer = buf, callback = refresh })
  vim.api.nvim_create_autocmd("WinScrolled", {
    group = group,
    pattern = tostring(win),
    callback = function()
      if valid() then
        draw_frame()
      end
    end,
  })
  vim.api.nvim_create_autocmd("WinLeave", {
    group = group,
    buffer = buf,
    callback = function()
      -- Now: the start screen keeps 'guicursor' as it finds it on entering.
      cursor(false)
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
  for _, w in pairs(wins) do
    vim.api.nvim_create_autocmd("WinClosed", { group = group, pattern = tostring(w), callback = closed })
  end
  vim.api.nvim_create_autocmd("BufWipeout", { group = group, buffer = buf, callback = closed })
  cursor(true)
  draw()
end

-- For tests: the list as text, the header, footer, filter field and details as shown, the
-- panel's windows and buffers, and the filter.
function M.lines()
  if not valid() then
    return {}
  end
  return vim.api.nvim_buf_get_lines(P.buf, 0, -1, false)
end

local function frame_row(r)
  if not (valid() and r) then
    return nil
  end
  local line = vim.api.nvim_buf_get_lines(P.fbuf, r + 1, r + 2, false)[1] or ""
  return vim.fn.strcharpart(line, 1, vim.fn.strchars(line) - 2)
end

function M.header()
  return vim.trim(frame_row(P and P.l.header) or "")
end

function M.footer()
  return vim.trim(frame_row(P and P.l.footer) or "")
end

function M.field()
  local row = frame_row(P and P.l.field)
  return row and vim.trim(vim.fn.strcharpart(row, 0, P.l.list_w)) or ""
end

-- The details as shown: the pane beside the list, or the block open under a row when narrow.
function M.details()
  if not valid() then
    return {}
  end
  if P.l.wide then
    return vim.api.nvim_buf_get_lines(P.dbuf, 0, -1, false)
  end
  local out = {}
  local text = vim.api.nvim_buf_get_lines(P.buf, 0, -1, false)
  for i, line in ipairs(P.lines) do
    if line.block then
      out[#out + 1] = text[i]:sub(LEFT + #INLINE + 1)
    end
  end
  return out
end

function M.info()
  if not P then
    return nil
  end
  return {
    win = P.win,
    buf = P.buf,
    frame = P.fwin,
    frame_buf = P.fbuf,
    details = P.dwin,
    details_buf = P.dbuf,
    tab = P.tab,
    query = P.query,
    message = P.message,
    level = P.level,
    narrow = P.l and not P.l.wide,
    layout = P.l,
  }
end

function M.filter(query)
  if valid() then
    P.query = query or ""
    P.cursor[P.tab] = nil
    draw()
  end
end

return M
