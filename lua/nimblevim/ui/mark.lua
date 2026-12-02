-- The selected row of a list: the row on the selection colour, its text bright and bold, and a
-- leaf bar "▎" in the row's first cell (the drawn 2 px bar at the left edge). Give list rows a
-- blank first cell: the bar is drawn over it.
--
-- In our own buffers: M.set(buf, row) marks one row, M.clear(buf) takes it away. The row's own
-- highlights (matches, numbers) stay on top of the selection colour.
-- In a plugin's window (lazy.nvim, Mason, a completion menu): M.window(win) follows the cursor
-- row with 'cursorline' and draws the bar on it at every redraw, so the plugin can rewrite its
-- buffer freely, and hides the terminal cursor while the window has focus.
local M = {}

M.bar = "▎"
M.ns = vim.api.nvim_create_namespace("nimblevim.mark")

local wins = {}
local provider = vim.api.nvim_create_namespace("nimblevim.mark.window")

-- Marks row (0-based) of buf as selected, clearing the mark set before in that namespace.
-- opts.ns: a namespace of your own, to keep several marks in one buffer; opts.col: the bar's cell
-- (default 0).
function M.set(buf, row, opts)
  opts = opts or {}
  local ns = opts.ns or M.ns
  vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
  if row < 0 or row >= vim.api.nvim_buf_line_count(buf) then
    return
  end
  -- Not line_hl_group: that one wins over the row's own colours whatever its priority.
  vim.api.nvim_buf_set_extmark(buf, ns, row, 0, {
    end_row = row + 1,
    hl_group = "NimbleSelect",
    hl_eol = true,
    priority = 10,
  })
  vim.api.nvim_buf_set_extmark(buf, ns, row, 0, {
    virt_text = { { M.bar, "NimbleSelectBar" } },
    virt_text_pos = "overlay",
    virt_text_win_col = opts.col or 0,
    priority = 10000,
  })
end

function M.clear(buf, ns)
  vim.api.nvim_buf_clear_namespace(buf, ns or M.ns, 0, -1)
end

-- No terminal cursor while a window of M.window() has focus on the buffer it was given with, but
-- for a terminal: the band and the bar show the row. Its own entry of 'guicursor' (ui/sidebar.lua),
-- in Normal and Visual mode only, so the command line, Insert mode and the other owners' entries
-- keep theirs.
local function cursor(hide)
  require("nimblevim.ui.sidebar").cursor(hide, "NimbleMarkCursor")
end

local function focused()
  local spec = wins[vim.api.nvim_get_current_win()]
  cursor(spec ~= nil and spec.buf == vim.api.nvim_get_current_buf() and vim.bo.buftype ~= "terminal")
end

local function forget(win)
  wins[win] = nil
end

local group = vim.api.nvim_create_augroup("nimblevim.mark", { clear = true })
-- Now on leaving: the start screen and a dialog opened from the window keep 'guicursor' as they
-- find it on entering. Later on entering: a dialog closing puts back what it found first.
vim.api.nvim_create_autocmd("WinLeave", {
  group = group,
  callback = function()
    cursor(false)
  end,
})
vim.api.nvim_create_autocmd({ "WinEnter", "BufEnter" }, {
  group = group,
  callback = function()
    vim.schedule(focused)
  end,
})
vim.api.nvim_create_autocmd("ColorScheme", { group = group, callback = focused })

vim.api.nvim_set_decoration_provider(provider, {
  on_win = function(_, win, buf, top, bottom)
    local spec = wins[win]
    if not spec then
      return false
    end
    if not vim.api.nvim_win_is_valid(win) then
      forget(win)
      return false
    end
    local row = vim.api.nvim_win_get_cursor(win)[1] - 1
    if row >= top and row <= bottom then
      pcall(vim.api.nvim_buf_set_extmark, buf, provider, row, 0, {
        virt_text = { { M.bar, "NimbleSelectBar" } },
        virt_text_pos = "overlay",
        virt_text_win_col = spec.col,
        ephemeral = true,
        priority = 10000,
      })
    end
    return false
  end,
})

-- Gives a plugin's window the selected-row look on its cursor row: 'cursorline' on,
-- CursorLine shown as opts.line (default NimbleSelectLine: background and bold, so the plugin's
-- own colours stay) and the bar in cell opts.col (default 0), with no terminal cursor while it
-- has focus. Returns a function that takes it away.
function M.window(win, opts)
  opts = opts or {}
  wins[win] = { col = opts.col or 0, buf = vim.api.nvim_win_get_buf(win) }
  vim.wo[win].cursorline = true
  local hl = vim.tbl_filter(function(item)
    return item ~= "" and not vim.startswith(item, "CursorLine:")
  end, vim.split(vim.wo[win].winhighlight, ",", { plain = true }))
  hl[#hl + 1] = "CursorLine:" .. (opts.line or "NimbleSelectLine")
  vim.wo[win].winhighlight = table.concat(hl, ",")
  vim.api.nvim_create_autocmd("WinClosed", {
    pattern = tostring(win),
    once = true,
    callback = function()
      forget(win)
      vim.schedule(focused)
    end,
  })
  focused()
  return function()
    forget(win)
    focused()
  end
end

-- The windows M.window() has given the look, for tests.
function M.windows()
  return vim.tbl_keys(wins)
end

return M
