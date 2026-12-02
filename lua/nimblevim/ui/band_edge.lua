-- The selection band of a sidebar on the left runs on over its separator column, right up to the
-- window beside it, as drawn. Neovim gives the separator one colour for all its rows, so the cell
-- on the cursor row is a one-cell float in the sidebar's band colour, anchored to the cursor's line
-- (bufpos): Neovim keeps it on that line as the sidebar scrolls. It shows only where Neovim draws
-- the band, sits under every other float and takes no focus, keys or clicks.
--
--   band_edge.add("neo-tree")  -- sidebars of this file type
local M = {}

M.zindex = 1

local filetypes = {}
local cells = {} -- sidebar window -> its cell's window
local buf
local group = vim.api.nvim_create_augroup("nimblevim.band_edge", { clear = true })
local ns = vim.api.nvim_create_namespace("nimblevim.band_edge")

local function valid(win)
  return win and vim.api.nvim_win_is_valid(win)
end

-- The group the window draws its band in.
local function band(win)
  return ("," .. vim.wo[win].winhighlight .. ","):match(",CursorLine:([^,]+),") or "CursorLine"
end

-- A sidebar that draws its band now, with a separator on its right, in the tab page shown.
local function wanted(win)
  if not valid(win) or vim.api.nvim_win_get_config(win).relative ~= "" then
    return false
  end
  if not filetypes[vim.bo[vim.api.nvim_win_get_buf(win)].filetype] then
    return false
  end
  local opt = vim.wo[win].cursorlineopt
  return vim.wo[win].cursorline
    and (opt:find("line", 1, true) ~= nil or opt:find("both", 1, true) ~= nil)
    and vim.api.nvim_win_get_tabpage(win) == vim.api.nvim_get_current_tabpage()
    and vim.api.nvim_win_get_position(win)[2] + vim.api.nvim_win_get_width(win) < vim.o.columns
end

local function config(win)
  local info = vim.fn.getwininfo(win)[1]
  return {
    relative = "win",
    win = win,
    bufpos = { vim.api.nvim_win_get_cursor(win)[1] - 1, 0 },
    row = 0,
    col = info.width - info.textoff,
    width = 1,
    height = 1,
  }
end

local function same(a, b)
  return a.win == b.win and a.row == b.row and a.col == b.col and a.bufpos and a.bufpos[1] == b.bufpos[1]
end

-- Without autocommands, as it opened: the cell is no window to anyone else.
local function close(win)
  local cell = cells[win]
  cells[win] = nil
  if valid(cell) then
    pcall(vim.cmd, ("noautocmd call nvim_win_close(%d, v:true)"):format(cell))
  end
end

-- force: set the cell again even when its config is the same. Neovim does not move a float when
-- the window it is relative to moves (a split above the sidebar), only when the float is set.
local function place(win, force)
  local want = config(win)
  local cell = cells[win]
  if valid(cell) then
    if force or not same(vim.api.nvim_win_get_config(cell), want) then
      vim.api.nvim_win_set_config(cell, want)
    end
  else
    if not (buf and vim.api.nvim_buf_is_valid(buf)) then
      buf = vim.api.nvim_create_buf(false, true)
      vim.bo[buf].bufhidden = "hide"
    end
    cell = vim.api.nvim_open_win(buf, false, vim.tbl_extend("force", want, {
      style = "minimal",
      border = "none",
      focusable = false,
      mouse = false,
      zindex = M.zindex,
      noautocmd = true,
    }))
    cells[win] = cell
  end
  local hl = band(win)
  local whl = ("Normal:%s,NormalFloat:%s"):format(hl, hl)
  if vim.wo[cell].winhighlight ~= whl then
    vim.wo[cell].winhighlight = whl
  end
end

-- Places, moves or closes the cells for the windows as they are now.
function M.update(force)
  for win in pairs(cells) do
    if not wanted(win) then
      close(win)
    end
  end
  if next(filetypes) == nil then
    return
  end
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if wanted(win) then
      place(win, force)
    end
  end
end

local queued, forced = false, false
local function queue(force)
  forced = forced or force == true
  if not queued then
    queued = true
    vim.schedule(function()
      local f = forced
      queued, forced = false, false
      M.update(f)
    end)
  end
end

-- True when win's cell is not where its band is: a cursor moved from outside, while another window
-- had focus.
local function stale(win)
  local cell = cells[win]
  if not wanted(win) then
    return cell ~= nil
  end
  return not valid(cell) or not same(vim.api.nvim_win_get_config(cell), config(win))
end

-- Sidebars of this file type get the cell.
function M.add(filetype)
  filetypes[filetype] = true
  queue()
end

-- For tests: the cell of a sidebar window, or nil.
function M.cell(win)
  return valid(cells[win]) and cells[win] or nil
end

-- Before the redraw, so the cell moves with the band in the same frame.
vim.api.nvim_create_autocmd("CursorMoved", {
  group = group,
  callback = function()
    local win = vim.api.nvim_get_current_win()
    if cells[win] or filetypes[vim.bo.filetype] then
      M.update()
    end
  end,
})
vim.api.nvim_create_autocmd("VimResized", {
  group = group,
  callback = function()
    if next(filetypes) then
      M.update(true)
    end
  end,
})
vim.api.nvim_create_autocmd({ "WinNew", "WinClosed", "WinResized", "TabEnter" }, {
  group = group,
  callback = function()
    if next(filetypes) then
      queue(true)
    end
  end,
})
vim.api.nvim_create_autocmd({ "WinEnter", "WinScrolled", "BufWinEnter", "FileType" }, {
  group = group,
  callback = function()
    if next(filetypes) then
      queue()
    end
  end,
})
vim.api.nvim_create_autocmd("OptionSet", {
  group = group,
  pattern = { "cursorline", "cursorlineopt" },
  callback = function()
    if next(filetypes) then
      queue()
    end
  end,
})
vim.api.nvim_set_decoration_provider(ns, {
  on_win = function(_, win, wbuf)
    if (cells[win] or filetypes[vim.bo[wbuf].filetype]) and not queued and stale(win) then
      queue()
    end
    return false
  end,
})

return M
