-- diffview-plus is the maintained fork of sindrets/diffview.nvim: same Diffview* commands, same
-- "diffview" Lua module. Restyled: the file panel in the sidebar look (titles with their icon and
-- counts on the right, folder and file icons, per-file "+3 -2" and the git state's icon), a label
-- with its icon over each side, removed lines on the left and added ones on the right, a rule
-- between the sides and a key row while the panel has focus.

local icons = require("nimblevim.ui.icons")

-- The panel is 40 cells with its separator, as drawn.
local PANEL_WIDTH = 39
-- Right padding inside the panel; its separator column makes the drawn 3.
local PAD = 2
-- The 10-cell gutter of the sides: the line number, then blanks where a file shows its marks. On a
-- changed line it takes the line's background, so the row is one band as drawn. The cursor line's
-- number is the leaf one while the window has the band.
local GUTTER = "%{%v:virtnum!=0?'%#LineNr#':v:relnum==0&&&cursorline"
  .. "?(diff_hlID(v:lnum,1)?'%#NimbleDiffGutterHere#':'%#CursorLineNr#')"
  .. ":(diff_hlID(v:lnum,1)?'%#NimbleDiffGutter#':'%#LineNr#')%}"
  .. "%6{v:virtnum==0?v:lnum:''}    "

local SECTIONS = { ["Changes"] = "Changes", ["Staged changes"] = "Staged", ["Conflicts"] = "Conflicts" }

local function colours()
  vim.api.nvim_set_hl(0, "NimbleDiffRemovedText", { link = "Removed", default = true })
  vim.api.nvim_set_hl(0, "NimbleDiffRemovedLine", { link = "DiffviewDiffAddAsDelete", default = true })
  vim.api.nvim_set_hl(0, "NimbleDiffGutter", { link = "LineNr", default = true })
  vim.api.nvim_set_hl(0, "NimbleDiffGutterHere", { link = "CursorLineNr", default = true })
  vim.api.nvim_set_hl(0, "NimbleDiffLabel", { link = "Normal", default = true })
  -- NimbleDiffAddedText has no default: under another scheme the right side keeps its syntax colours.
  require("nimblevim.theme").add(function(p)
    -- In place of the syntax colours and their italic or bold.
    return {
      NimbleDiffRemovedText = { fg = p.git_delete, bg = p.diff_delete, nocombine = true },
      -- diffview makes DiffviewDiffAddAsDelete a copy of DiffDelete, which is the filler here.
      NimbleDiffRemovedLine = { bg = p.diff_delete },
      NimbleDiffAddedText = { fg = p.git_add, bg = p.diff_add, nocombine = true },
      NimbleDiffGutter = { fg = p.gutter, bg = p.diff_add },
      NimbleDiffGutterHere = { fg = p.leaf, bg = p.diff_add, bold = true },
      NimbleDiffLabel = { fg = p.fg },
    }
  end)
end

-- File panel -------------------------------------------------------------------------------------

local function files(n)
  if n == 0 then
    return "none"
  end
  return n == 1 and "1 file" or n .. " files"
end

local function right(d, row, chunks)
  chunks[#chunks + 1] = { (" "):rep(PAD) }
  d:set(row, 0, { virt_text = chunks, virt_text_pos = "right_align", hl_mode = "combine" })
end

-- diffview's fold signs: the tree's chevrons.
local OPEN, CLOSED = icons.chunk("chevron.open")[1], icons.chunk("chevron.closed")[1]

local function inline(d, row, col, chunks)
  d:set(row, col, { virt_text = chunks, virt_text_pos = "inline", hl_mode = "combine" })
end

-- The panel's text as diffview writes it, laid out as drawn: section titles get their icon and
-- the file count on the right; folders and files lose the status column and get their icon; a
-- file's "3, 2" becomes "+3 -2" and the git state's icon at the right edge.
local function decorate(d)
  local lines = vim.api.nvim_buf_get_lines(d.buf, 0, -1, false)
  for i, line in ipairs(lines) do
    local row = i - 1
    local name, count = line:match("^(%a[%a ]-) %(([%d/]+)%)$")
    local shown = name and SECTIONS[name]
    local lead, sign = line:match("^(  +)(" .. vim.pesc(OPEN) .. ")")
    if not lead then
      lead, sign = line:match("^(  +)(" .. vim.pesc(CLOSED) .. ")")
    end
    if shown then
      local n = tonumber(count:match("(%d+)$")) or 0
      local icon = icons.chunk(icons.heading(shown))
      if n == 0 then
        d:hide(row, 0, #line)
        inline(d, row, 0, { icon, { shown, "NimbleListTitle" } })
      else
        d:hide(row, #shown, #line)
        inline(d, row, 0, { icon })
        d:gap(row)
      end
      right(d, row, { { files(n), "NimbleListMeta" } })
    elseif line:match("^  %(empty%)$") then
      d:hide(row, 0, #line)
    elseif lead then
      d:hide(row, 0, 2)
      local at = #lead + #sign
      d:set(row, #lead, { end_col = at, hl_group = "NimbleIconMuted" })
      inline(d, row, at, { icons.chunk(icons.folder(sign == OPEN and "open" or "closed")) })
    elseif line:match("^[%a%?!] ") then
      local status = line:sub(1, 1)
      d:hide(row, 0, 2)
      local s, e, add, del = line:find(" (%d+), (%d+)$")
      if not s then
        s, e, add, del = line:find(" (%d+), (%d+) ")
        e = e and e - 1
      end
      local chunks = {}
      if s then
        d:hide(row, s - 1, e)
        chunks = {
          { "+" .. add, "DiffviewFilePanelInsertions" },
          { " " },
          { "-" .. del, "DiffviewFilePanelDeletions" },
          { "  " },
        }
      end
      -- A state with no icon of its own (copied, type changed) shows as a change.
      local state = icons.git(status) or icons.get("git.modified")
      chunks[#chunks + 1] = { state.glyph, state.hl }
      right(d, row, chunks)
      local last = s and s - 1 or #line
      local first = line:find("%S", 3) or 3
      inline(d, row, first - 1, { icons.chunk(icons.file(line:sub(first, last))) })
      -- A long name deep in the tree ends in "…" two cells before the counts; its icon takes 2
      -- more. right() has added its padding to chunks.
      local used = vim.fn.strdisplaywidth(table.concat(vim.tbl_map(function(c)
        return c[1]
      end, chunks)))
      local room = PANEL_WIDTH - require("nimblevim.ui.plugin_list").pad - used - 2 - 2
      if vim.fn.strdisplaywidth(line:sub(3, last)) > room then
        local cut = 2
        while vim.fn.strdisplaywidth(line:sub(3, cut + 1)) <= room - 1 do
          cut = cut + 1
        end
        d:hide(row, cut, last, "…")
      end
    end
  end
end

local function panel(buf)
  local win = vim.fn.bufwinid(buf)
  if win == -1 then
    return
  end
  local list = require("nimblevim.ui.plugin_list")
  list.window(win)
  -- The blank row above the first title.
  vim.wo[win].winbar = " "
  vim.b[buf].miniindentscope_disable = true
  list.attach(buf, decorate)
end

-- The two sides -----------------------------------------------------------------------------------

-- The diff window's file (vcs.File) and its view, from diffview's open views.
local function file_of(winid)
  local ok, lib = pcall(require, "diffview.lib")
  if not ok then
    return
  end
  for _, view in ipairs(lib.views) do
    local layout = view.cur_layout
    for _, w in ipairs(layout and layout.windows or {}) do
      if w.id == winid then
        return w.file, view
      end
    end
  end
end

-- What a side shows, and its icon: "working copy", the branch for HEAD (and for the index when it
-- holds nothing staged for the file), "index", or the short commit.
local function label(winid, symbol)
  local ok, text, icon = pcall(function()
    local file, view = file_of(winid)
    if not (file and file.rev) then
      return
    end
    local RevType = require("diffview.vcs.rev").RevType
    local rev = file.rev
    local function branch()
      return file.adapter:get_branch_name() or rev:abbrev() or "HEAD", "git.branch"
    end
    if rev.type == RevType.LOCAL then
      return "working copy", "git.modified"
    elseif rev.type == RevType.STAGE then
      local staged = view and view.panel and view.panel.files and view.panel.files.staged or {}
      for _, entry in ipairs(staged) do
        if entry.path == file.path then
          return "index", "git.staged"
        end
      end
      return branch()
    elseif rev.type == RevType.COMMIT and rev:is_head(file.adapter) then
      return branch()
    end
    return rev:abbrev() or tostring(rev), "git.commit"
  end)
  if ok and text then
    return text, icon
  end
  return symbol == "a" and "before" or "after"
end

-- A side's window bar: its label 10 cells in, after its icon, in the text colour.
local function bar(winid, symbol)
  local text, icon = label(winid, symbol)
  local role = icon and icons.get(icon)
  local mark = role and ("%#" .. role.hl .. "#" .. role.glyph .. " ") or ""
  return (" "):rep(10) .. mark .. "%#NimbleDiffLabel#" .. text:gsub("%%", "%%%%")
end

local function merge(value, set)
  local out = vim.tbl_filter(function(item)
    return item ~= "" and set[item:match("^([^:]+):")] == nil
  end, vim.split(value, ",", { plain = true }))
  for from, to in pairs(set) do
    out[#out + 1] = from .. ":" .. to
  end
  table.sort(out)
  return table.concat(out, ",")
end

local panes = {} -- diff window -> { ns, left }

-- Marks in a namespace only that window draws: the blank row under the label, above the first
-- line, and the changed lines in the removed colour on the left, the added one on the right (a diff
-- colour alone keeps the syntax colours, the drawing has none there).
local function paint(win)
  local pane = panes[win]
  if not pane or not vim.api.nvim_win_is_valid(win) then
    panes[win] = nil
    return
  end
  local buf = vim.api.nvim_win_get_buf(win)
  vim.api.nvim_buf_clear_namespace(buf, pane.ns, 0, -1)
  if not vim.wo[win].diff then
    return
  end
  vim.api.nvim_buf_set_extmark(buf, pane.ns, 0, 0, { virt_lines = { { { "" } } }, virt_lines_above = true })
  local text = pane.left and "NimbleDiffRemovedText" or "NimbleDiffAddedText"
  vim.api.nvim_win_call(win, function()
    for lnum = 1, vim.api.nvim_buf_line_count(buf) do
      if vim.fn.diff_hlID(lnum, 1) ~= 0 then
        vim.api.nvim_buf_set_extmark(buf, pane.ns, lnum - 1, 0, {
          end_row = lnum,
          hl_group = text,
          priority = 200,
          strict = false,
        })
      end
    end
  end)
end

local function side(_, winid, ctx)
  if not (ctx.layout_name or ""):match("^diff2") or not vim.api.nvim_win_is_valid(winid) then
    return
  end
  local left = ctx.symbol == "a"
  local tint = left and "NimbleDiffRemovedLine" or "DiffviewDiffAdd"
  local function set(name, value)
    vim.api.nvim_set_option_value(name, value, { win = winid, scope = "local" })
  end
  set("number", true)
  set("relativenumber", false)
  set("cursorline", false)
  -- When the band comes back with focus (ui/band.lua), it marks the number only: over a changed
  -- line Neovim draws a band with no foreground as an underline across the pane.
  set("cursorlineopt", "number")
  set("signcolumn", "no")
  set("foldcolumn", "0")
  set("statuscolumn", GUTTER)
  -- The label waits on git (the branch, whether a commit is HEAD), and so on Neovim's event loop.
  -- diffview runs this hook inside nvim_win_call() on the side, often while another tab page is
  -- shown: a float closed by a callback during that wait stays on Neovim's screen after it is
  -- freed, and the next redraw crashes. So the label comes once the call has returned.
  set("winbar", (" "):rep(10))
  set(
    "winhighlight",
    merge(vim.wo[winid].winhighlight, {
      DiffAdd = tint,
      DiffChange = tint,
      DiffText = tint,
      DiffDelete = "DiffviewDiffDeleteDim",
      WinSeparator = "DiffviewWinSeparator",
    })
  )
  local fill = vim.tbl_filter(function(item)
    local key = item:match("^([^:]+):")
    return item ~= "" and key ~= "diff" and key ~= "vert"
  end, vim.split(vim.wo[winid].fillchars, ",", { plain = true }))
  vim.list_extend(fill, { "diff:╱", "vert:" .. (left and "│" or " ") })
  set("fillchars", table.concat(fill, ","))
  if not panes[winid] then
    local ns = vim.api.nvim_create_namespace("")
    pcall(vim.api.nvim__ns_set, ns, { wins = { winid } })
    panes[winid] = { ns = ns }
  end
  panes[winid].left = left
  vim.schedule(function()
    if vim.api.nvim_win_is_valid(winid) then
      set("winbar", bar(winid, ctx.symbol))
    end
    paint(winid)
  end)
end

-- diffview centres the first change; a file that fits in its window shows from its first line,
-- with the blank row above it.
local function from_top()
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if panes[win] and vim.wo[win].diff then
      local ok, size = pcall(vim.api.nvim_win_text_height, win, {})
      if ok and size.all <= vim.api.nvim_win_get_height(win) then
        vim.api.nvim_win_call(win, function()
          vim.fn.winrestview({ topline = 1, topfill = vim.fn.diff_filler(1) + 1 })
        end)
      end
    end
  end
end

-- Scrolled back to the top, the window scrolled shows the blank row, but the other side follows
-- the diff alone and does not: show it on both, or the sides are a row apart.
local function level()
  local wins = vim.tbl_filter(function(win)
    return panes[win] ~= nil and vim.wo[win].diff
  end, vim.api.nvim_tabpage_list_wins(0))
  local function view(win)
    return vim.api.nvim_win_call(win, function()
      local v = vim.fn.winsaveview()
      return { top = v.topline == 1, gap = v.topline == 1 and v.topfill > vim.fn.diff_filler(1) }
    end)
  end
  local any = false
  for _, win in ipairs(wins) do
    if view(win).gap then
      any = true
    end
  end
  if not any then
    return
  end
  for _, win in ipairs(wins) do
    local v = view(win)
    if v.top and not v.gap then
      vim.api.nvim_win_call(win, function()
        vim.fn.winrestview({ topline = 1, topfill = vim.fn.diff_filler(1) + 1 })
      end)
    end
  end
end

local function setup(_, opts)
  colours()
  opts.hooks = vim.tbl_extend("force", opts.hooks or {}, { diff_buf_win_enter = side })
  require("diffview").setup(opts)
  pcall(function()
    DiffviewGlobal.emitter:on("file_open_new", function()
      vim.schedule(from_top)
    end)
  end)
  local group = vim.api.nvim_create_augroup("nimblevim.diffview", { clear = true })
  vim.api.nvim_create_autocmd({ "FileType", "BufWinEnter" }, {
    group = group,
    callback = function(ev)
      if vim.bo[ev.buf].filetype == "DiffviewFiles" then
        vim.schedule(function()
          panel(ev.buf)
        end)
      end
    end,
  })
  vim.api.nvim_create_autocmd("DiffUpdated", {
    group = group,
    callback = function()
      vim.schedule(function()
        for win in pairs(panes) do
          paint(win)
        end
      end)
    end,
  })
  vim.api.nvim_create_autocmd("WinScrolled", {
    group = group,
    callback = function()
      if next(panes) then
        level()
      end
    end,
  })
  vim.api.nvim_create_autocmd("WinClosed", {
    group = group,
    callback = function(ev)
      panes[tonumber(ev.match)] = nil
    end,
  })
  require("nimblevim.ui.band_edge").add("DiffviewFiles")
  require("nimblevim.ui.sidebar").watch("diffview", {
    filetype = "DiffviewFiles",
    title = "Diff viewer",
    hide_cursor = true,
    keys = {
      { "<CR>", "show diff" },
      { "<Tab>", "next file" },
      { "-", "stage or unstage" },
      { "X", "restore" },
      { "g?", "all keys", right = true },
    },
  })
end

return {
  id = "git.diffview",
  name = "Diff viewer",
  group = "Git",
  default = false,
  plugins = function()
    return {
      {
        "dlyongemallo/diffview-plus.nvim",
        version = "*",
        main = "diffview",
        opts = {
          -- A line deleted on the left gets DiffviewDiffAddAsDelete instead of DiffAdd (side() maps
          -- it again, to NimbleDiffRemovedLine).
          enhanced_diff_hl = true,
          use_icons = false,
          show_help_hints = false,
          show_root_path = false,
          signs = { fold_open = OPEN, fold_closed = CLOSED },
          -- The whole file shows, as drawn: no folds over the lines that did not change.
          view = { foldlevel = 99 },
          file_panel = {
            listing_style = "tree",
            tree_options = {
              flatten_dirs = true,
              folder_statuses = "never",
              folder_trailing_slash = false,
              folder_count_style = "none",
            },
            win_config = { position = "left", width = PANEL_WIDTH },
            always_show_sections = true,
          },
          -- diffview's own <leader>e (focus the panel) and <leader>b (toggle it) are buffer-local
          -- in the panel and the sides, and would beat the file tree and the buffers finder there.
          keymaps = {
            view = { { "n", "<leader>e", false }, { "n", "<leader>b", false } },
            file_panel = { { "n", "<leader>e", false }, { "n", "<leader>b", false } },
            file_history_panel = { { "n", "<leader>e", false }, { "n", "<leader>b", false } },
          },
        },
        config = setup,
        cmd = {
          "DiffviewOpen",
          "DiffviewToggle",
          "DiffviewClose",
          "DiffviewFileHistory",
          "DiffviewDiffFiles",
          "DiffviewMergeFiles",
          "DiffviewDiffDirs",
          "DiffviewWorktreeOverview",
          "DiffviewFocusFiles",
          "DiffviewToggleFiles",
          "DiffviewRefresh",
          "DiffviewLog",
        },
      },
    }
  end,
}
