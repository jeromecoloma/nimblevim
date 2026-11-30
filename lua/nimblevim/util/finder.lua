-- Telescope pickers behind the finder keys, shared with any module that adds twin keys.
local M = {}

local FUNCTION_KINDS = { "function", "method", "constructor" }

function M.opts()
  local actions = require("telescope.actions")
  local action_state = require("telescope.actions.state")
  local lga_actions = require("telescope-live-grep-args.actions")
  return {
    defaults = {
      path_display = { truncate = 1 },
      prompt_prefix = "   ",
      selection_caret = "  ",
      layout_config = { prompt_position = "top" },
      preview = { timeout = 200 },
      sorting_strategy = "ascending",
      mappings = {
        i = {
          ["<C-u>"] = false,
          ["<C-k>"] = actions.move_selection_previous,
          ["<C-j>"] = actions.move_selection_next,
          ["<C-q>"] = actions.send_selected_to_qflist + actions.open_qflist,
          ["<esc>"] = actions.close,
          ["<C-Down>"] = actions.cycle_history_next,
          ["<C-Up>"] = actions.cycle_history_prev,
          ["<C-e>"] = function(prompt_bufnr)
            local file = action_state.get_current_picker(prompt_bufnr):_get_prompt()
            actions.close(prompt_bufnr)
            vim.cmd.edit(vim.fn.fnameescape(file))
          end,
        },
      },
      file_ignore_patterns = { ".git/" },
    },
    extensions = {
      live_grep_args = {
        mappings = {
          i = {
            ["<C-k>"] = lga_actions.quote_prompt(),
            ["<C-i>"] = lga_actions.quote_prompt({ postfix = " --iglob " }),
          },
        },
      },
    },
    pickers = {
      find_files = { hidden = true },
      buffers = { previewer = false, layout_config = { width = 80 } },
      oldfiles = { prompt_title = "History" },
      lsp_references = { previewer = false },
      lsp_definitions = { previewer = false },
      lsp_document_symbols = { symbol_width = 55 },
    },
  }
end

local function builtin()
  return require("telescope.builtin")
end

function M.files()
  builtin().find_files()
end

function M.all_files()
  builtin().find_files({ no_ignore = true, prompt_title = "All Files" })
end

function M.grep()
  require("telescope").extensions.live_grep_args.live_grep_args()
end

function M.buffers()
  builtin().buffers()
end

function M.recent()
  builtin().oldfiles()
end

local function has_symbols(bufnr)
  return #vim.lsp.get_clients({ bufnr = bufnr, method = "textDocument/documentSymbol" }) > 0
end

-- LSP document symbols when a server gives them, else the treesitter locals query.
function M.symbols()
  if has_symbols(0) then
    builtin().lsp_document_symbols()
  else
    builtin().treesitter({ prompt_title = "Symbols" })
  end
end

function M.functions()
  if has_symbols(0) then
    builtin().lsp_document_symbols({ symbols = FUNCTION_KINDS, prompt_title = "Functions" })
  else
    builtin().treesitter({ symbols = FUNCTION_KINDS, prompt_title = "Functions" })
  end
end

return M
