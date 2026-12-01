-- The column between a file window and a sidebar on its right that marks its current row in its
-- first column (the outline, the test sidebar) is in the editor colour, not the bar colour, so the
-- sidebar's own background starts right at its mark. Such a sidebar sets w:nimble_open_edge. The
-- column belongs to the window on its left, which gets WinSeparator:NimbleOpenEdge.
local M = {}

M.entry = "WinSeparator:NimbleOpenEdge"

local function split(win)
  return vim.api.nvim_win_get_config(win).relative == ""
end

-- Whether a window that asks for it starts right after win's separator column.
local function opens(win, wins)
  local pos = vim.api.nvim_win_get_position(win)
  local top, bottom = pos[1], pos[1] + vim.api.nvim_win_get_height(win)
  local col = pos[2] + vim.api.nvim_win_get_width(win) + 1
  for _, other in ipairs(wins) do
    if other ~= win and vim.w[other].nimble_open_edge then
      local o = vim.api.nvim_win_get_position(other)
      if o[2] == col and o[1] < bottom and top < o[1] + vim.api.nvim_win_get_height(other) then
        return true
      end
    end
  end
  return false
end

function M.update()
  local wins = vim.tbl_filter(split, vim.api.nvim_tabpage_list_wins(0))
  for _, win in ipairs(wins) do
    local hl = vim.wo[win].winhighlight
    local parts = vim.tbl_filter(function(part)
      return part ~= M.entry
    end, vim.split(hl, ",", { trimempty = true }))
    if opens(win, wins) then
      parts[#parts + 1] = M.entry
    end
    local new = table.concat(parts, ",")
    if new ~= hl then
      vim.api.nvim_set_option_value("winhighlight", new, { scope = "local", win = win })
    end
  end
end

function M.setup()
  local queued = false
  vim.api.nvim_create_autocmd({ "WinNew", "WinClosed", "WinResized", "VimResized", "TabEnter", "BufWinEnter" }, {
    group = vim.api.nvim_create_augroup("nimblevim.separator", { clear = true }),
    desc = "Editor colour between a file and a sidebar that marks its rows",
    callback = function()
      if not queued then
        queued = true
        vim.schedule(function()
          queued = false
          M.update()
        end)
      end
    end,
  })
end

return M
