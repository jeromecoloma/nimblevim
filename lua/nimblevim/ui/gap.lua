-- The empty row between a window's path row (its winbar) and the text. Neovim has no winbar of two
-- rows, so the row is a blank virtual line above the window's top line, in a namespace only that
-- window draws, and moved along each time the window scrolls.
--
-- Neovim shows virtual lines above the top line only as "filler" (topfill), and its scroll
-- commands use up the filler before a text line: Ctrl-e first takes the blank row away and leaves
-- the top line where it was. sync() reads that as a scroll down and moves the top line on by one,
-- so Ctrl-e, the mouse wheel and Ctrl-d scroll by their full count and the row comes back.
--
-- The keys that page or put the cursor line at a place in the window (Ctrl-f, Ctrl-b, Ctrl-d,
-- Ctrl-u, Ctrl-e, Ctrl-y, zt, zz) also count the row as one of the window's lines, so a page went
-- one line further than in a window of as many lines with no row. Their view is taken instead from
-- a hidden window of the same text size with no row, after the same keys from the same view.
local M = {}

local group = vim.api.nvim_create_augroup("nimblevim.gap", { clear = true })
local state = {} -- win -> { ns, buf, id, top, line, up }
local spare = {} -- namespaces of closed windows, used again
local pending -- { win, buf, keys, view }: a key of PAGING pressed, and the view before it
local replaying = false -- keys this module gives Neovim itself, not pressed

-- Keys as keytrans() writes them, and what they are after a "z".
local PAGING = {}
for _, key in ipairs({
  "<C-F>",
  "<C-B>",
  "<PageDown>",
  "<PageUp>",
  "<kPageDown>",
  "<kPageUp>",
  "<S-Down>",
  "<S-Up>",
  "<C-D>",
  "<C-U>",
  "<C-E>",
  "<C-Y>",
}) do
  PAGING[key] = key
end
local AFTER_Z = { t = "zt", ["<CR>"] = "z<CR>", z = "zz", ["."] = "z." }
local MODES = { n = true, v = true, V = true, ["\22"] = true }

-- Windows that get the row: file windows with a window bar, tall enough to give one up.
function M.wanted(win)
  if not vim.api.nvim_win_is_valid(win) or vim.api.nvim_win_get_config(win).relative ~= "" then
    return false
  end
  local buf = vim.api.nvim_win_get_buf(win)
  return vim.wo[win].winbar ~= ""
    and not vim.wo[win].diff
    and vim.bo[buf].buftype == ""
    and vim.api.nvim_win_get_height(win) > 2
end

local function namespace(win)
  local ns = table.remove(spare) or vim.api.nvim_create_namespace("")
  -- Scoped, the line shows (and takes room) only in this window, not in a split of the same file.
  pcall(vim.api.nvim__ns_set, ns, { wins = { win } })
  return ns
end

local function unmark(s)
  if s.buf and vim.api.nvim_buf_is_valid(s.buf) then
    vim.api.nvim_buf_clear_namespace(s.buf, s.ns, 0, -1)
  end
  s.buf, s.id, s.top = nil, nil, nil
end

local function forget(win)
  local s = state[win]
  if s then
    unmark(s)
    state[win] = nil
    spare[#spare + 1] = s.ns
  end
end

-- The line the row sits above, or nil when it is gone.
local function marked(s, buf)
  if s.buf ~= buf or not s.id then
    return nil
  end
  local pos = vim.api.nvim_buf_get_extmark_by_id(buf, s.ns, s.id, {})
  return pos[1] and pos[1] + 1
end

local function scrolloff(win, height)
  local so = vim.wo[win].scrolloff
  if so < 0 then
    so = vim.go.scrolloff
  end
  return math.min(so, math.floor((height - 1) / 2))
end

local function place(s, buf, top)
  s.buf, s.top = buf, top
  s.id = vim.api.nvim_buf_set_extmark(buf, s.ns, top - 1, 0, {
    id = s.id,
    virt_lines = { { { "", "" } } },
    virt_lines_above = true,
    right_gravity = false,
  })
end

-- Sets the window's view (in the current window). Near the end of the file Neovim takes a top line
-- set this way back to keep 'scrolloff' lines above the cursor, which it does not after a scroll:
-- there the top line is reached with Ctrl-e.
local function restore(view)
  vim.fn.winrestview(view)
  vim.fn.winline()
  for _ = 1, vim.api.nvim_win_get_height(0) do
    local now = vim.fn.winsaveview()
    if now.topline >= view.topline then
      break
    end
    vim.cmd.normal({ vim.keycode("<C-e>"), bang = true })
  end
  return vim.fn.winsaveview()
end

-- The closed folds of win within rows rows of line, as { first, last } lines.
local function closed(win, line, rows, out)
  vim.api.nvim_win_call(win, function()
    local last = vim.api.nvim_buf_line_count(0)
    local l, n = line, 0
    while l <= last and n < rows do
      local e = vim.fn.foldclosedend(l)
      if e > 0 then
        out[vim.fn.foldclosed(l)] = e
        l = e
      end
      l, n = l + 1, n + 1
    end
    l, n = line - 1, 0
    while l >= 1 and n < rows do
      local b = vim.fn.foldclosed(l)
      if b > 0 then
        out[b] = vim.fn.foldclosedend(l)
        l = b
      end
      l, n = l - 1, n + 1
    end
  end)
  return out
end

local COPY = {
  "wrap",
  "linebreak",
  "breakindent",
  "breakindentopt",
  "showbreak",
  "smoothscroll",
  "scrolloff",
  "sidescrolloff",
  "list",
  "listchars",
  "conceallevel",
  "concealcursor",
  "virtualedit",
  "foldenable",
  "foldminlines",
}

-- The view keys (with count) give from view in a window like win with no row: as many lines of
-- text, as wide, with the same folds closed. nil when it could not be had.
local function plain(win, buf, view, keys, count)
  local info = vim.fn.getwininfo(win)[1]
  local height, width = info.height - 1, info.width - info.textoff
  if height < 1 or width < 1 then
    return nil
  end
  local folds = {}
  if vim.wo[win].foldenable then
    local reach = (math.max(count, 1) + 2) * (height + 1)
    closed(win, view.topline, reach, folds)
    if count > 0 and keys:sub(1, 1) == "z" then
      closed(win, count, reach, folds)
    end
  end
  -- Neovim sets 'scroll' to half the window's height; unless it was set, half of the plain one's.
  local scroll = vim.wo[win].scroll
  local ei = vim.o.eventignore
  vim.o.eventignore = "all"
  replaying = true
  local ok, result = pcall(function()
    local shadow = vim.api.nvim_open_win(buf, false, {
      relative = "editor",
      row = 0,
      col = 0,
      width = width,
      height = height,
      hide = true,
      focusable = false,
      border = "none",
      noautocmd = true,
    })
    local ok, out = pcall(function()
      local wo = vim.wo[shadow]
      wo.number, wo.relativenumber, wo.signcolumn, wo.foldcolumn = false, false, "no", "0"
      wo.statuscolumn, wo.winbar = "", ""
      for _, name in ipairs(COPY) do
        wo[name] = vim.wo[win][name]
      end
      if scroll ~= math.floor(info.height / 2) then
        wo.scroll = scroll
      end
      return vim.api.nvim_win_call(shadow, function()
        vim.wo.foldmethod, vim.wo.foldlevel = "manual", 0
        vim.cmd("silent! normal! zE")
        for first, last in pairs(folds) do
          vim.cmd(("silent! %d,%dfold"):format(first, last))
        end
        restore(view)
        vim.cmd.normal({ (count > 0 and count or "") .. vim.keycode(keys), bang = true })
        vim.fn.winline()
        return vim.fn.winsaveview()
      end)
    end)
    vim.api.nvim_win_close(shadow, true)
    assert(ok, out)
    return out
  end)
  replaying = false
  vim.o.eventignore = ei
  return ok and result or nil
end

-- Puts the row above the window's top line and shows it. scrolled: the window's text scrolled
-- and nothing else changed (no new size), so a row that went is read as a line scrolled.
function M.sync(win, scrolled)
  win = (win == nil or win == 0) and vim.api.nvim_get_current_win() or win
  if not M.wanted(win) then
    forget(win)
    return
  end
  local s = state[win]
  if not s then
    s = { ns = namespace(win) }
    state[win] = s
  end
  local buf = vim.api.nvim_win_get_buf(win)
  local view = vim.api.nvim_win_call(win, vim.fn.winsaveview)
  local top, fill = view.topline, view.topfill
  if marked(s, buf) == top and fill > 0 then
    s.top = top
    return
  end
  if s.buf and s.buf ~= buf then
    unmark(s)
  end

  local last = vim.api.nvim_buf_line_count(buf)
  local cursor = view.lnum
  local so = scrolloff(win, vim.api.nvim_win_get_height(win))
  local prev = scrolled and s.buf == buf and s.top or nil
  local ahead = false
  if prev and fill == 0 and top == prev then
    -- A scroll of one line took the row and left the top line: scroll that line with the row on
    -- the next one. From a top line with no row, Ctrl-e shows the row of the next, and moves the
    -- cursor as it always does. At the end of the file it stops once the last line is 'scrolloff'
    -- lines under the row (further, Neovim pulls the view back at the next redraw).
    if top < last - math.max(so - 1, 0) then
      place(s, buf, top + 1)
      replaying = true
      local before = vim.api.nvim_win_get_cursor(win)
      local ok, now = pcall(vim.api.nvim_win_call, win, function()
        vim.cmd.normal({ vim.keycode("<C-e>"), bang = true })
        vim.fn.winline()
        return vim.fn.winsaveview()
      end)
      replaying = false
      -- :normal puts a cursor past the end of the line (Insert mode on a line of indent only, just
      -- after o) back on the last character; the scroll leaves it where it was.
      local after = vim.api.nvim_win_get_cursor(win)
      if after[1] == before[1] and after[2] ~= before[2] then
        vim.api.nvim_win_set_cursor(win, before)
      end
      if ok and now.topline == top + 1 and now.topfill > 0 then
        return
      end
    end
  elseif prev and fill == 0 and top > prev and top < last then
    -- A longer scroll down took the row as one of its lines: one line more is what was asked for.
    -- With the row back the cursor may sit a line nearer the top (the row counts as a line of
    -- 'scrolloff'), so not when it would have to move.
    if cursor >= top + 1 + math.max(so - 1, 0) then
      top, ahead = top + 1, true
    end
  elseif prev and fill == 0 and so > 0 and (s.up or 0) > 0 and prev - top == s.up + 1 and cursor - top == so then
    -- The cursor went up past 'scrolloff' and Neovim gave it its lines without counting the row:
    -- the view went one line further than the cursor. With one less, k moves the view a line at a
    -- time.
    top, ahead = top + 1, true
  end

  -- WinScrolled does not see what its own handlers change, so the view has to be one Neovim keeps:
  -- winline() applies 'scrolloff' at once. When that took the row away again (the cursor was on
  -- the last line 'scrolloff' allows), the top line moves on by one; when it scrolled back up from
  -- a line added above (near the end of the file), that line is given back.
  for _ = 1, 4 do
    place(s, buf, top)
    local now = vim.api.nvim_win_call(win, function()
      vim.fn.winrestview({ topline = top, topfill = 1 })
      vim.fn.winline()
      return vim.fn.winsaveview()
    end)
    if now.topfill > 0 and now.topline == top then
      return
    end
    if now.topline < top and ahead then
      top, ahead = top - 1, false
    elseif now.topline == top then
      top, ahead = math.min(top + 1, last), true
    else
      top = now.topline
    end
  end
end

-- After a key of PAGING: the view a window with no row gets from the same keys, with the row above
-- it. false when the key was not for win or the view could not be had.
local function replay(win)
  local p = pending
  pending = nil
  local s = state[win]
  if not (p and s and p.win == win and p.buf == vim.api.nvim_win_get_buf(win) and M.wanted(win)) then
    return false
  end
  local before = vim.deepcopy(p.view)
  if marked(s, p.buf) == before.topline then
    before.topfill = math.max(before.topfill - 1, 0)
  end
  local view = plain(win, p.buf, before, p.keys, vim.v.count)
  -- No row shows above a closed fold: that view is left to sync().
  if not view or vim.api.nvim_win_call(win, function()
    return vim.fn.foldclosed(view.topline)
  end) ~= -1 then
    return false
  end
  place(s, p.buf, view.topline)
  view.topfill = view.topfill + 1
  replaying = true
  local ok, now = pcall(vim.api.nvim_win_call, win, function()
    return restore(view)
  end)
  replaying = false
  if not ok or now.topline ~= view.topline or now.topfill == 0 then
    M.sync(win)
  end
  return true
end

-- WinScrolled's v:event: { [win id] = { topline, topfill, height, width, ... changes }, all = ... }.
function M.scrolled(event)
  for key, change in pairs(event) do
    local win = tonumber(key)
    if win and not (pending and pending.win == win and replay(win)) then
      M.sync(win, change.height == 0 and change.width == 0)
    end
  end
end

function M.windows()
  return vim.tbl_keys(state)
end

function M.setup()
  local autocmd = vim.api.nvim_create_autocmd
  autocmd("WinScrolled", {
    group = group,
    desc = "Keep the empty row under the path row",
    callback = function()
      M.scrolled(vim.v.event)
    end,
  })
  -- CursorMoved comes just before WinScrolled: it tells how far the cursor went in this round.
  autocmd({ "CursorMoved", "CursorMovedI" }, {
    group = group,
    callback = function()
      local win = vim.api.nvim_get_current_win()
      if pending and pending.win == win then
        replay(win)
      end
      local s = state[win]
      if s then
        local line = vim.api.nvim_win_get_cursor(0)[1]
        s.up = s.line and s.line - line
        s.line = line
        vim.schedule(function()
          s.up = nil
        end)
      end
    end,
  })
  autocmd({ "BufWinEnter", "WinNew", "WinEnter", "TextChanged", "TextChangedI" }, {
    group = group,
    desc = "Put the empty row under the path row",
    callback = function()
      -- After the path row is set: dropbar sets the window bar on these same events.
      vim.schedule(function()
        M.sync(0)
      end)
    end,
  })
  autocmd("OptionSet", {
    group = group,
    pattern = "winbar",
    callback = function()
      vim.schedule(function()
        for _, win in ipairs(vim.api.nvim_list_wins()) do
          M.sync(win)
        end
      end)
    end,
  })
  autocmd("WinClosed", {
    group = group,
    callback = function(ev)
      forget(tonumber(ev.match))
    end,
  })
  -- A key of PAGING, with the view before it: CursorMoved or WinScrolled, after it, replays it.
  -- Any other key forgets it (a key that did not move the view or the cursor).
  local after
  vim.on_key(function(key)
    if replaying then
      return
    end
    local k = vim.fn.keytrans(key)
    local keys = PAGING[k] or (after == "z" and AFTER_Z[k]) or nil
    after = (not keys) and k or nil
    pending = nil
    if not keys or not MODES[vim.api.nvim_get_mode().mode] then
      return
    end
    local win = vim.api.nvim_get_current_win()
    if state[win] then
      local p = { win = win, buf = vim.api.nvim_win_get_buf(win), keys = keys, view = vim.fn.winsaveview() }
      pending = p
      vim.schedule(function()
        if pending == p then
          pending = nil
        end
      end)
    end
  end, vim.api.nvim_create_namespace("nimblevim.gap.keys"))
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    M.sync(win)
  end
end

return M
