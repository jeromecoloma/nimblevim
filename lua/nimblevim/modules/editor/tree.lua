-- Enter in the tree opens a file in a window picked by its letter, when more than one could take it.
local LETTERS = "FJDKSLACMRUEIWOQP"
local SKIP_FT = { ["neo-tree"] = true, ["neo-tree-popup"] = true, noice = true }
local SKIP_BT = { terminal = true, quickfix = true }
local picking = false
local icons = require("nimblevim.ui.icons")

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
  vim.api.nvim_set_hl(0, "NimbleWindowPick", { link = "PmenuSel", default = true })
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
-- was cancelled or failed, so those are noted. Scheduled: neo-tree is still in the open. neo-tree
-- closes the tree of the tab page shown, so not once another one is.
local nothing_opened = false
local closed = {} -- tab pages whose tree closed once a file opened, until it is asked for again
local function close_tree()
  if nothing_opened then
    nothing_opened = false
    return
  end
  local tab = vim.api.nvim_get_current_tabpage()
  vim.schedule(function()
    if vim.api.nvim_get_current_tabpage() ~= tab then
      return
    end
    require("neo-tree.command").execute({ action = "close" })
    closed[tab] = true
  end)
end

-- A refresh that started before the close (on a git or file event, or one still waiting out
-- neo-tree's debounce) draws the tree when its scan ends, and neo-tree's draw opens a closed tree
-- again, with the focus. So a tree closed above gets no window until it is asked for again: every
-- way to open one navigates first.
local function keep_closed()
  local manager = require("neo-tree.sources.manager")
  local renderer = require("neo-tree.ui.renderer")
  local navigate, acquire_window = manager.navigate, renderer.acquire_window
  manager.navigate = function(source, ...)
    local state = type(source) == "string" and manager.get_state(source) or source
    if type(state) == "table" and state.tabid then
      closed[state.tabid] = nil
    end
    return navigate(source, ...)
  end
  renderer.acquire_window = function(state)
    if closed[state.tabid] and state.current_position ~= "current" and not renderer.window_exists(state) then
      return nil
    end
    return acquire_window(state)
  end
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

-- a and A: neo-tree's add and add_directory, asked in Nimble's input right under the cursor's
-- row, starting with the folder the new one goes in. That folder's name stands out in the tree
-- while the input is open, its row with no band, as drawn.
local target -- the folder's node while the input is open
local registered = false

local function target_colours()
  if registered then
    return
  end
  registered = true
  vim.api.nvim_set_hl(0, "NimbleTreeTarget", { link = "Directory", default = true })
  vim.api.nvim_set_hl(0, "NimbleTreeCursorName", { link = "NeoTreeFileName", default = true })
  require("nimblevim.theme").add(function(p)
    return {
      NimbleTreeTarget = { fg = p.func, bold = true },
      NimbleTreeCursorName = { fg = p.fg_bright },
    }
  end)
end

-- The folder's name bold. Laid again after each render of the tree.
local function mark_target(d)
  local state = require("neo-tree.sources.manager").get_state("filesystem")
  if not (target and state.tree and state.bufnr == d.buf) then
    return
  end
  local ok, node, lnum = pcall(state.tree.get_node, state.tree, target:get_id())
  local line = ok and node and lnum and vim.api.nvim_buf_get_lines(d.buf, lnum - 1, lnum, false)[1]
  if not line then
    return
  end
  local name = vim.fs.basename(node.path)
  local col = line:find(name, 1, true)
  if (node.level or 0) > 0 and col then
    d:set(lnum - 1, col - 1, { end_col = col - 1 + #name, hl_group = "NimbleTreeTarget", priority = 300 })
  end
end

local function asked(command, title, hint, icon)
  return function(state)
    local win = vim.api.nvim_get_current_win()
    local node = state.tree:get_node()
    if node and node.type ~= "directory" then
      node = state.tree:get_node(node:get_parent_id())
    end
    local inputs = require("neo-tree.ui.inputs")
    local input = inputs.input
    inputs.input = function(_, default, callback)
      local row = vim.fn.screenpos(win, vim.api.nvim_win_get_cursor(win)[1], 1).row - 1
      local left = vim.fn.getwininfo(win)[1].wincol - 1
      -- The folder's row takes the place of the cursor's.
      local cursorline = vim.wo[win].cursorline
      local function mark(node_)
        target = node_
        if vim.api.nvim_win_is_valid(win) then
          vim.wo[win].cursorline = cursorline and not node_
        end
        require("nimblevim.ui.plugin_list").redecorate(state.bufnr)
      end
      target_colours()
      mark(node)
      require("nimblevim.ui.input").open({
        title = title,
        icon = icon,
        default = default,
        hint = hint,
        -- The frame 4 cells in from the tree's edge, its title icon 3 more.
        at = { row = row, col = left + 7 },
        width = 56,
        keys = { { "<CR>", "add" }, { "<C-w>", "delete a word" }, { "<Esc>", "cancel", right = true } },
      }, function(text)
        mark(nil)
        callback(text)
      end)
    end
    local ok, err = pcall(require("neo-tree.sources.filesystem.commands")[command], state)
    inputs.input = input
    if not ok then
      error(err, 0)
    end
  end
end

local add = asked("add", "Add file", "End with / to add a folder", "ui.new_file")
local add_folder = asked("add_directory", "Add folder", nil, "ui.new_folder")

-- The look of the tree: a header row with the folder and its branch, chevrons on folders, folder
-- and file-type icons, git state as an icon on the right, and the leaf bar on the file shown in the
-- editor.
local here, here_real -- that file's path, as named and resolved

local function is_here(node)
  return here ~= nil and node.type == "file" and (node.path == here or node.path == here_real)
end

-- The branch checked out at path, read from git's HEAD file: a short commit when detached.
local function branch(path)
  local git = vim.fs.find(".git", { upward = true, path = path })[1]
  if not git then
    return nil
  end
  if vim.fn.isdirectory(git) == 0 then
    local dir = (vim.fn.readfile(git, "", 1)[1] or ""):match("^gitdir:%s*(.-)%s*$")
    if not dir then
      return nil
    end
    git = dir:sub(1, 1) == "/" and dir or vim.fs.joinpath(vim.fs.dirname(git), dir)
  end
  local head = vim.fn.filereadable(git .. "/HEAD") == 1 and vim.fn.readfile(git .. "/HEAD", "", 1)[1] or ""
  return head:match("^ref: refs/heads/(.+)$") or (head:match("^%x+$") and head:sub(1, 7)) or nil
end

-- A git status code as its icon role.
local function git_icon(status)
  if status == "?" or status == "!" then
    return icons.git(status)
  end
  local x, y = status:sub(1, 1), status:sub(2, 2)
  if x == "U" or y == "U" or (x == y and (x == "A" or x == "D")) then
    return icons.git("conflict")
  end
  local code = (y ~= "." and y ~= " " and y ~= "") and y or x
  if code == "A" or code == "C" then
    return icons.git("added")
  elseif code == "M" or code == "T" then
    return icons.git("modified")
  end
  return icons.git(code)
end

local function icon_text(role)
  local chunk = icons.chunk(role)
  return { text = chunk[1], highlight = chunk[2] }
end

-- A folder's icon: open, closed, or empty once its contents are known.
local function folder_icon(node)
  if node.loaded and not node:has_children() then
    return icons.folder("empty")
  end
  return icons.folder(node:is_expanded() and "open" or "closed")
end

local components = {
  -- The left padding, with the leaf bar in its first cell on the file shown in the editor, then
  -- two cells per level, the folder's chevron (two blanks on a file) and the icon. The root row
  -- shows the open folder.
  nimble_lead = function(_, node)
    local level = node.level or 0
    local out = {
      { text = is_here(node) and "▎" or " ", highlight = "NimbleHere", no_padding = true },
      { text = (" "):rep(2 + 2 * math.max(level - 1, 0)) },
    }
    if level == 0 then
      out[3] = icon_text(icons.folder("open"))
    elseif node.type == "directory" then
      out[3] = icon_text(icons.get(node:is_expanded() and "chevron.open" or "chevron.closed"))
      out[4] = icon_text(folder_icon(node))
    else
      out[3] = { text = "  " }
      out[4] = icon_text(icons.file(node.path))
    end
    return out
  end,
  -- The root row shows the folder's own name; the file shown in the editor is bright and bold.
  nimble_name = function(config, node, state)
    if (node.level or 0) == 0 then
      return { text = vim.fs.basename(node.path), highlight = "NeoTreeRootName" }
    end
    local name = require("neo-tree.sources.common.components").name(config, node, state)
    if is_here(node) then
      name.highlight = "NimbleHereName"
    end
    return name
  end,
  -- The branch on the root row, a git icon on the others (none on an open folder).
  nimble_git = function(_, node, state)
    if (node.level or 0) == 0 then
      local name = branch(node.path)
      return name and { icon_text(icons.get("git.branch")), { text = name, highlight = "NimbleListMeta" } } or {}
    end
    if node.type == "directory" and node:is_expanded() then
      return {}
    end
    local status = require("neo-tree.git").find_existing_status_code(node.path, state.git_base_by_worktree)
    local role = git_icon(type(status) == "table" and status[1] or status or "")
    return role and { text = role.glyph, highlight = role.hl } or {}
  end,
}

local function row()
  return {
    { "indent", indent_size = 0, padding = 0, with_markers = false, with_expanders = false },
    { "nimble_lead" },
    {
      "container",
      right_padding = 2,
      enable_character_fade = false,
      content = {
        { "nimble_name", zindex = 10 },
        { "nimble_git", zindex = 10, align = "right" },
      },
    },
  }
end

-- Blank rows the tree cannot draw as lines: under the header, and between the root's folders
-- and its files. The row above the header is the window bar.
local function gaps(d)
  local state = require("neo-tree.sources.manager").get_state("filesystem")
  if not (state.tree and state.bufnr == d.buf) then
    return
  end
  local folders = false
  for lnum = 1, vim.api.nvim_buf_line_count(d.buf) do
    local ok, node = pcall(state.tree.get_node, state.tree, lnum)
    if ok and node then
      if node.level == 0 then
        d:gap(lnum - 1)
      elseif node.level == 1 and node.type == "directory" then
        folders = true
      elseif node.level == 1 and folders then
        d:gap(lnum - 2)
        break
      end
    end
  end
end

local function dress(args)
  vim.schedule(function()
    local win = args.winid
    if not (win and vim.api.nvim_win_is_valid(win)) then
      return
    end
    local buf = vim.api.nvim_win_get_buf(win)
    if vim.bo[buf].filetype ~= "neo-tree" then
      return
    end
    vim.wo[win].winbar = " "
    if not vim.wo[win].winhighlight:find("WinBar:", 1, true) then
      vim.wo[win].winhighlight = vim.wo[win].winhighlight .. ",WinBar:NeoTreeNormal,WinBarNC:NeoTreeNormal"
    end
    require("nimblevim.ui.plugin_list").attach(buf, function(d)
      gaps(d)
      mark_target(d)
    end)
  end)
end

-- Follows the file shown in the editor, and redraws the tree when it changes.
local function track(args)
  local buf = args.buf
  local name = vim.api.nvim_buf_get_name(buf)
  if name == "" or name == here or vim.bo[buf].buftype ~= "" or vim.api.nvim_win_get_config(0).relative ~= "" then
    return
  end
  here, here_real = name, vim.uv.fs_realpath(name) or name
  if package.loaded["neo-tree"] then
    pcall(require("neo-tree.sources.manager").redraw, "filesystem")
  end
end

-- The file name on the cursor row in bright text, as drawn: the tree's cursor line can only add
-- a background. Laid over neo-tree's own name colour while the row is drawn.
local cursor_ns = vim.api.nvim_create_namespace("nimblevim.tree.cursor")
local PLAIN_NAME = { NeoTreeFileName = true, NeoTreeDotfile = true }

local function cursor_name(_, win, buf)
  if vim.bo[buf].filetype ~= "neo-tree" or not vim.wo[win].cursorline then
    return false
  end
  local row = vim.api.nvim_win_get_cursor(win)[1] - 1
  local ns = require("neo-tree.ui.highlights").ns_id
  local marks = vim.api.nvim_buf_get_extmarks(buf, ns, { row, 0 }, { row, -1 }, { details = true })
  for _, m in ipairs(marks) do
    if PLAIN_NAME[m[4].hl_group] and m[4].end_col then
      pcall(vim.api.nvim_buf_set_extmark, buf, cursor_ns, row, m[3], {
        end_row = m[4].end_row,
        end_col = m[4].end_col,
        hl_group = "NimbleTreeCursorName",
        priority = 5000,
        ephemeral = true,
      })
    end
  end
  return false
end

-- A tab page left with only the tree closes, and the editor quits when it was the last one. This
-- stands in for neo-tree's close_if_last_window, which decides when a window closes but runs its
-- ":q!" later, in whatever window is current then: when a whole tab page closes (DiffviewClose,
-- :tabclose) the tree's tab page is gone by then, and the ":q!" quits the editor from another one.
-- Here the check is made again when the close runs, on the tab page the window closed in.
local function close_if_last(args)
  local ok, tab = pcall(vim.api.nvim_win_get_tabpage, tonumber(args.match))
  if not ok then
    return
  end
  vim.schedule(function()
    if not vim.api.nvim_tabpage_is_valid(tab) or tab ~= vim.api.nvim_get_current_tabpage() then
      return
    end
    local wins = vim.tbl_filter(function(win)
      return vim.api.nvim_win_get_config(win).relative == ""
    end, vim.api.nvim_tabpage_list_wins(tab))
    local buf = #wins == 1 and vim.api.nvim_win_get_buf(wins[1])
    if not buf or vim.bo[buf].filetype ~= "neo-tree" or vim.b[buf].neo_tree_position == "current" then
      return
    end
    vim.api.nvim_set_current_win(wins[1])
    -- With a file left unsaved, Neovim shows it instead of quitting.
    local closed, err = pcall(vim.cmd, "q!")
    if not closed then
      vim.notify(tostring(err):gsub("^Vim%(%a+%):", ""), vim.log.levels.WARN)
    end
  end)
end

-- The tree, showing the file in the editor. From a buffer that is no file on disk (the diff
-- viewer's panel, a terminal) neo-tree would offer to change the folder to its name: it just opens.
local function toggle()
  local name = vim.api.nvim_buf_get_name(0)
  local file = vim.bo.buftype == "" and name ~= "" and vim.uv.fs_stat(name) ~= nil
  vim.cmd(file and "Neotree reveal toggle" or "Neotree toggle")
end

local function setup(_, opts)
  require("neo-tree").setup(opts)
  keep_closed()
  target_colours()
  vim.api.nvim_set_decoration_provider(cursor_ns, { on_win = cursor_name })
  track({ buf = vim.api.nvim_get_current_buf() })
  vim.api.nvim_create_autocmd("BufEnter", {
    group = vim.api.nvim_create_augroup("nimblevim.tree", { clear = true }),
    desc = "Mark the file shown in the editor in the file tree",
    callback = track,
  })
  vim.api.nvim_create_autocmd("WinClosed", {
    group = "nimblevim.tree",
    desc = "Close a tab page left with only the file tree",
    callback = close_if_last,
  })
  require("nimblevim.ui.band_edge").add("neo-tree")
  require("nimblevim.ui.sidebar").watch("tree", {
    filetype = "neo-tree",
    hide_cursor = true,
    title = "File tree",
    keys = {
      { "<CR>", "open" },
      { "a", "add" },
      { "r", "rename" },
      { "d", "delete" },
      { "?", "all keys", right = true },
    },
  })
end

return {
  id = "editor.tree",
  name = "File tree",
  group = "Editor",
  default = true,
  keys = {
    { "n", "<leader>e", toggle, desc = "File tree" },
    { "n", ",e", toggle, desc = "File tree" },
  },
  plugins = function()
    return {
      {
        "nvim-neo-tree/neo-tree.nvim",
        branch = "v3.x",
        lazy = false,
        dependencies = {
          "nvim-lua/plenary.nvim",
          "MunifTanjim/nui.nvim",
        },
        config = setup,
        opts = {
          -- close_if_last() does it.
          close_if_last_window = false,
          event_handlers = {
            { event = "file_open_requested", handler = open_requested },
            { event = "file_opened", handler = close_tree },
            { event = "neo_tree_window_after_open", handler = dress },
          },
          hide_root_node = false,
          sources = { "filesystem", "buffers", "git_status", "document_symbols" },
          default_component_configs = {
            indent = {
              padding = 0,
              with_markers = false,
              expander_collapsed = icons.get("chevron.closed").glyph,
              expander_expanded = icons.get("chevron.open").glyph,
            },
            icon = {
              folder_closed = "",
              folder_open = "",
              folder_empty = "",
              folder_empty_open = "",
              default = "",
              provider = function() end,
            },
            name = { use_git_status_colors = false, highlight_opened_files = false },
            git_status = {
              symbols = {
                added = "A",
                modified = "M",
                deleted = "D",
                renamed = "R",
                untracked = "U",
                ignored = "",
                unstaged = "",
                staged = "",
                conflict = "!",
              },
            },
          },
          window = {
            width = 39,
            mappings = {
              ["<cr>"] = { open_picked, desc = "open in a picked window" },
              ["w"] = { open_picked, desc = "open in a picked window" },
            },
          },
          filesystem = {
            components = components,
            renderers = {
              directory = row(),
              file = row(),
            },
            filtered_items = {
              hide_dotfiles = false,
              hide_by_name = { ".git" },
              show_hidden_count = false,
            },
            window = {
              mappings = {
                ["u"] = "navigate_up",
                ["a"] = { add, desc = "add a file or folder", config = { show_path = "relative" } },
                ["A"] = { add_folder, desc = "add a folder", config = { show_path = "relative" } },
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
