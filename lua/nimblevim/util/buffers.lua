-- Buffer switching and closing, shared by editor.buffers and the Option-key twins in keys.mac-option.
local M = {}

local RAISED = { "⁰", "¹", "²", "³", "⁴", "⁵", "⁶", "⁷", "⁸", "⁹" }

-- The buffers in the tab line, in its order: listed buffers by number.
function M.list()
  return vim.tbl_filter(function(buf)
    return vim.bo[buf].buflisted
  end, vim.api.nvim_list_bufs())
end

-- Goes to the buffer shown as number n in the tab line; past the end or -1 is the last one.
function M.go_to(n)
  local bufs = M.list()
  local buf = bufs[n] or bufs[#bufs]
  if buf then
    vim.api.nvim_set_current_buf(buf)
  end
end

function M.last()
  M.go_to(-1)
end

function M.prev()
  require("cybu").cycle("prev")
end

function M.next()
  require("cybu").cycle("next")
end

-- Closes the buffer and keeps its windows open.
function M.close(buf)
  require("mini.bufremove").delete(buf or 0)
end

function M.close_all()
  for _, buf in ipairs(M.list()) do
    M.close(buf)
  end
end

-- A tab's label in the tab line: its number raised, the file icon and name, and Δ when modified.
function M.label(buf, name)
  local n = tostring(vim.fn.index(M.list(), buf) + 1)
  local raised = n:gsub("%d", function(d)
    return RAISED[tonumber(d) + 1]
  end)
  return " " .. raised .. MiniTabline.default_format(buf, name) .. (vim.bo[buf].modified and "Δ " or "")
end

return M
