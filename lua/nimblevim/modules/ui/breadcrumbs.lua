-- A plugin first listed after startup (this module switched on live) loads at once. Its setup
-- puts the bar on the windows already open.
local function now_if_live(spec)
  if vim.v.vim_did_enter == 1 then
    spec.lazy = false
  end
  return spec
end

return {
  id = "ui.breadcrumbs",
  name = "Breadcrumb bar",
  group = "Look",
  default = true,
  plugins = function()
    return {
      now_if_live({
        "Bekaboo/dropbar.nvim",
        event = { "BufReadPost", "BufNewFile" },
        dependencies = { "nvim-tree/nvim-web-devicons" },
        opts = {},
      }),
    }
  end,
}
