-- The empty row between a window's path row (its winbar) and the text. Neovim has no winbar of two
-- rows, so the row is a blank virtual line above the window's top line, in a namespace only that
-- window draws, and moved along each time the window scrolls.
--
-- Neovim shows virtual lines above the top line only as "filler" (topfill), and its scroll
-- commands use up the filler before a text line: Ctrl-e first takes the blank row away and leaves
-- the top line where it was. sync() reads that as a scroll down and moves the top line on by one,
-- so Ctrl-e, the mouse wheel and Ctrl-d scroll by their full count and the row comes back.
local M = {}

local group = vim.api.nvim_create_augroup("nimblevim.gap", { clear = true })
local state = {} -- win -> { ns, buf, id, top, line, up }
local spare = {} -- namespaces of closed windows, used again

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
      local ok, now = pcall(vim.api.nvim_win_call, win, function()
        vim.cmd.normal({ vim.keycode("<C-e>"), bang = true })
        vim.fn.winline()
        return vim.fn.winsaveview()
      end)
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

-- WinScrolled's v:event: { [win id] = { topline, topfill, height, width, ... changes }, all = ... }.
function M.scrolled(event)
  for key, change in pairs(event) do
    local win = tonumber(key)
    if win then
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
      local s = state[vim.api.nvim_get_current_win()]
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
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    M.sync(win)
  end
end

return M
