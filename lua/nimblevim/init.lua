local M = {}

M.version = "0.0.1"

---@class nimblevim.Config
local defaults = {}

---@type nimblevim.Config
M.config = defaults

---@param opts? nimblevim.Config
function M.setup(opts)
  M.config = vim.tbl_deep_extend("force", defaults, opts or {})
end

return M
