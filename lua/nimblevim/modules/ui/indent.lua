-- A plugin first listed after startup (this module switched on live) loads at once, because the
-- events that would load it have already fired for the open buffers.
local function now_if_live(spec)
  if vim.v.vim_did_enter == 1 then
    spec.lazy = false
  end
  return spec
end

local EVENTS = { "BufReadPost", "BufWritePost", "BufNewFile" }

return {
  id = "ui.indent",
  name = "Indent guides and scope",
  group = "Look",
  default = true,
  keys = {
    -- A <Cmd> rhs keeps dot-repeat working, as mini.indentscope's own mappings do.
    {
      { "o", "x" },
      "ii",
      "<Cmd>lua require('mini.indentscope').textobject(false)<CR>",
      silent = true,
      desc = "Inside indent level",
    },
    {
      { "o", "x" },
      "ai",
      "<Cmd>lua require('mini.indentscope').textobject(true)<CR>",
      silent = true,
      desc = "Around indent level",
    },
  },
  plugins = function()
    return {
      now_if_live({
        "lukas-reineke/indent-blankline.nvim",
        main = "ibl",
        event = EVENTS,
        opts = {
          indent = { char = "│", tab_char = "│" },
          scope = { show_start = false, show_end = false },
          exclude = { filetypes = { "dashboard" } },
        },
      }),
      now_if_live({
        "nvim-mini/mini.indentscope",
        version = false,
        event = EVENTS,
        opts = {
          symbol = "│",
          options = { try_as_border = true },
          mappings = { object_scope = "", object_scope_with_border = "", goto_top = "", goto_bottom = "" },
        },
        init = function()
          vim.api.nvim_create_autocmd("FileType", {
            group = vim.api.nvim_create_augroup("nimblevim.indentscope", { clear = true }),
            pattern = {
              "help",
              "nimblestart",
              "dashboard",
              "neo-tree",
              "Trouble",
              "trouble",
              "lazy",
              "mason",
              "notify",
              "toggleterm",
              "lazyterm",
            },
            callback = function()
              vim.b.miniindentscope_disable = true
            end,
          })
        end,
      }),
    }
  end,
}
