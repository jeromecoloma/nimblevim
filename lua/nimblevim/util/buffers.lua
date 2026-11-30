-- Buffer switching and closing, shared by editor.buffers and the Option-key twins in keys.mac-option.
local M = {}

-- Goes to the buffer shown as number n in the tab line; -1 is the last one.
function M.go_to(n)
  require("bufferline").go_to(n, true)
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
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.bo[buf].buflisted then
      M.close(buf)
    end
  end
end

return M
