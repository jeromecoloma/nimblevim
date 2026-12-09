-- The top bar, drawn as the tab line: the open files, then the branch, the changes, this file's
-- errors and warnings, the cursor position, a macro being recorded and the mode at the right end.
-- There is no status line at the bottom. ui.statusline owns everything on the right, the mode
-- included; editor.buffers owns the numbered list of files (without it only the current file shows).
--
-- M.layout(state, width) is pure: it returns the cells as { text, group, buf? } chunks that fill
-- exactly width cells, so every state can be tested without a screen. M.render() reads the editor
-- into a state and turns the chunks into the 'tabline' string.
local M = {}

local icons = require("nimblevim.ui.icons")

-- Which parts show; setup() and a module switched on live update it.
M.show = { status = true, tabs = true }

local PAD = 3 -- cells around a tab, the recording, "+N" and the right group; also between right items
local MODE_PAD = 2
local LEAD = 5 -- cells before the first tab: its number over the text of the path row below

-- nvim_get_mode().mode, first character, to the block's label (the mode's initial) and group suffix.
local MODES = {
  n = { "N", "Normal" },
  i = { "I", "Insert" },
  v = { "V", "Visual" },
  V = { "V", "Visual" },
  ["\22"] = { "V", "Visual" },
  s = { "S", "Visual" },
  S = { "S", "Visual" },
  ["\19"] = { "S", "Visual" },
  R = { "R", "Replace" },
  c = { "C", "Command" },
  ["!"] = { "C", "Command" },
  r = { "N", "Normal" },
  t = { "T", "Terminal" },
}

-- The label and group of the mode block for a mode as nvim_get_mode() gives it.
function M.mode(mode)
  local m = MODES[(mode or "n"):sub(1, 1)] or MODES.n
  return m[1], "NimbleBarMode" .. m[2]
end

local function plural(n, word)
  return ("%d %s%s"):format(n, word, n == 1 and "" or "s")
end

-- The size of a selection, shown in place of the position: lines over several lines, characters on
-- one line, rows by columns for a block. Columns are 1-based screen columns.
function M.selection(mode, l1, c1, l2, c2)
  local lines = math.abs(l2 - l1) + 1
  local first = mode:sub(1, 1)
  if first == "\22" or first == "\19" then
    return ("%dx%d"):format(lines, math.abs(c2 - c1) + 1)
  end
  if (first == "v" or first == "s") and lines == 1 then
    return plural(math.abs(c2 - c1) + 1, "char")
  end
  return plural(lines, "line")
end

local function width(chunks)
  local w = 0
  for _, c in ipairs(chunks) do
    w = w + vim.api.nvim_strwidth(c[1])
  end
  return w
end

local function append(out, chunks)
  for _, c in ipairs(chunks) do
    out[#out + 1] = c
  end
  return out
end

local function pad(n, group)
  return { (" "):rep(n), group or "NimbleBar" }
end

-- Cuts text to at most n cells, ending in "…" when cut.
local function cut(text, n)
  if vim.api.nvim_strwidth(text) <= n then
    return text
  end
  if n <= 0 then
    return ""
  end
  local out, w = "", 0
  for _, ch in ipairs(vim.fn.split(text, "\\zs")) do
    local cw = vim.api.nvim_strwidth(ch)
    if w + cw > n - 1 then
      break
    end
    out, w = out .. ch, w + cw
  end
  return out .. "…"
end

-- The icon groups are fg only, and a tab's background is not the bar's: an icon on a tab takes a
-- group of its own, the icon's colour on the tab's background. Made once per scheme.
local made = {}
local function on(role, base)
  local name = role.hl .. "On" .. base
  if not made[name] then
    local fg = vim.api.nvim_get_hl(0, { name = role.hl, link = false }).fg
    local bg = vim.api.nvim_get_hl(0, { name = base, link = false }).bg
    vim.api.nvim_set_hl(0, name, { fg = fg, bg = bg })
    made[name] = true
  end
  return name
end

-- One tab: number, two spaces, the file's icon, name, and the unsaved dot when it has unsaved changes.
local function tab(t, number, name)
  local cur = t.current
  local base = cur and "NimbleBarTabCurrent" or "NimbleBarTab"
  local out = { pad(PAD, base) }
  if number then
    out[#out + 1] = { tostring(number), cur and "NimbleBarTabNumberCurrent" or base, buf = t.buf }
    out[#out + 1] = { "  ", base, buf = t.buf }
  end
  local icon = icons.file(t.name)
  out[#out + 1] = { icon.glyph .. " ", on(icon, base), buf = t.buf }
  out[#out + 1] = { name or t.name, base, buf = t.buf }
  if t.modified then
    local dot = icons.get("mark.modified")
    out[#out + 1] = { " ", base, buf = t.buf }
    out[#out + 1] = { dot.glyph, on(dot, base), buf = t.buf }
  end
  out[#out + 1] = pad(PAD, base)
  return out
end

local function more(n)
  return { pad(PAD), { "+" .. n, "NimbleBarMore" }, pad(PAD) }
end

-- The right group's items in screen order, each a list of chunks.
local function right_items(s)
  local items = {}
  if s.branch and s.branch ~= "" then
    items[#items + 1] = { id = "branch", chunks = { icons.chunk("git.branch"), { s.branch, "NimbleBarBranch" } } }
  end
  local c = s.changes
  if c then
    local d = {}
    for _, part in ipairs({
      { c.added, "+", "NimbleBarAdd" },
      { c.changed, "~", "NimbleBarChange" },
      { c.removed, "-", "NimbleBarDelete" },
    }) do
      if (part[1] or 0) > 0 then
        if #d > 0 then
          d[#d + 1] = pad(1)
        end
        d[#d + 1] = { part[2] .. part[1], part[3] }
      end
    end
    if #d > 0 then
      items[#items + 1] = { id = "changes", chunks = d }
    end
  end
  local d = {}
  for _, part in ipairs({ { s.errors, "error", "NimbleBarError" }, { s.warnings, "warning", "NimbleBarWarn" } }) do
    if (part[1] or 0) > 0 then
      if #d > 0 then
        d[#d + 1] = pad(2)
      end
      d[#d + 1] = icons.chunk(icons.diagnostic(part[2]))
      d[#d + 1] = { tostring(part[1]), part[3] }
    end
  end
  if #d > 0 then
    items[#items + 1] = { id = "diagnostics", chunks = d }
  end
  if s.position and s.position ~= "" then
    items[#items + 1] = { id = "position", chunks = { { s.position, "NimbleBarPos" } } }
  end
  return items
end

-- What gives way first when the bar is too narrow; the position never does.
M.drop_order = { "changes", "branch", "diagnostics" }

local function right_group(items, dropped)
  local out = {}
  for _, item in ipairs(items) do
    if not dropped[item.id] then
      out[#out + 1] = pad(PAD)
      append(out, item.chunks)
    end
  end
  if #out > 0 then
    out[#out + 1] = pad(PAD)
  end
  return out
end

-- The widest run of tabs that holds the current one, leftmost first, with "+N" for the rest.
local function window(tabs, widths, cur, avail)
  local n = #tabs
  local function cost(i, j)
    local w = 0
    for k = i, j do
      w = w + widths[k]
    end
    local hidden = n - (j - i + 1)
    return w + (hidden > 0 and width(more(hidden)) or 0)
  end
  for i = 1, cur do
    if cost(i, cur) <= avail then
      local j = cur
      while j < n and cost(i, j + 1) <= avail do
        j = j + 1
      end
      return i, j
    end
  end
end

-- state: {
--   mode = "n", recording = "q",              -- nil when ui.statusline is off
--   tabs = { { name, current, modified, buf }, ... }, numbered = true,
--   branch = "main", changes = { added, changed, removed }, errors = 2, warnings = 1,
--   position = "26:9" (or "4 lines"),
-- }
-- Returns chunks { text, group, buf = number? } that fill exactly width cells.
function M.layout(s, cols)
  local left = { pad(LEAD) }
  local status = {}
  if s.recording and s.recording ~= "" then
    append(status, {
      icons.chunk("mark.recording"),
      { "recording @" .. s.recording, "NimbleBarRecording" },
      pad(PAD, "NimbleBarRecording"),
    })
  end
  if s.mode then
    local label, group = M.mode(s.mode)
    status[#status + 1] = { (" "):rep(MODE_PAD) .. label .. (" "):rep(MODE_PAD), group }
  end

  local tabs = s.tabs or {}
  local cur = 1
  local widths = {}
  for i, t in ipairs(tabs) do
    if t.current then
      cur = i
    end
    widths[i] = width(tab(t, s.numbered and i or nil))
  end
  local all_tabs = 0
  for _, w in ipairs(widths) do
    all_tabs = all_tabs + w
  end

  local items = right_items(s)
  local fixed = width(left)
  local function right_with(k)
    local dropped = {}
    for i = 1, k do
      dropped[M.drop_order[i]] = true
    end
    local r = right_group(items, dropped)
    if #status > 0 and #r == 0 then
      r[1] = pad(PAD)
    end
    return append(r, status)
  end

  -- Every tab, dropping right items in order while that is what it takes; else fold the tabs that
  -- do not fit into "+N", keeping the right group whole while two tabs still show and dropping its
  -- items otherwise, then for the current tab alone.
  local middle, right
  for k = 0, #M.drop_order do
    local r = right_with(k)
    if fixed + all_tabs + width(r) <= cols then
      middle, right = {}, r
      for i, t in ipairs(tabs) do
        append(middle, tab(t, s.numbered and i or nil))
      end
      break
    end
  end
  for _, least in ipairs({ math.min(2, #tabs), 1 }) do
    for k = 0, #M.drop_order do
      if middle or #tabs == 0 then
        break
      end
      local r = right_with(k)
      local i, j = window(tabs, widths, cur, cols - fixed - width(r))
      if i and j - i + 1 >= least then
        middle, right = {}, r
        for x = i, j do
          append(middle, tab(tabs[x], s.numbered and x or nil))
        end
        if #tabs - (j - i + 1) > 0 then
          append(middle, more(#tabs - (j - i + 1)))
        end
      end
    end
  end
  if not middle then
    -- Only the current tab, its name cut to what is left.
    right = right_with(#M.drop_order)
    middle = {}
    local t = tabs[cur]
    if t then
      local hidden = #tabs - 1
      local room = cols - fixed - width(right) - (widths[cur] - vim.api.nvim_strwidth(t.name))
      if hidden > 0 and room - width(more(hidden)) >= 2 then
        room = room - width(more(hidden))
      else
        hidden = 0
      end
      if room >= 2 then
        middle = tab(t, s.numbered and cur or nil, cut(t.name, room))
        if hidden > 0 then
          append(middle, more(hidden))
        end
      end
    end
  end

  local out = append(append({}, left), middle)
  local fill = cols - width(out) - width(right)
  if fill > 0 then
    out[#out + 1] = pad(fill)
  end
  append(out, right)

  -- Narrower than the position and the mode: cut at the left edge, the mode stays.
  local w, cutout = 0, {}
  for i = #out, 1, -1 do
    local c = out[i]
    local cw = vim.api.nvim_strwidth(c[1])
    if w + cw > cols then
      if cols - w > 0 then
        local n = vim.fn.strchars(c[1])
        table.insert(cutout, 1, { vim.fn.strcharpart(c[1], n - (cols - w)), c[2], buf = c.buf })
      end
      break
    end
    table.insert(cutout, 1, c)
    w = w + cw
  end
  return cutout
end

-- The bar as plain text, for tests.
function M.text(chunks)
  return table.concat(vim.tbl_map(function(c)
    return c[1]
  end, chunks))
end

-- Reading the editor -------------------------------------------------------------------------

local last_file -- the listed buffer last entered, current while a sidebar or a float has focus
local prev_file -- the one before it: a buffer can be listed for a moment (the quickfix list's)
local last_win -- the window that showed it, whose position the bar keeps showing meanwhile

-- Read without vim.bo: getting a buffer's option switches to that buffer for a moment, and the bar
-- is drawn while buffers are being wiped (Neovim then crashes freeing that buffer's options).
local function is_file(buf)
  return buf ~= nil and vim.fn.buflisted(buf) == 1
end

local function current_file()
  local buf = vim.api.nvim_get_current_buf()
  if is_file(buf) then
    if buf ~= last_file then
      prev_file, last_file = last_file, buf
    end
    if vim.api.nvim_win_get_config(0).relative == "" then
      last_win = vim.api.nvim_get_current_win()
    end
    return buf
  end
  if is_file(last_file) then
    return last_file
  end
  if is_file(prev_file) then
    return prev_file
  end
end

-- File names, with the parent folder for names that two open files share.
local function names(infos)
  local tails, count = {}, {}
  for i, info in ipairs(infos) do
    local tail = info.name == "" and "[No Name]" or vim.fn.fnamemodify(info.name, ":t")
    tails[i] = tail
    count[tail] = (count[tail] or 0) + 1
  end
  for i, info in ipairs(infos) do
    if info.name ~= "" and count[tails[i]] > 1 then
      tails[i] = vim.fn.fnamemodify(info.name, ":h:t") .. "/" .. tails[i]
    end
  end
  return tails
end

-- The window that shows file beside a sidebar or a float: the last one it was current in, else
-- the previous window, else any in this tab page. A new split shows the file for a moment before
-- a sidebar takes it over, so the last one can have changed.
local function file_win(file)
  local wins = { last_win or 0, vim.fn.win_getid(vim.fn.winnr("#")) }
  vim.list_extend(wins, vim.api.nvim_tabpage_list_wins(0))
  for _, win in ipairs(wins) do
    if
      vim.api.nvim_win_is_valid(win)
      and vim.api.nvim_win_get_buf(win) == file
      and vim.api.nvim_win_get_config(win).relative == ""
    then
      return win
    end
  end
end

local function position(mode, file)
  local win = file and not is_file(vim.api.nvim_get_current_buf()) and file_win(file)
  if win then
    -- A sidebar or a float has focus: the position of the file beside it, as drawn.
    return vim.api.nvim_win_call(win, function()
      return ("%d:%d"):format(vim.fn.line("."), vim.fn.virtcol("."))
    end)
  end
  local first = mode:sub(1, 1)
  if MODES[first] and MODES[first][2] == "Visual" then
    local v, dot = vim.fn.getpos("v"), vim.fn.getpos(".")
    local c1 = vim.fn.virtcol({ v[2], v[3] })
    local c2 = vim.fn.virtcol({ dot[2], dot[3] })
    return M.selection(mode, v[2], c1, dot[2], c2)
  end
  return ("%d:%d"):format(vim.fn.line("."), vim.fn.virtcol("."))
end

-- The editor's state as M.layout takes it.
function M.state()
  local s = {}
  local file = current_file()
  -- The listed buffers by number, the order of util/buffers.list() and the <leader>N keys.
  local infos = {}
  if M.show.tabs then
    infos = vim.fn.getbufinfo({ buflisted = 1 })
    s.numbered = true
  elseif file then
    infos = vim.fn.getbufinfo(file)
  end
  local labels = names(infos)
  s.tabs = {}
  for i, info in ipairs(infos) do
    s.tabs[i] = { name = labels[i], current = info.bufnr == file, modified = info.changed == 1, buf = info.bufnr }
  end

  if M.show.status then
    local mode = vim.api.nvim_get_mode().mode
    s.mode = mode
    s.recording = vim.fn.reg_recording()
    s.position = position(mode, file)
    if file then
      local counts = vim.diagnostic.count(file)
      s.errors = counts[vim.diagnostic.severity.ERROR] or 0
      s.warnings = counts[vim.diagnostic.severity.WARN] or 0
      s.branch = vim.b[file].gitsigns_head
      local git = vim.b[file].gitsigns_status_dict
      if type(git) == "table" then
        s.changes = { added = git.added, changed = git.changed, removed = git.removed }
      end
    end
  end
  return s
end

-- Clicking a file's tab shows that file.
function M.click(buf)
  if is_file(buf) then
    vim.api.nvim_set_current_buf(buf)
  end
end

-- The 'tabline' value.
function M.render()
  local ok, chunks = pcall(function()
    return M.layout(M.state(), vim.o.columns)
  end)
  if not ok then
    return "%#NimbleBar#"
  end
  local out = {}
  local clicking
  for _, c in ipairs(chunks) do
    if c.buf ~= clicking then
      if clicking then
        out[#out + 1] = "%X"
      end
      if c.buf then
        out[#out + 1] = ("%%%d@v:lua.NimbleBarClick@"):format(c.buf)
      end
      clicking = c.buf
    end
    out[#out + 1] = "%#" .. c[2] .. "#" .. c[1]:gsub("%%", "%%%%")
  end
  if clicking then
    out[#out + 1] = "%X"
  end
  return table.concat(out)
end

-- The tab line's click labels call a global function.
_G.NimbleBarClick = M.click

M.tabline = "%!v:lua.require'nimblevim.ui.bar'.render()"

-- Shown once a UI enters, and only redrawn from then on. Drawn in a script with no screen (nvim -l,
-- as the headless tests run) after 'columns' grew, any tab line makes Neovim write past the end of
-- its table of click areas and crash.
local active = false

-- The tab page on the screen. To set a buffer or an option in a window of another tab page
-- (nvim_win_call(), nvim_win_set_buf(), as diffview does), Neovim makes that tab page current for a
-- moment with no TabEnter, and BufEnter and the rest fire in there. :redrawtabline flushes the
-- screen, which then puts that tab page's floats on it: closed later from the tab page on screen, a
-- float stays drawn after it is freed and the next redraw crashes. From there the tab line waits.
local shown
local waiting = false

local function on_screen()
  return not shown or not vim.api.nvim_tabpage_is_valid(shown) or vim.api.nvim_get_current_tabpage() == shown
end

local function redraw()
  if not active then
    return
  end
  if on_screen() then
    pcall(vim.cmd.redrawtabline)
  elseif not waiting then
    waiting = true
    vim.schedule(function()
      waiting = false
      if on_screen() then
        pcall(vim.cmd.redrawtabline)
      end
    end)
  end
end

local function start()
  active = true
  shown = vim.api.nvim_get_current_tabpage()
  vim.o.tabline = M.tabline
  vim.o.showtabline = 2
  redraw()
end

-- Reads which modules show their parts; a module switched on live calls it again.
function M.refresh()
  local modules = require("nimblevim.modules")
  M.show.status = modules.running("ui.statusline")
  M.show.tabs = modules.running("editor.buffers")
  redraw()
end

function M.setup()
  M.refresh()
  local group = vim.api.nvim_create_augroup("nimblevim_bar", { clear = true })
  if #vim.api.nvim_list_uis() > 0 then
    start()
  else
    vim.api.nvim_create_autocmd("UIEnter", { group = group, once = true, callback = start })
  end
  vim.api.nvim_create_autocmd("TabEnter", {
    group = group,
    callback = function()
      shown = vim.api.nvim_get_current_tabpage()
    end,
  })
  vim.api.nvim_create_autocmd({
    "ModeChanged",
    "CursorMoved",
    "CursorMovedI",
    "BufEnter",
    "BufAdd",
    "BufModifiedSet",
    "BufWritePost",
    "BufFilePost",
    "WinEnter",
    "DiagnosticChanged",
    "RecordingEnter",
    "VimResized",
  }, { group = group, callback = redraw })
  -- After these the buffer list or the register is only right once the event is over.
  vim.api.nvim_create_autocmd({ "BufDelete", "BufWipeout", "RecordingLeave" }, {
    group = group,
    callback = function()
      vim.schedule(redraw)
    end,
  })
  vim.api.nvim_create_autocmd("OptionSet", { group = group, pattern = "buflisted", callback = redraw })
  -- The quickfix and location lists are not files: out of the buffer list, so out of the bar, its
  -- numbers and space b.
  vim.api.nvim_create_autocmd("FileType", {
    group = group,
    pattern = "qf",
    callback = function(args)
      vim.bo[args.buf].buflisted = false
    end,
  })
  vim.api.nvim_create_autocmd("User", { group = group, pattern = "GitSignsUpdate", callback = redraw })
  vim.api.nvim_create_autocmd("User", { group = group, pattern = "NimbleModuleOn", callback = M.refresh })
  vim.api.nvim_create_autocmd("ColorScheme", {
    group = group,
    callback = function()
      made = {}
    end,
  })
end

return M
