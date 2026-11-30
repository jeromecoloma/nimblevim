-- The lualine theme for the Nimble colour scheme; lualine's "auto" theme picks it while the scheme
-- is loaded. Each mode has its own colour: the mode block in it, the next section's text in it.
local p = require("nimblevim.theme.palette")

local function mode(c)
  return {
    a = { fg = p.bg_deep, bg = c, gui = "bold" },
    b = { fg = c, bg = p.bg_raised },
    c = { fg = p.muted, bg = p.bg_deep },
  }
end

return {
  normal = mode(p.func),
  insert = mode(p.leaf),
  visual = mode(p.keyword),
  replace = mode(p.error),
  command = mode(p.number),
  terminal = mode(p.type),
  inactive = {
    a = { fg = p.muted, bg = p.bg_deep, gui = "bold" },
    b = { fg = p.muted3, bg = p.bg_deep },
    c = { fg = p.muted3, bg = p.bg_deep },
  },
}
