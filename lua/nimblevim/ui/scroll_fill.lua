-- Scrollbar marks level with their lines while blank rows show above the first line (the row under
-- the path row, ui/gap.lua; diff filler). nvim-scrollbar counts those rows in the file's height but
-- not in front of each line, so in a file that fits its window every mark sits that many rows too
-- high. While the window shows its first line, its marks move down by the rows above it.
local M = {}

local shifted = setmetatable({}, { __mode = "k" }) -- mark rows -> { by, rows }

local function shift(rows, by, height)
  if not rows or by <= 0 then
    return rows
  end
  local hit = shifted[rows]
  if hit and hit.by == by and hit.height == height then
    return hit.rows
  end
  local out = {}
  for i, row in ipairs(rows) do
    out[i] = math.min(row + by, height - 1)
  end
  shifted[rows] = { by = by, height = height, rows = out }
  return out
end

-- Wraps nvim-scrollbar's screen-line layout (unit = "screenline").
function M.setup()
  local ok, layout = pcall(require, "scrollbar.layout")
  if not ok or type(layout.screen) ~= "function" or layout.nimble_fill then
    return
  end
  local screen = layout.screen
  layout.nimble_fill = true
  layout.screen = function(input)
    local geometry = screen(input)
    local win = input.source_win
    if geometry.total_extent > input.height or not vim.api.nvim_win_is_valid(win) then
      return geometry
    end
    local view = vim.api.nvim_win_call(win, vim.fn.winsaveview)
    if view.topline ~= 1 or view.topfill <= 0 then
      return geometry
    end
    return vim.tbl_extend("force", geometry, {
      mark_rows = shift(geometry.mark_rows, view.topfill, input.height),
      compact_mark_rows = shift(geometry.compact_mark_rows, view.topfill, input.height),
    })
  end
end

return M
