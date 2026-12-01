-- A plugin first listed after startup (this module switched on live) loads at once, because the
-- events that would load it have already fired for the open buffers.
local function now_if_live(spec)
  if vim.v.vim_did_enter == 1 then
    spec.lazy = false
  end
  return spec
end

local EVENTS = { "BufReadPost", "BufWritePost", "BufNewFile" }

-- The guide marks the block the cursor is in, at the indent of its closing line: the cursor's
-- column does not count, and on a closing line it is the block just above. ii and ai keep the
-- level under the cursor with the lines on both sides of it, as before.
local GUIDE = { border = "bottom", try_as_border = true, indent_at_cursor = false }
local OBJECT = { border = "both", try_as_border = true, indent_at_cursor = true }

local M = {
  id = "ui.indent",
  name = "Indent guide",
  group = "Look",
  default = true,
  keys = {
    -- A <Cmd> rhs keeps dot-repeat working, as mini.indentscope's own mappings do.
    {
      { "o", "x" },
      "ii",
      "<Cmd>lua require('nimblevim.modules.ui.indent').textobject(false)<CR>",
      silent = true,
      desc = "Inside indent level",
    },
    {
      { "o", "x" },
      "ai",
      "<Cmd>lua require('nimblevim.modules.ui.indent').textobject(true)<CR>",
      silent = true,
      desc = "Around indent level",
    },
  },
  plugins = function()
    return {
      now_if_live({
        "nvim-mini/mini.indentscope",
        version = false,
        event = EVENTS,
        opts = function()
          return {
            symbol = "│",
            draw = { animation = require("mini.indentscope").gen_animation.none() },
            options = GUIDE,
            mappings = { object_scope = "", object_scope_with_border = "", goto_top = "", goto_bottom = "" },
          }
        end,
        init = function()
          local group = vim.api.nvim_create_augroup("nimblevim.indentscope", { clear = true })
          -- Only the current window shows the guide, also when a split shows the same file.
          vim.api.nvim_create_autocmd("WinEnter", {
            group = group,
            callback = function()
              local win = vim.api.nvim_get_current_win()
              if vim.api.nvim_win_get_config(win).relative == "" then
                pcall(vim.api.nvim__ns_set, vim.api.nvim_create_namespace("MiniIndentscope"), { wins = { win } })
              end
            end,
          })
          vim.api.nvim_create_autocmd("FileType", {
            group = group,
            pattern = {
              "help",
              "nimblestart",
              "dashboard",
              "neo-tree",
              "Trouble",
              "trouble",
              "fugitive",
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

function M.textobject(around)
  local saved = vim.b.miniindentscope_config
  vim.b.miniindentscope_config = vim.tbl_deep_extend("force", saved or {}, { options = OBJECT })
  local ok, err = pcall(require("mini.indentscope").textobject, around)
  vim.b.miniindentscope_config = saved
  if not ok then
    error(err, 0)
  end
end

return M
