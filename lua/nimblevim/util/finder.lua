-- Telescope pickers behind the finder keys, shared with any module that adds twin keys.
local M = {}

local icons = require("nimblevim.ui.icons")

local FUNCTION_KINDS = { "function", "method", "constructor" }

local GREP_KEYS = {
  { "<CR>", "open" },
  { "<C-v>", "split" },
  { "<C-q>", "to the quickfix list" },
  { "<C-k>", "quote, to add search flags" },
  { "<Esc>", "close", right = true },
}
local GREP_HINT = { "<C-k>", "quotes the text, then add --no-ignore to search ignored files too" }

-- "<icon> cart.ts  resources/js": the file-type icon, the name, then its folder dimmed.
local function name_first(_, path)
  path = vim.fn.fnamemodify(path, ":~:.")
  local name, dir = vim.fs.basename(path), vim.fs.dirname(path)
  local icon = icons.file(name)
  local head = icon.glyph .. " "
  local hls = { { { 0, #icon.glyph }, icon.hl } }
  if dir == "." or dir == "" then
    return head .. name, hls
  end
  local text = head .. name .. "  " .. dir
  hls[2] = { { #head + #name + 2, #text }, "TelescopeResultsComment" }
  return text, hls
end

-- The text searched for, without the quotes and flags live_grep_args takes.
local function grep_term(picker)
  local prompt = picker and picker:_get_prompt() or ""
  local ok, parts = pcall(require("telescope-live-grep-args.prompt_parser").parse, prompt, true)
  local term = ok and parts[1] or prompt
  return term and not vim.startswith(term, "-") and term or ""
end

-- "<icon> CartService.php  22  public function subtotal(): int": the file-type icon, the file name
-- in 19 cells, the line number in 3, the line, every match of the search marked.
local function grep_display(entry, picker)
  local strings = require("plenary.strings")
  local base = vim.fs.basename(entry.filename or "")
  local icon = icons.file(base)
  local name = strings.truncate(base, 19)
  name = icon.glyph .. " " .. name .. string.rep(" ", 19 - vim.api.nvim_strwidth(name))
  local lnum = ("%3d"):format(entry.lnum or 0)
  local text = (entry.text or ""):gsub("^%s+", "")
  local head = name .. "  " .. lnum .. "  "
  local hls = {
    { { 0, #icon.glyph }, icon.hl },
    { { #name + 2, #name + 2 + #lnum }, "TelescopeResultsLineNr" },
  }
  local term = grep_term(picker):lower()
  local lower, at = text:lower(), 1
  local function dim(to)
    if to > at then
      hls[#hls + 1] = { { #head + at - 1, #head + to - 1 }, "TelescopeResultsComment" }
    end
  end
  while term ~= "" do
    local s, e = lower:find(term, at, true)
    if not s then
      break
    end
    dim(s)
    hls[#hls + 1] = { { #head + s - 1, #head + e }, "TelescopeMatching" }
    at = e + 1
  end
  dim(#text + 1)
  return head .. text, hls
end

local function grep_entries(opts)
  local base = require("telescope.make_entry").gen_from_vimgrep(opts)
  return function(line)
    local entry = base(line)
    if entry then
      entry.display = grep_display
    end
    return entry
  end
end

function M.opts()
  local actions = require("telescope.actions")
  local action_state = require("telescope.actions.state")
  local lga_actions = require("telescope-live-grep-args.actions")
  local picker = require("nimblevim.ui.picker")
  return {
    defaults = {
      create_layout = picker.create(),
      get_status_text = picker.status,
      buffer_previewer_maker = picker.previewer_maker,
      path_display = { truncate = 1 },
      prompt_prefix = "  " .. icons.get("ui.search").glyph .. " ",
      selection_caret = "▎ ",
      entry_prefix = "  ",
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
      find_files = { hidden = true, prompt_title = "Find files", path_display = name_first, disable_devicons = true },
      buffers = { previewer = false, prompt_title = "Open buffers", disable_devicons = true },
      oldfiles = { prompt_title = "Recent files", path_display = name_first, disable_devicons = true },
      lsp_references = { previewer = false, disable_devicons = true },
      lsp_definitions = { previewer = false, disable_devicons = true },
      lsp_document_symbols = { symbol_width = 55, prompt_title = "Symbols", disable_devicons = true },
      treesitter = { disable_devicons = true },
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
  builtin().find_files({ no_ignore = true, prompt_title = "Find all files" })
end

function M.grep()
  local opts = {
    prompt_title = "Search text in files",
    sorter = require("telescope.sorters").empty(),
    create_layout = require("nimblevim.ui.picker").create({
      shape = "stacked",
      keys = GREP_KEYS,
      hint = GREP_HINT,
      term = grep_term,
    }),
  }
  opts.entry_maker = grep_entries(opts)
  require("telescope").extensions.live_grep_args.live_grep_args(opts)
end

function M.buffers()
  builtin().buffers()
end

-- Telescope's oldfiles picker with its settings, on the files last opened, newest first
-- (util/recent.lua), but for the current one.
function M.recent()
  local opts = vim.deepcopy(require("telescope.config").pickers.oldfiles or {})
  local conf = require("telescope.config").values
  local current = vim.api.nvim_buf_get_name(0)
  local files = vim.tbl_filter(function(path)
    local stat = path ~= current and vim.uv.fs_stat(path)
    return stat and stat.type == "file" or false
  end, require("nimblevim.util.recent").files())
  require("telescope.pickers")
    .new(opts, {
      prompt_title = "Recent files",
      __locations_input = true,
      finder = require("telescope.finders").new_table({
        results = files,
        entry_maker = opts.entry_maker or require("telescope.make_entry").gen_from_file(opts),
      }),
      sorter = conf.file_sorter(opts),
      previewer = conf.grep_previewer(opts),
    })
    :find()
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
