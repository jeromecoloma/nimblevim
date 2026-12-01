-- Enter in the tree opens a file in a window picked by its letter, when more than one could take it.
local LETTERS = "FJDKSLACMRUEIWOQP"
local SKIP_FT = { ["neo-tree"] = true, ["neo-tree-popup"] = true, noice = true }
local SKIP_BT = { terminal = true, quickfix = true }
local picking = false

local function candidates()
  return vim.tbl_filter(function(win)
    local buf = vim.api.nvim_win_get_buf(win)
    return vim.api.nvim_win_get_config(win).relative == ""
      and not vim.wo[win].winfixbuf
      and not SKIP_FT[vim.bo[buf].filetype]
      and not SKIP_BT[vim.bo[buf].buftype]
  end, vim.api.nvim_tabpage_list_wins(0))
end

-- The window picked, false when the pick was cancelled, nil when no window can take the file.
local function pick(wins)
  if #wins <= 1 then
    return wins[1]
  end
  vim.api.nvim_set_hl(0, "NimbleWindowPick", { fg = "#1e2030", bg = "#9d7cd8", bold = true, default = true })
  local by, labels = {}, {}
  for i, win in ipairs(vim.list_slice(wins, 1, #LETTERS)) do
    local letter = LETTERS:sub(i, i)
    local buf = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "  " .. letter .. "  " })
    vim.bo[buf].bufhidden = "wipe"
    local label = vim.api.nvim_open_win(buf, false, {
      relative = "win",
      win = win,
      row = math.max(0, math.floor(vim.api.nvim_win_get_height(win) / 2) - 1),
      col = math.max(0, math.floor((vim.api.nvim_win_get_width(win) - 5) / 2)),
      width = 5,
      height = 1,
      style = "minimal",
      border = "solid",
      focusable = false,
      noautocmd = true,
      zindex = 250,
    })
    vim.wo[label].winhighlight = "Normal:NimbleWindowPick,FloatBorder:NimbleWindowPick"
    by[letter], labels[#labels + 1] = win, label
  end
  vim.cmd.redraw()
  local ok, key = pcall(vim.fn.getcharstr)
  for _, label in ipairs(labels) do
    pcall(vim.api.nvim_win_close, label, true)
  end
  return ok and by[key:upper()] or false
end

-- Once a file is open the tree has done its job. neo-tree also reports "opened" after a pick that
-- was cancelled or failed, so those are noted. Scheduled: neo-tree is still in the open.
local nothing_opened = false
local function close_tree()
  if nothing_opened then
    nothing_opened = false
    return
  end
  vim.schedule(function()
    require("neo-tree.command").execute({ action = "close" })
  end)
end

local function open_requested(args)
  if not picking or args.open_cmd ~= "edit" then
    return
  end
  local win = pick(candidates())
  if win == nil then
    return
  elseif win then
    vim.api.nvim_set_current_win(win)
    local ok, err = pcall(function()
      if args.bufnr and vim.api.nvim_buf_is_valid(args.bufnr) then
        vim.api.nvim_set_current_buf(args.bufnr)
      else
        vim.cmd.edit(vim.fn.fnameescape(args.path))
      end
    end)
    if ok or tostring(err):find("E325", 1, true) then
      vim.bo.buflisted = true
    else
      nothing_opened = true
      vim.notify(tostring(err), vim.log.levels.ERROR)
    end
  else
    nothing_opened = true
  end
  return { handled = true }
end

local function open_picked(state)
  picking = true
  local ok, err = pcall(state.commands.open, state)
  picking = false
  if not ok then
    error(err, 0)
  end
end

return {
  id = "editor.tree",
  name = "File tree",
  group = "Editor",
  default = true,
  keys = {
    { "n", "<leader>e", "<cmd>Neotree reveal toggle<cr>", desc = "File tree" },
    { "n", ",e", "<cmd>Neotree reveal toggle<cr>", desc = "File tree" },
  },
  plugins = function()
    return {
      {
        "nvim-neo-tree/neo-tree.nvim",
        branch = "v3.x",
        lazy = false,
        dependencies = {
          "nvim-lua/plenary.nvim",
          "nvim-tree/nvim-web-devicons",
          "MunifTanjim/nui.nvim",
        },
        opts = {
          close_if_last_window = true,
          event_handlers = {
            { event = "file_open_requested", handler = open_requested },
            { event = "file_opened", handler = close_tree },
          },
          hide_root_node = true,
          sources = { "filesystem", "buffers", "git_status", "document_symbols" },
          default_component_configs = {
            indent = { padding = 0 },
            name = { use_git_status_colors = false, highlight_opened_files = true },
          },
          window = {
            mappings = {
              ["<cr>"] = { open_picked, desc = "open in a picked window" },
              ["w"] = { open_picked, desc = "open in a picked window" },
            },
          },
          filesystem = {
            filtered_items = {
              hide_dotfiles = false,
              hide_by_name = { ".git" },
            },
            window = {
              mappings = {
                ["u"] = "navigate_up",
                ["c"] = { "copy", config = { show_path = "absolute" } },
                ["o"] = { "open", nowait = false },
                ["w"] = false,
                ["x"] = { "show_help", nowait = false, config = { title = "Order by", prefix_key = "o" } },
              },
            },
          },
        },
      },
    }
  end,
}
