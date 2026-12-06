-- A scrollbar mark (modules/ui/scrollbar.lua) on the background of the row it sits on. The
-- scrollbar is a float over the window's last column with no background of its own: its empty
-- cells show the window below, but a cell with a mark gets the editor colour behind its glyph, a
-- hole in the current line's band or a diff line's colour. So while the scrollbar is drawn, each
-- mark is laid again over itself with the background of the cell under it, read from the screen
-- as its window drew it (the window comes first in the redraw, floats after), and the scrollbar is
-- drawn again when its window is drawn after a change that can colour its rows: a scroll, a cursor
-- move, an edit, another mode, an option, a diff or a colour scheme. Not on every draw of the window:
-- a plugin that changes an extmark in that window's buffer while the scrollbar is drawn (nvim-cmp's
-- ghost text, in every window it is drawn for) would have the two draw each other again without
-- end, and Neovim would never be idle (no CursorHold).
--
-- All of it runs during the redraw, so it only reads, sets ephemeral extmarks and highlight groups,
-- and marks a scrollbar to be drawn: no option is read there (that steps into the window or buffer)
-- and nothing is flushed.
local M = {}

local ns = vim.api.nvim_create_namespace("nimblevim.scroll_marks")
local groups = {} -- background colour -> a group with only that background
local bars = {} -- window -> its scrollbar floats, for the redraw in progress
local source = {} -- scrollbar float -> its window
local at = {} -- scrollbar float -> screen row of its buffer's first line, and its column
local drawn_at = {} -- scrollbar float -> its screen position when it was last drawn
local bar_bufs = {} -- buffers of the scrollbar file type, from FileType
local marked = {} -- window -> its state when its scrollbars were last marked for drawing
local generation = 0 -- counts option, diff and colour scheme changes

local function group(bg)
  local name = groups[bg]
  if not name then
    name = ("NimbleScrollMarkOn%06x"):format(bg)
    vim.api.nvim_set_hl(0, name, { bg = bg })
    groups[bg] = name
  end
  return name
end

local function scan()
  bars, source = {}, {}
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    local c = vim.api.nvim_win_get_config(win)
    if c.relative == "win" and bar_bufs[vim.api.nvim_win_get_buf(win)] then
      local of = c.win
      if of and vim.api.nvim_win_is_valid(of) and vim.api.nvim_win_get_config(of).relative == "" then
        bars[of] = bars[of] or {}
        table.insert(bars[of], win)
        source[win] = of
      end
    end
  end
end

-- The background drawn at a screen cell (0-based) of the editor's grid, or nil.
local function drawn(row, col)
  local ok, cell = pcall(vim.api.nvim__inspect_cell, 1, row, col)
  return ok and type(cell) == "table" and type(cell[2]) == "table" and cell[2].background or nil
end

local function relay(win, buf, row)
  local spot = at[win]
  for _, m in ipairs(vim.api.nvim_buf_get_extmarks(buf, -1, { row, 0 }, { row, -1 }, { details = true })) do
    local d = m[4]
    if d.ns_id ~= ns and d.virt_text and d.virt_text_pos == "overlay" then
      local text = table.concat(vim.tbl_map(function(chunk)
        return chunk[1]
      end, d.virt_text))
      local bg = text:find("%S") and drawn(spot.row + row, spot.col)
      if bg then
        local under = group(bg)
        local chunks = {}
        for i, chunk in ipairs(d.virt_text) do
          local hl = chunk[2]
          hl = type(hl) == "table" and hl or { hl }
          -- First, so the mark's own groups keep their colours, and a thumb its background.
          chunks[i] = { chunk[1], vim.list_extend({ under }, hl) }
        end
        vim.api.nvim_buf_set_extmark(buf, ns, row, m[3], {
          virt_text = chunks,
          virt_text_pos = "overlay",
          hl_mode = "replace",
          priority = (d.priority or 4096) + 1,
          ephemeral = true,
        })
      end
    end
  end
end

-- A float placed by a window whose place on the screen is not settled yet is put right only once
-- the screen is drawn, with no redraw of its own: drawn again where it is now.
local function moved()
  for bar, was in pairs(drawn_at) do
    if not vim.api.nvim_win_is_valid(bar) then
      drawn_at[bar] = nil
    else
      local pos = vim.api.nvim_win_get_position(bar)
      if pos[1] ~= was[1] or pos[2] ~= was[2] then
        pcall(vim.api.nvim__redraw, { win = bar, valid = false })
      end
    end
  end
end

function M.setup()
  local augroup = vim.api.nvim_create_augroup("nimblevim.scroll_marks", { clear = true })
  vim.api.nvim_create_autocmd("ColorScheme", {
    group = augroup,
    callback = function()
      groups = {}
      generation = generation + 1
    end,
  })
  vim.api.nvim_create_autocmd({ "OptionSet", "DiffUpdated", "WinResized" }, {
    group = augroup,
    callback = function()
      generation = generation + 1
    end,
  })
  vim.api.nvim_create_autocmd("WinClosed", {
    group = augroup,
    callback = function(ev)
      marked[tonumber(ev.match)] = nil
    end,
  })
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.bo[buf].filetype == "scrollbar" then
      bar_bufs[buf] = true
    end
  end
  vim.api.nvim_create_autocmd("FileType", {
    group = augroup,
    callback = function(ev)
      bar_bufs[ev.buf] = ev.match == "scrollbar" or nil
    end,
  })
  vim.api.nvim_create_autocmd("BufWipeout", {
    group = augroup,
    callback = function(ev)
      bar_bufs[ev.buf] = nil
    end,
  })
  vim.api.nvim_set_decoration_provider(ns, {
    on_start = function()
      scan()
      return true
    end,
    on_win = function(_, win, buf, top, bottom)
      if bars[win] then
        local cursor = vim.api.nvim_win_get_cursor(win)
        local state = table.concat({
          top,
          bottom,
          cursor[1],
          cursor[2],
          vim.api.nvim_buf_get_changedtick(buf),
          vim.api.nvim_get_mode().mode,
          generation,
        }, " ")
        if marked[win] ~= state then
          marked[win] = state
          -- Marked only: without flush = false, nvim__redraw would redraw and flush the screen, from
          -- inside this redraw.
          for _, bar in ipairs(bars[win]) do
            pcall(vim.api.nvim__redraw, { win = bar, valid = false, flush = false })
          end
        end
        return false
      end
      if not source[win] then
        return false
      end
      local pos = vim.api.nvim_win_get_position(win)
      drawn_at[win] = pos
      at[win] = { row = pos[1] - top, col = pos[2] }
      return true
    end,
    on_line = function(_, win, buf, row)
      if at[win] then
        relay(win, buf, row)
      end
    end,
    on_end = function()
      if next(at) then
        vim.schedule(moved)
      end
      at = {}
    end,
  })
end

return M
