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
          -- Only the file's window shows the guide, also when a split shows the same file: the
          -- current one, or the one beside a sidebar or a float that has focus.
          vim.api.nvim_create_autocmd({ "WinEnter", "BufWinEnter" }, {
            group = group,
            callback = function()
              -- Required here, not at init: requiring the plugin's code then would load it before
              -- tokyonight sets its scheme.
              local win = require("nimblevim.ui.band").file_win()
              if win then
                pcall(vim.api.nvim__ns_set, vim.api.nvim_create_namespace("MiniIndentscope"), { wins = { win } })
              end
              require("nimblevim.modules.ui.indent").keep(win)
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

-- mini.indentscope takes the guide away once the cursor moves in another window, and draws only
-- in the current one. While a sidebar or a float has focus, the file's window beside it keeps its
-- guide, as drawn: the same symbol, laid in a namespace of our own.
local kept = vim.api.nvim_create_namespace("nimblevim.indent.kept")
local kept_buf

function M.keep(win)
  if kept_buf and vim.api.nvim_buf_is_valid(kept_buf) then
    vim.api.nvim_buf_clear_namespace(kept_buf, kept, 0, -1)
  end
  kept_buf = nil
  if not (win and win ~= vim.api.nvim_get_current_win() and _G.MiniIndentscope) then
    return
  end
  vim.api.nvim_win_call(win, function()
    if vim.g.miniindentscope_disable or vim.b.miniindentscope_disable then
      return
    end
    local config = MiniIndentscope.config
    local scope = MiniIndentscope.get_scope()
    if not config.draw.predicate(scope) then
      return
    end
    -- Where mini.indentscope puts it: at the border's indent, or one cell left of the body's.
    local indent = scope.border.indent or (scope.body.indent - 1)
    local col = indent - vim.fn.winsaveview().leftcol
    if indent < 0 or col < 0 then
      return
    end
    local hl = indent % vim.fn.shiftwidth() == 0 and "MiniIndentscopeSymbol" or "MiniIndentscopeSymbolOff"
    kept_buf = vim.api.nvim_get_current_buf()
    for lnum = scope.body.top, scope.body.bottom do
      vim.api.nvim_buf_set_extmark(kept_buf, kept, lnum - 1, 0, {
        virt_text = { { config.symbol, hl } },
        virt_text_win_col = col,
        virt_text_pos = "overlay",
        hl_mode = "combine",
        priority = config.draw.priority,
        right_gravity = false,
      })
    end
    pcall(vim.api.nvim__ns_set, kept, { wins = { win } })
  end)
end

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
