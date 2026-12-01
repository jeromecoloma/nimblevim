-- The current line band (CursorLine) shows in the current window only, and in Visual mode it stays
-- on the rest of the cursor row, where Neovim drops it. Plugin windows (a buffer type, or floating)
-- keep their own 'cursorline', and going into one leaves the band in the file's window.
local M = {}

M.ns = vim.api.nvim_create_namespace("nimblevim.band")

local function editing(win)
  return vim.api.nvim_win_get_config(win).relative == ""
    and vim.bo[vim.api.nvim_win_get_buf(win)].buftype == ""
end

-- Where the focus went and the editing window it left, from WinEnter and WinLeave: a window made
-- current for a moment by nvim_win_call(), or a float as it opens, fires neither.
local entered, last
local focus = vim.api.nvim_create_augroup("nimblevim_band_focus", { clear = true })
vim.api.nvim_create_autocmd("WinEnter", {
  group = focus,
  callback = function()
    entered = vim.api.nvim_get_current_win()
  end,
})
vim.api.nvim_create_autocmd("WinLeave", {
  group = focus,
  callback = function()
    local win = vim.api.nvim_get_current_win()
    if editing(win) then
      last = win
    end
  end,
})

local function here(win)
  return win
    and vim.api.nvim_win_is_valid(win)
    and vim.api.nvim_win_get_tabpage(win) == vim.api.nvim_get_current_tabpage()
    and editing(win)
end

-- The window of the file being edited: the current one, or while a sidebar or a float has focus,
-- the one it was entered from. A sidebar can take over the new split it opens in, so the window
-- before it counts when the last one no longer shows a file.
function M.file_win()
  local cur = vim.api.nvim_get_current_win()
  if editing(cur) then
    return cur
  elseif here(entered) then
    return entered
  elseif not here(last) then
    local prev = vim.fn.win_getid(vim.fn.winnr("#"))
    last = here(prev) and prev or nil
  end
  return last
end

-- 'cursorline' on in the window of the file being edited, off in the other editing windows of the
-- tab page. A 'cursorline' switched off for all windows (lua/user/options.lua) is left alone.
function M.follow()
  local file = M.file_win()
  if not vim.go.cursorline or not file then
    return
  end
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if editing(win) and vim.wo[win].cursorline ~= (win == file) then
      vim.api.nvim_set_option_value("cursorline", win == file, { scope = "local", win = win })
    end
  end
end

local VISUAL = { v = true, V = true, ["\22"] = true }

-- The row (0-based) Visual mode leaves without its band in win, or nil.
function M.visual_row(win)
  if win ~= vim.api.nvim_get_current_win() or not vim.wo[win].cursorline then
    return
  end
  if VISUAL[vim.api.nvim_get_mode().mode:sub(1, 1)] then
    return vim.api.nvim_win_get_cursor(win)[1] - 1
  end
end

function M.setup()
  local group = vim.api.nvim_create_augroup("nimblevim_band", { clear = true })
  vim.api.nvim_create_autocmd({ "WinEnter", "BufWinEnter", "VimEnter" }, {
    group = group,
    desc = "Current line band in the current window only",
    callback = function()
      M.follow()
    end,
  })

  vim.api.nvim_set_decoration_provider(M.ns, {
    on_win = function(_, win, buf, top, bottom)
      local row = M.visual_row(win)
      if row and row >= top and row <= bottom then
        pcall(vim.api.nvim_buf_set_extmark, buf, M.ns, row, 0, {
          end_row = row + 1,
          end_col = 0,
          hl_group = "CursorLine",
          hl_eol = true,
          priority = 1,
          ephemeral = true,
          strict = false,
        })
      end
      return false
    end,
  })
end

return M
