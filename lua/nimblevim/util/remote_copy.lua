-- Copy through the terminal with Neovim's own OSC 52 support, so it reaches the local clipboard over SSH.
local M = {}

local REGTYPE = { line = "V", char = "v", block = "\22" }

function M.opfunc(kind)
  local lines = vim.fn.getregion(vim.fn.getpos("'["), vim.fn.getpos("']"), { type = REGTYPE[kind] or "v" })
  require("vim.ui.clipboard.osc52").copy("+")(lines)
  vim.api.nvim_echo(
    { { ("Copied %d line%s through the terminal"):format(#lines, #lines == 1 and "" or "s") } },
    false,
    {}
  )
end

-- Expr rhs: an operator in Normal mode, the selection in Visual mode.
function M.operator()
  vim.o.operatorfunc = "v:lua.require'nimblevim.util.remote_copy'.opfunc"
  return "g@"
end

-- Expr rhs: the line, or [count] lines.
function M.line()
  return M.operator() .. "_"
end

return M
