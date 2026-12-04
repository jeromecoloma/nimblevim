-- A framed window over the editor, in the padded style: a fading backdrop, a square border, a header
-- row (title left, count right), an optional field, a body, and a rule with a key row at the
-- bottom. Text is inset `pad` cells from the border.
--
--   ┌──────────────────────────────┐
--   │  Find files           5 of 20│   header (then a blank row)
--   │  ▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒  │   field (then a blank row)
--   │  body                        │
--   ├──────────────────────────────┤   rule, joined to the border
--   │  enter open         esc close│   keys
--   └──────────────────────────────┘
--
-- A frame with a side area (a preview) can have a divider: a rule down the inner height, joined to
-- the top and bottom edges and to the key row's rule. Joins sit on the border, which Neovim draws
-- with one character per edge, so each is a one-cell window over it.
-- M.layout() only computes, so plugins that make their own windows (Telescope create_layout,
-- lazy.nvim, Mason, neotest) can use the same sizes and places. M.open() makes the windows.
local M = {}

local keyrow = require("nimblevim.ui.keyrow")

-- The backdrop's winblend: the editor behind a window shows at 0.2 over the editor colour, so its
-- text #d6deeb lands on #3e4654, the nearest blend to the drawn fade (#3a465a), and the bars behind
-- fade to the editor colour. The same for every window over the editor that takes focus; lazy.nvim
-- and Mason take it as `backdrop`.
M.blend = 20
-- Blank cells between the border and the text, each side.
M.pad = 2

-- The border of every window over the editor: square, thin lines. Its cells take the window's
-- background, the editor colour (NimbleFrameBorder), so nothing shows either side of the line. In
-- nvim_open_win() order: top left, top, top right, right, bottom right, bottom, bottom left, left.
M.border = { "┌", "─", "┐", "│", "┘", "─", "└", "│" }

local EDGES = { top = { 1, 2, 3 }, right = { 3, 4, 5 }, bottom = { 5, 6, 7 }, left = { 7, 8, 1 } }

-- M.border without the edges named ("top", "right", "bottom", "left") and their corners: for a
-- frame made of more than one window.
function M.border_without(...)
  local out = vim.deepcopy(M.border)
  for _, edge in ipairs({ ... }) do
    for _, i in ipairs(EDGES[edge]) do
      out[i] = ""
    end
  end
  return out
end

local ns = vim.api.nvim_create_namespace("nimblevim.frame")
local count = 0
-- The frames open now, with a fading layer (M.open() with a backdrop).
local shown = {}

-- Fired as User NimbleFrame when a frame with a fading layer opens, moves or closes.
local function changed()
  vim.api.nvim_exec_autocmds("User", { pattern = "NimbleFrame", modeline = false })
end

-- The outer rectangles ({ row, col, width, height }, editor cells) of the frames open now that fade
-- the screen behind them.
function M.covers()
  local out = {}
  for f in pairs(shown) do
    if f:valid() then
      out[#out + 1] = f.layout.outer
    end
  end
  return out
end

-- The border's thickness on each side, for any 'winborder' value or nvim_open_win() border.
---@return { top: integer, right: integer, bottom: integer, left: integer }
function M.border_sizes(border)
  border = border or M.border
  if border == "none" or border == "" then
    return { top = 0, right = 0, bottom = 0, left = 0 }
  elseif border == "shadow" then
    return { top = 0, right = 1, bottom = 1, left = 0 }
  elseif type(border) == "string" then
    return { top = 1, right = 1, bottom = 1, left = 1 }
  end
  local function edge(i)
    local c = border[(i - 1) % #border + 1]
    c = type(c) == "table" and c[1] or c
    return (c and c ~= "") and 1 or 0
  end
  return { top = edge(2), right = edge(4), bottom = edge(6), left = edge(8) }
end

local function size(value, whole)
  if value and value > 0 and value <= 1 and math.floor(value) ~= value then
    return math.floor(whole * value)
  end
  return value and math.floor(value)
end

local function clamp(v, lo, hi)
  return math.max(lo, math.min(v, hi))
end

-- Where the frame goes, from opts.at:
--   "center" (default)
--   "cursor": under the cursor's line, the text column lined up with the cursor
--   { row = r, col = c }: under screen row r, text lined up with screen column c (both 0-based);
--     above the row when it does not fit below
--   { top = , bottom = , left = , right = }: distances from the screen edges; an axis left out is
--     centred
local function place(opts, screen, w, h, border)
  local at = opts.at or "center"
  local margin = opts.margin or 1
  local max_row = math.max(0, screen.lines - h)
  local max_col = math.max(0, screen.columns - w)
  local row = math.floor((screen.lines - h) / 2)
  local col = math.floor((screen.columns - w) / 2)
  if at == "cursor" then
    at = screen.cursor or { row = 0, col = 0 }
  end
  if type(at) == "table" and at.row then
    col = at.col - border.left - M.pad
    row = at.row + 1
    if row + h > screen.lines and at.row - h >= 0 then
      row = at.row - h
    end
    return clamp(row, 0, max_row), clamp(col, 0, max_col)
  elseif type(at) == "table" then
    if at.top then
      row = at.top
    elseif at.bottom then
      row = screen.lines - h - at.bottom
    end
    if at.left then
      col = at.left
    elseif at.right then
      col = screen.columns - w - at.right
    end
    return clamp(row, 0, max_row), clamp(col, 0, max_col)
  end
  return clamp(row, math.min(margin, max_row), max_row), clamp(col, math.min(margin, max_col), max_col)
end

local function rect(row, col, w, h)
  return { row = row, col = col, width = w, height = h }
end

-- The sizes and places of a frame, in editor cells (0-based, as nvim_open_win takes them with
-- relative = "editor"). Nothing is drawn.
--
-- opts:
--   width, height   outer size, border included: cells, or a fraction below 1 of the screen. Left
--                   out: fits the content (title, count, keys, body_width, body_height).
--   body_width      content width of the body when width is left out (without padding)
--   body_height     body rows when height is left out (default 0)
--   title, count    strings; either makes the header row
--   icon            an icon role or role name (ui/icons.lua), drawn before the title
--   field           true: a one-row field under the header, inset pad cells each side
--   keys            key row items (see ui/keyrow.lua); makes the rule and key row
--   side            cells (or a fraction of the inner width) kept at the right for the whole inner
--                   height, e.g. a preview; header, field, body, rule and keys take the rest
--   divider         true: the side's first column is a rule between the two (layout.divider), and
--                   the side starts after it
--   border          as nvim_open_win takes it (default M.border)
--   at              see place() above
--   margin          cells kept free around a centred frame (default 1)
-- screen: { columns, lines, cursor = { row, col } } (default: the editor and its cursor)
--
-- Returns { outer, inner, header?, field?, body, rule?, keys?, side?, divider?, pad, border, config }:
-- every section a { row, col, width, height } in editor cells, divider the column of the rule; a
-- section's line in the frame's buffer is section.row - inner.row. config is ready for
-- nvim_open_win().
function M.layout(opts, screen)
  opts = opts or {}
  screen = screen or M.screen()
  local border = M.border_sizes(opts.border)
  local bw, bh = border.left + border.right, border.top + border.bottom
  local margin = opts.margin or 1
  local header = opts.title ~= nil or opts.count ~= nil
  local footer = opts.keys ~= nil

  local max_w = math.max(1, screen.columns - 2 * margin)
  local w = size(opts.width, screen.columns)
  if not w then
    local need = opts.body_width or 0
    if header then
      local title = (opts.icon and 2 or 0) + vim.api.nvim_strwidth(opts.title or "")
      need = math.max(need, title + vim.api.nvim_strwidth(opts.count or "") + 3)
    end
    if footer then
      need = math.max(need, keyrow.width(opts.keys))
    end
    w = need + 2 * M.pad + bw + (type(opts.side) == "number" and opts.side >= 1 and opts.side or 0)
  end
  w = clamp(w, math.min(bw + 1, max_w), max_w)
  local iw = w - bw

  -- Rows from the top of the inner area: header, blank, field, blank, body, rule, keys.
  local fixed = 0
  if header then
    fixed = fixed + 2
  end
  if opts.field then
    fixed = fixed + 2
  end
  if footer then
    fixed = fixed + 2
  end
  local max_h = math.max(1, screen.lines - 2 * margin)
  local h = size(opts.height, screen.lines) or (fixed + (opts.body_height or 0) + bh)
  h = clamp(h, math.min(bh + 1, max_h), max_h)
  local ih = h - bh

  local row, col = place(opts, screen, w, h, border)
  local inner = rect(row + border.top, col + border.left, iw, ih)

  local side_w = size(opts.side, iw) or 0
  side_w = clamp(side_w, 0, iw)
  local mw = iw - side_w

  local out = {
    outer = rect(row, col, w, h),
    inner = inner,
    pad = M.pad,
    border = border,
    config = {
      relative = "editor",
      row = row,
      col = col,
      width = math.max(1, iw),
      height = math.max(1, ih),
      border = opts.border or M.border,
    },
  }
  if side_w > 0 then
    out.side = rect(inner.row, inner.col + mw, side_w, ih)
    if opts.divider and side_w > 1 then
      out.divider = inner.col + mw
      out.side = rect(inner.row, inner.col + mw + 1, side_w - 1, ih)
    end
  end
  local top, bottom = inner.row, inner.row + ih
  if header then
    out.header = rect(top, inner.col, mw, 1)
    top = top + 2
  end
  if opts.field then
    out.field = rect(top, inner.col + M.pad, math.max(0, mw - 2 * M.pad), 1)
    top = top + 2
  end
  if footer then
    out.keys = rect(bottom - 1, inner.col, mw, 1)
    out.rule = rect(bottom - 2, inner.col, mw, 1)
    bottom = bottom - 2
  end
  out.body = rect(top, inner.col, mw, math.max(0, bottom - top))
  return out
end

-- The editor's size and the cursor's screen cell (0-based), as M.layout() reads them.
function M.screen()
  local pos = vim.fn.screenpos(0, vim.fn.line("."), vim.fn.col("."))
  return {
    columns = vim.o.columns,
    lines = vim.o.lines,
    cursor = { row = math.max(0, pos.row - 1), col = math.max(0, pos.col - 1) },
  }
end

-- Chunks { text, hl } to a string and its highlights.
local function join(chunks)
  local text, hls, at = {}, {}, 0
  for _, c in ipairs(chunks) do
    text[#text + 1] = c[1]
    if c[2] then
      hls[#hls + 1] = { at, at + #c[1], c[2] }
    end
    at = at + #c[1]
  end
  return table.concat(text), hls
end

local function trunc(s, w)
  return require("nimblevim.panel.ui").trunc(s, w)
end

local Frame = {}
Frame.__index = Frame

function Frame:valid()
  return not self.closed and vim.api.nvim_win_is_valid(self.win)
end

-- Every line of the buffer, from the layout and the stored title, count, body and keys.
function Frame:render()
  if not self:valid() then
    return
  end
  local l = self.layout
  local top = l.inner.row
  local lines, hls = {}, {}
  for i = 1, l.inner.height do
    lines[i] = ""
  end
  local function put(r, chunks)
    local line = r - top + 1
    if line < 1 or line > #lines then
      return
    end
    local text, hl = join(chunks)
    lines[line] = text
    hls[line] = hl
  end
  local pad = string.rep(" ", l.pad)
  if l.header then
    local inner = l.header.width - 2 * l.pad
    local icon = self.opts.icon and require("nimblevim.ui.icons").chunk(self.opts.icon) or { "" }
    local iw = vim.api.nvim_strwidth(icon[1])
    local cnt = trunc(self.opts.count or "", inner)
    local cw = vim.api.nvim_strwidth(cnt)
    local title = trunc(self.opts.title or "", math.max(0, inner - iw - cw - (cw > 0 and 1 or 0)))
    local gap = inner - iw - vim.api.nvim_strwidth(title) - cw
    put(l.header.row, {
      { pad },
      icon,
      { title, self.opts.title_hl or "NimbleFrameTitle" },
      { string.rep(" ", gap) },
      { cnt, "NimbleFrameCount" },
    })
  end
  if l.field then
    put(l.field.row, { { pad }, { string.rep(" ", l.field.width), "NimbleField" } })
  end
  for i, line in ipairs(self.body or {}) do
    if i > l.body.height then
      break
    end
    put(l.body.row + i - 1, vim.list_extend({ { pad } }, type(line) == "table" and line or { { line } }))
  end
  if l.rule then
    put(l.rule.row, { { string.rep("─", l.rule.width), "NimbleRule" } })
  end
  if l.keys then
    put(l.keys.row, keyrow.chunks(self.opts.keys, l.keys.width, { pad = l.pad }))
  end
  for _, r in ipairs(self.rules or {}) do
    put(r, { { string.rep("─", l.inner.width), "NimbleRule" } })
  end
  local buf = self.buf
  vim.bo[buf].modifiable = true
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].modifiable = false
  vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
  for line, list in pairs(hls) do
    for _, h in ipairs(list) do
      vim.api.nvim_buf_set_extmark(buf, ns, line - 1, h[1], { end_col = h[2], hl_group = h[3] })
    end
  end
  if l.divider then
    local rule = l.rule and l.rule.row - top
    for line = 0, #lines - 1 do
      vim.api.nvim_buf_set_extmark(buf, ns, line, 0, {
        virt_text = { { line == rule and "┤" or "│", "NimbleRule" } },
        virt_text_pos = "overlay",
        virt_text_win_col = l.divider - l.inner.col,
      })
    end
  end
  self:join()
end

-- Where the rules and the divider meet the border: { row, col, char } in editor cells.
local function joins(l, rules)
  local out = {}
  local o, b = l.outer, l.border
  local left, right = o.col, o.col + o.width - 1
  local function across(row, to_right)
    if b.left > 0 then
      out[#out + 1] = { row, left, "├" }
    end
    if to_right and b.right > 0 then
      out[#out + 1] = { row, right, "┤" }
    end
  end
  if l.rule then
    across(l.rule.row, not l.side)
  end
  for _, r in ipairs(rules or {}) do
    across(r, true)
  end
  if l.divider then
    if b.top > 0 then
      out[#out + 1] = { o.row, l.divider, "┬" }
    end
    if b.bottom > 0 then
      out[#out + 1] = { o.row + o.height - 1, l.divider, "┴" }
    end
  end
  return out
end

-- One-cell windows over a border, for joins: want is a list of { row, col, char } in editor cells,
-- wins the windows a call before returned (reused, moved, closed when no longer wanted). Returns
-- the windows. Frames use it, and so can a window with a border of its own (completion).
function M.place_joins(wins, want, zindex)
  wins = wins or {}
  for i, j in ipairs(want) do
    local config = { relative = "editor", row = j[1], col = j[2], width = 1, height = 1, zindex = zindex }
    local win = wins[i]
    if win and vim.api.nvim_win_is_valid(win) then
      vim.api.nvim_win_set_config(win, config)
    else
      local buf = vim.api.nvim_create_buf(false, true)
      vim.bo[buf].bufhidden = "wipe"
      config = vim.tbl_extend(
        "force",
        config,
        { style = "minimal", border = "none", focusable = false, noautocmd = true }
      )
      win = vim.api.nvim_open_win(buf, false, config)
      vim.wo[win].winhighlight = "Normal:NimbleFrameBorder,NormalFloat:NimbleFrameBorder"
      wins[i] = win
    end
    vim.api.nvim_buf_set_lines(vim.api.nvim_win_get_buf(win), 0, -1, false, { j[3] })
  end
  for i = #wins, #want + 1, -1 do
    pcall(vim.api.nvim_win_close, wins[i], true)
    wins[i] = nil
  end
  return wins
end

-- Kept apart from self.wins: moving a join must not close the frame.
function Frame:join()
  self.joins = M.place_joins(self.joins, joins(self.layout, self.rules), self.zindex + 1)
end

function Frame:set_title(title)
  self.opts.title = title
  self:render()
end

function Frame:set_count(text)
  self.opts.count = text
  self:render()
end

function Frame:set_keys(items)
  self.opts.keys = items
  self:render()
end

-- Body lines, from the first body row: strings or { { text, hl }, ... } chunk lists. The padding
-- is added here, so a selected row's bar (ui/mark.lua) lands in the first cell.
function Frame:set_body(lines)
  self.body = lines
  self:render()
end

-- More rules across the whole inner width, joined to the border, at these editor rows.
function Frame:set_rules(rows)
  self.rules = rows
  self:render()
end

-- Another window that closes with the frame, and closes it when it goes (a prompt, a terminal).
function Frame:attach(win)
  self.wins[#self.wins + 1] = win
end

function Frame:map(lhs, fn, mode)
  vim.keymap.set(mode or "n", lhs, fn, { buffer = self.buf, nowait = true, silent = true })
end

-- Recomputes the layout for the screen as it is now, moves the windows and redraws.
function Frame:relayout()
  if not self:valid() then
    return
  end
  local screen = M.screen()
  screen.cursor = self.anchor
  self.layout = M.layout(self.opts, screen)
  local config = vim.tbl_extend("force", self.layout.config, {})
  config.border = nil
  vim.api.nvim_win_set_config(self.win, config)
  if self.backdrop and vim.api.nvim_win_is_valid(self.backdrop) then
    vim.api.nvim_win_set_config(self.backdrop, M.cover())
  end
  self:render()
  if self.opts.on_resize then
    self.opts.on_resize(self)
  end
  if shown[self] then
    changed()
  end
end

function Frame:close()
  if self.closed then
    return
  end
  self.closed = true
  pcall(vim.api.nvim_del_augroup_by_id, self.group)
  for _, win in ipairs(vim.list_extend(vim.list_extend({}, self.wins), self.joins or {})) do
    if vim.api.nvim_win_is_valid(win) then
      pcall(vim.api.nvim_win_close, win, true)
    end
  end
  if self.opts.on_close then
    self.opts.on_close(self)
  end
  if shown[self] then
    shown[self] = nil
    changed()
  end
end

-- The config of a backdrop over the whole screen.
function M.cover(zindex)
  local c = {
    relative = "editor",
    row = 0,
    col = 0,
    width = vim.o.columns,
    height = vim.o.lines,
  }
  if zindex then
    c.zindex = zindex
    c.style = "minimal"
    c.focusable = false
    c.border = "none"
  end
  return c
end

-- A fading layer over the whole screen at zindex, below a window at zindex + 1, at winblend blend
-- (default M.blend). Returns its window.
function M.backdrop(zindex, blend)
  local buf = vim.api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = "wipe"
  local win = vim.api.nvim_open_win(buf, false, vim.tbl_extend("force", M.cover(zindex or 49), { noautocmd = true }))
  vim.wo[win].winblend = blend or M.blend
  vim.wo[win].winhighlight = "Normal:NimbleBackdrop,NormalFloat:NimbleBackdrop,EndOfBuffer:NimbleBackdrop"
  return win
end

-- Opens a frame. opts: everything M.layout() takes, and
--   title_hl        group of the title (default NimbleFrameTitle)
--   body            body lines (see Frame:set_body)
--   backdrop        false: no fading layer, for a window that does not take focus (default true)
--   enter           true: focus the frame (default false)
--   focusable       default: enter
--   zindex          the frame's (default 50); the backdrop sits one below
--   filetype        of the frame's buffer (default "nimbleframe")
--   close_on_leave  close once focus has been in the frame (or an attached window) and goes to
--                   another window (default true)
--   on_close(frame), on_resize(frame)  called after closing, and after a new layout
-- Returns a frame: { win, buf, backdrop?, layout, opts } with the methods above.
function M.open(opts)
  opts = vim.deepcopy(opts or {})
  local zindex = opts.zindex or 50
  local screen = M.screen()
  local self = setmetatable(
    { opts = opts, body = opts.body, wins = {}, anchor = screen.cursor, zindex = zindex },
    Frame
  )
  self.layout = M.layout(opts, screen)

  if opts.backdrop ~= false then
    self.backdrop = M.backdrop(zindex - 1)
  end
  local buf = vim.api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = "wipe"
  vim.bo[buf].filetype = opts.filetype or "nimbleframe"
  vim.b[buf].miniindentscope_disable = true
  local enter = opts.enter == true
  local focusable = opts.focusable
  if focusable == nil then
    focusable = enter
  end
  local config = vim.tbl_extend("force", self.layout.config, {
    style = "minimal",
    zindex = zindex,
    focusable = focusable,
    noautocmd = true,
  })
  self.win = vim.api.nvim_open_win(buf, enter, config)
  self.buf = buf
  vim.wo[self.win].wrap = false
  vim.wo[self.win].winhighlight = table.concat({
    "Normal:NimbleFrame",
    "NormalFloat:NimbleFrame",
    "FloatBorder:NimbleFrameBorder",
    "CursorLine:NimbleSelect",
  }, ",")
  self.wins = { self.win, self.backdrop }

  count = count + 1
  self.group = vim.api.nvim_create_augroup("nimblevim.frame." .. count, { clear = true })
  vim.api.nvim_create_autocmd("VimResized", {
    group = self.group,
    callback = function()
      self:relayout()
    end,
  })
  vim.api.nvim_create_autocmd("WinClosed", {
    group = self.group,
    callback = function(ev)
      local closed = tonumber(ev.match)
      if vim.tbl_contains(self.wins, closed) then
        vim.schedule(function()
          self:close()
        end)
      end
    end,
  })
  self.focused = enter
  vim.api.nvim_create_autocmd("WinEnter", {
    group = self.group,
    callback = function()
      local cur = vim.api.nvim_get_current_win()
      if vim.tbl_contains(self.wins, cur) then
        self.focused = true
        return
      end
      if self.focused and opts.close_on_leave ~= false then
        vim.schedule(function()
          if not vim.tbl_contains(self.wins, vim.api.nvim_get_current_win()) then
            self:close()
          end
        end)
      end
    end,
  })
  self:render()
  if self.backdrop then
    shown[self] = true
    changed()
  end
  return self
end

return M
