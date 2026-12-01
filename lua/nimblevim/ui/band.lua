-- The current line band (CursorLine) shows in the current window only, and in Visual mode it stays
-- on the rest of the cursor row, where Neovim drops it. Plugin windows (a buffer type, or floating)
-- keep their own 'cursorline', and going into one leaves the band where it was.
local M = {}

M.ns = vim.api.nvim_create_namespace("nimblevim.band")

local function editing(win)
  return vim.api.nvim_win_get_config(win).relative == ""
    and vim.bo[vim.api.nvim_win_get_buf(win)].buftype == ""
end

-- 'cursorline' on in the current window, off in the other editing windows of the tab page. A
-- 'cursorline' switched off for all windows (lua/user/options.lua) is left alone. A plugin's
-- buffer that takes over a split just made (fugitive's :Git) gives the band back to the window
-- before it, which the split took it from for a moment.
function M.follow()
  local cur = vim.api.nvim_get_current_win()
  if not vim.go.cursorline then
    return
  end
  if not editing(cur) then
    local prev = vim.fn.win_getid(vim.fn.winnr("#"))
    if prev == 0 or prev == cur or not editing(prev) then
      return
    end
    for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
      if editing(win) and vim.wo[win].cursorline then
        return
      end
    end
    vim.api.nvim_set_option_value("cursorline", true, { scope = "local", win = prev })
    return
  end
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if editing(win) and vim.wo[win].cursorline ~= (win == cur) then
      vim.api.nvim_set_option_value("cursorline", win == cur, { scope = "local", win = win })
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
