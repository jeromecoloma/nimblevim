-- A plugin first listed after startup (this module switched on live) loads at once, because
-- VeryLazy has already fired.
local function now_if_live(spec)
  if vim.v.vim_did_enter == 1 then
    spec.lazy = false
  end
  return spec
end

-- The status window (:Git) on top, full width, 12 rows and its blank status line, in the panel
-- look of ui/plugin_list.lua: a title row with the repo's folder, the header labels in a column,
-- section counts at the right edge and the file names lined up after the status letter.
local KEYROW = {
  { "s", "stage" },
  { "u", "unstage" },
  { "=", "show changes inline" },
  { "dv", "diff side by side" },
  { "cc", "commit" },
  { "X", "discard" },
  { "g?", "all keys", right = true },
}
local HEIGHT = 12
-- The header labels' column ("Head  main"), and where file names start ("M  composer.json").
local LABEL = 6
local NAME_COL = 3
local FILE_SECTIONS = { Untracked = true, Unstaged = true, Staged = true }

local current_ns = vim.api.nvim_create_namespace("nimblevim.fugitive.current")
local group -- made at setup
local fresh = {} -- windows a split has just made, before the status buffer is read into them
local dressed = {} -- win -> undo of its options

-- What each line of the status buffer is: "header", "heading", "file" or nil.
local function kinds(lines)
  local out, section, top = {}, nil, true
  for i, line in ipairs(lines) do
    if line == "" then
      top, section = false, nil
    elseif top then
      out[i] = "header"
    elseif not section then
      section = line:match("^(%a+)") or ""
      out[i] = line:match(" %(%d+%+?%)$") and "heading" or nil
    elseif FILE_SECTIONS[section] and line:match("^[MADRCUT?!] ") then
      out[i] = "file"
    end
  end
  return out
end

-- Line 1 ("Head: main") shows the title, and its header goes under it after a blank row, so the
-- list starts with the drawn blank, title, blank rows under the window bar's own blank row.
local function decorate(d)
  local lines = vim.api.nvim_buf_get_lines(d.buf, 0, -1, false)
  for i, kind in pairs(kinds(lines)) do
    local row, line = i - 1, lines[i]
    if kind == "header" then
      local key, value = line:match("^([^:]+):%s?(.*)$")
      if row == 0 then
        d:hide(0, 0, #line)
        d:set(0, 0, { virt_text = { { "Git status", "NimbleListTitle" } }, virt_text_pos = "inline" })
        local ok, tree = pcall(vim.fn.FugitiveWorkTree, d.buf)
        if ok and tree ~= "" then
          d:right(0, vim.fn.fnamemodify(tree, ":t"))
        end
        local header = { { line, "fugitiveHeader" } }
        if key then
          header = {
            { key .. (" "):rep(math.max(1, LABEL - #key)), "fugitiveHeader" },
            { value, "fugitiveSymbolicRef" },
          }
        end
        d:set(0, 0, { virt_lines = { { { "", "NimbleList" } }, header } })
      elseif key then
        d:hide(row, #key, #key + 1, " ")
      end
    elseif kind == "heading" then
      local name, count = line:match("^(.-) %((%d+%+?)%)$")
      d:hide(row, #name, #line)
      d:right(row, count)
    elseif kind == "file" then
      d:set(row, 2, { virt_text = { { (" "):rep(NAME_COL - 2) } }, virt_text_pos = "inline" })
    end
  end
end

-- The file name on the selected row in the bright text colour, as drawn.
local function mark_current(buf, win)
  vim.api.nvim_buf_clear_namespace(buf, current_ns, 0, -1)
  if not vim.api.nvim_win_is_valid(win) or vim.api.nvim_win_get_buf(win) ~= buf then
    return
  end
  local row = vim.api.nvim_win_get_cursor(win)[1]
  local lines = vim.api.nvim_buf_get_lines(buf, 0, row, false)
  if kinds(lines)[row] == "file" then
    vim.api.nvim_buf_set_extmark(buf, current_ns, row - 1, 2, {
      end_col = #lines[row],
      hl_group = "FugitiveNimbleSelected",
      priority = 4096,
    })
  end
end

-- A status window a split has just made moves to the top, full width. One opened in place
-- (:0Git), beside the code (:vertical Git) or alone in a tab page stays where it is.
local function place(win)
  local wins = vim.tbl_filter(function(w)
    return vim.api.nvim_win_get_config(w).relative == ""
  end, vim.api.nvim_tabpage_list_wins(vim.api.nvim_win_get_tabpage(win)))
  if #wins < 2 or vim.api.nvim_win_get_width(win) ~= vim.o.columns then
    return
  end
  vim.api.nvim_win_call(win, function()
    vim.cmd("wincmd K")
  end)
  vim.api.nvim_win_set_height(win, HEIGHT)
  vim.wo[win].winfixheight = true
end

local function dress(args)
  local buf = args.buf
  local split = fresh[vim.api.nvim_get_current_win()] and vim.api.nvim_get_current_buf() == buf
  vim.schedule(function()
    local win = vim.fn.bufwinid(buf)
    if win == -1 or vim.w[win].fugitive_status == nil or vim.b[buf].fugitive_type ~= "index" then
      return
    end
    if split then
      place(win)
    end
    local list = require("nimblevim.ui.plugin_list")
    if not dressed[win] then
      local undo = list.window(win)
      local winbar = vim.wo[win].winbar
      vim.wo[win].winbar = " "
      dressed[win] = function()
        undo()
        if vim.api.nvim_win_is_valid(win) then
          vim.wo[win].winbar = winbar
        end
      end
      -- Opens on the first file, as drawn, not on the title row.
      local first = kinds(vim.api.nvim_buf_get_lines(buf, 0, -1, false))
      for i = 1, vim.api.nvim_buf_line_count(buf) do
        if first[i] == "file" then
          vim.api.nvim_win_set_cursor(win, { i, 0 })
          break
        end
      end
    end
    list.attach(buf, function(d)
      decorate(d)
      if d.win then
        mark_current(buf, d.win)
      end
    end)
    vim.api.nvim_clear_autocmds({ group = group, buffer = buf, event = "CursorMoved" })
    vim.api.nvim_create_autocmd("CursorMoved", {
      group = group,
      buffer = buf,
      callback = function()
        mark_current(buf, vim.api.nvim_get_current_win())
      end,
    })
  end)
end

local function setup()
  group = vim.api.nvim_create_augroup("nimblevim.fugitive", { clear = true })
  -- The status buffer (fugitive://<git dir>//) is not a file, so it is not listed and the top bar
  -- keeps the file beside it as the current one. The bar remembers the last listed buffer it drew,
  -- and it may have drawn this one in the moment it was listed: draw it once more from the file.
  vim.api.nvim_create_autocmd({ "BufNew", "BufAdd" }, {
    group = group,
    pattern = "fugitive://*",
    callback = function(args)
      if not (args.file:match("^fugitive://.*//$") and vim.bo[args.buf].buflisted) then
        return
      end
      vim.bo[args.buf].buflisted = false
      local prev = vim.fn.win_getid(vim.fn.winnr("#"))
      if prev ~= 0 and vim.bo[vim.api.nvim_win_get_buf(prev)].buflisted then
        vim.api.nvim_win_call(prev, function()
          pcall(vim.cmd.redrawtabline)
        end)
      end
    end,
  })
  vim.api.nvim_create_autocmd("WinNew", {
    group = group,
    callback = function()
      local win = vim.api.nvim_get_current_win()
      fresh[win] = true
      vim.schedule(function()
        fresh[win] = nil
      end)
    end,
  })
  vim.api.nvim_create_autocmd("FileType", {
    group = group,
    pattern = "fugitive",
    desc = "The git status window on top, in the panel look",
    callback = dress,
  })
  -- A dressed window that goes on to show another buffer gets its own options back.
  vim.api.nvim_create_autocmd("BufWinEnter", {
    group = group,
    callback = function(args)
      local win = vim.api.nvim_get_current_win()
      if dressed[win] and vim.bo[args.buf].filetype ~= "fugitive" then
        dressed[win]()
        dressed[win] = nil
      end
    end,
  })
  vim.api.nvim_create_autocmd("WinClosed", {
    group = group,
    callback = function(args)
      dressed[tonumber(args.match)] = nil
    end,
  })
  require("nimblevim.ui.sidebar").watch("git-status", { filetype = "fugitive", title = "Git status", keys = KEYROW })
end

return {
  id = "git.fugitive",
  name = "Git commands (fugitive)",
  group = "Git",
  default = false,
  plugins = function()
    return {
      now_if_live({ "tpope/vim-fugitive", event = "VeryLazy", cmd = { "G", "Git" }, config = setup }),
    }
  end,
}
