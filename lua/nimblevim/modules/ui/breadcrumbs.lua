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
        -- Only on files: not on terminals, panels or the panes of diffview://, fugitive:// and the like.
        -- dropbar's own rule decides the rest.
        opts = function()
          local default = require("dropbar.configs").opts.bar.enable
          return {
            bar = {
              enable = function(buf, win, info)
                buf = (buf == nil or buf == 0) and vim.api.nvim_get_current_buf() or buf
                if not vim.api.nvim_buf_is_valid(buf) then
                  return false
                end
                if vim.bo[buf].buftype ~= "" or vim.api.nvim_buf_get_name(buf):match("^%a[%w+.-]*://") then
                  return false
                end
                return default(buf, win, info)
              end,
            },
          }
        end,
      }),
    }
  end,
}
