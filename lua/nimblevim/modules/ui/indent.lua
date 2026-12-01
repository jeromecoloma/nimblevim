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
          -- Only the current window shows the guide, also when a split shows the same file. A
          -- sidebar or a list that takes focus leaves it in the file beside it, as drawn.
          vim.api.nvim_create_autocmd("WinEnter", {
            group = group,
            callback = function()
              local win = vim.api.nvim_get_current_win()
              if vim.api.nvim_win_get_config(win).relative == "" and vim.bo.buftype == "" then
                pcall(vim.api.nvim__ns_set, vim.api.nvim_create_namespace("MiniIndentscope"), { wins = { win } })
              end
            end,
          })
          -- mini.indentscope draws one guide at a time and takes it away when the cursor moves in a
          -- buffer it is off in, as it is in every list and sidebar: the guide comes back in the
          -- file whose band stays (ui/band.lua).
          local function file_guide()
            local cur = vim.api.nvim_get_current_buf()
            if not package.loaded["mini.indentscope"] or vim.g.miniindentscope_disable or vim.bo[cur].buftype == "" then
              return
            end
            for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
              local buf = vim.api.nvim_win_get_buf(win)
              if
                vim.wo[win].cursorline
                and vim.bo[buf].buftype == ""
                and vim.api.nvim_win_get_config(win).relative == ""
                and not vim.b[buf].miniindentscope_disable
              then
                -- Shown in that window (a split it was in for a moment may have taken it), and in a
                -- float showing the same file (trouble's preview).
                local wins = { win }
                for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
                  if vim.api.nvim_win_get_buf(w) == buf and vim.api.nvim_win_get_config(w).relative ~= "" then
                    wins[#wins + 1] = w
                  end
                end
                pcall(vim.api.nvim__ns_set, vim.api.nvim_create_namespace("MiniIndentscope"), { wins = wins })
                -- It draws over the next ticks, and only while the current buffer has the guide on:
                -- off again from the next event mini.indentscope handles (below).
                vim.b[cur].miniindentscope_disable = false
                vim.api.nvim_win_call(win, function()
                  require("mini.indentscope").draw()
                end)
                return
              end
            end
          end
          -- WinEnter, then each event mini.indentscope draws on.
          local events = { "WinEnter", "CursorMoved", "CursorMovedI", "ModeChanged", "WinScrolled" }
          vim.list_extend(events, { "TextChanged", "TextChangedI", "TextChangedP" })
          vim.api.nvim_create_autocmd(events, {
            group = group,
            callback = function()
              if vim.bo.buftype ~= "" then
                vim.b.miniindentscope_disable = true
                vim.schedule(file_guide)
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
