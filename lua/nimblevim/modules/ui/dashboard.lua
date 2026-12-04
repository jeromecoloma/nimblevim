-- The start screen, Nimble Vim's own (no plugin): the leaf, the name, this folder with its git
-- branch and changes, the files last opened here (1-5 open them), the keys, and the version with
-- the plugin updates waiting. Centred in its window, laid out again when the window changes size.
-- Icons come from ui/icons.lua: the actions', the file types', the git states', the heading's.
local icons = require("nimblevim.ui.icons")
local leaf = require("nimblevim.theme.leaf")

local M = {
  id = "ui.dashboard",
  name = "Start screen",
  group = "Look",
  default = true,
}

M.filetype = "nimblestart"
M.ns = vim.api.nvim_create_namespace("nimblevim.start")

local RECENT = 5
local BLOCK = 70

-- Per start buffer: what it shows and which recent file is selected.
local screens = {}

local registered = false
local function colours()
  if registered then
    return
  end
  registered = true
  -- Under tokyonight these take its colours. A default link comes back after every :colorscheme.
  local links = {
    NimbleStartLeaf = "String",
    NimbleStartName = "Title",
    NimbleStartText = "Normal",
    NimbleStartMuted = "Comment",
    NimbleStartKeycap = "PmenuSel",
    NimbleStartSelect = "CursorLine",
    NimbleStartSelectName = "Title",
    NimbleStartBar = "String",
  }
  for name, link in pairs(links) do
    vim.api.nvim_set_hl(0, name, { link = link, default = true })
  end
  require("nimblevim.theme").add(function(p)
    return {
      NimbleStartLeaf = { fg = p.leaf },
      NimbleStartName = { fg = p.fg_bright, bold = true },
      NimbleStartText = { fg = p.fg },
      NimbleStartMuted = { fg = p.muted },
      NimbleStartKeycap = { fg = p.type, bg = p.selection, bold = true },
      NimbleStartSelect = { bg = p.band },
      NimbleStartSelectName = { fg = p.fg_bright, bold = true },
      NimbleStartBar = { fg = p.leaf, bg = p.band },
    }
  end)
end

local function running(id)
  return require("nimblevim.modules").running(id)
end

local function width(s)
  return vim.api.nvim_strwidth(s)
end

-- Data ------------------------------------------------------------------------------------------

-- The files last opened under this folder, newest first (util/recent.lua): { path, name, folder }.
local function recent(cwd)
  local roots = { cwd }
  local real = vim.uv.fs_realpath(cwd)
  if real and real ~= cwd then
    roots[2] = real
  end
  local out, seen = {}, {}
  for _, path in ipairs(require("nimblevim.util.recent").files()) do
    for _, root in ipairs(roots) do
      local rel = vim.startswith(path, root .. "/") and path:sub(#root + 2)
      if rel and not seen[rel] and not rel:find("^%.git/") and vim.fn.filereadable(path) == 1 then
        seen[rel] = true
        local folder = vim.fs.dirname(rel)
        out[#out + 1] = { path = cwd .. "/" .. rel, name = vim.fs.basename(rel), folder = folder == "." and "" or folder }
        break
      end
    end
    if #out == RECENT then
      break
    end
  end
  return out
end

local function state(xy)
  if xy == "??" then
    return "untracked"
  elseif xy:find("R") then
    return "renamed"
  elseif xy:find("D") then
    return "deleted"
  elseif xy:find("A") then
    return "added"
  end
  return "modified"
end

-- `git status --porcelain=v1 --branch` read into { branch, count, files = { [path] = state },
-- dirs = { { path/, state } } }, a state as ui/icons.lua's git() takes it; its paths are the
-- repository root's, made whole with root.
function M.parse_git(out, root)
  local git = { count = 0, files = {}, dirs = {} }
  for _, line in ipairs(vim.split(out or "", "\n", { trimempty = true })) do
    if vim.startswith(line, "## ") then
      local head = line:sub(4)
      git.branch = head:match("^No commits yet on (%S+)") or head:match("^(.-)%.%.%.") or head:match("^(%S+)")
    elseif #line > 3 then
      local path = line:sub(4):gsub("^.* %-> ", ""):gsub('^"(.*)"$', "%1")
      local full = root .. "/" .. path
      git.count = git.count + 1
      if vim.endswith(path, "/") then
        git.dirs[#git.dirs + 1] = { full, state(line:sub(1, 2)) }
      else
        git.files[full] = state(line:sub(1, 2))
      end
    end
  end
  return git
end

local NO_GIT = { none = true, count = 0, files = {}, dirs = {} }

local function git_state(git, path)
  if not git or git.none then
    return nil
  end
  if git.files[path] then
    return git.files[path]
  end
  for _, dir in ipairs(git.dirs) do
    if vim.startswith(path, dir[1]) then
      return dir[2]
    end
  end
end

-- Plugins with an update waiting, once lazy.nvim's checker or Health's check has looked; nil before.
function M.updates()
  local ok, Config = pcall(require, "lazy.core.config")
  if not ok or type(Config.plugins) ~= "table" then
    return nil
  end
  local checked = vim.tbl_get(Config, "options", "checker", "enabled")
  local health = package.loaded["nimblevim.health"]
  if not checked and not (health and health.updates_state().state == "done") then
    return nil
  end
  local n = 0
  for _, plugin in pairs(Config.plugins) do
    if plugin._ and plugin._.updates then
      n = n + 1
    end
  end
  return n
end

local function terminal()
  require("nimblevim.util.terminal").toggle()
end

-- The keys under the list, for what the other modules bring, so none points at a module that is
-- off; s only when this folder has a saved session. Each has its icon's role.
local function keys()
  local list = {}
  local function add(key, label, icon, fn)
    list[#list + 1] = { key = key, label = label, icon = icon, fn = fn }
  end
  if running("editor.finder") then
    add("f", "Find file", "ui.search", function()
      require("nimblevim.util.finder").files()
    end)
  end
  add("n", "New file", "ui.new_file", function()
    vim.cmd("enew")
    vim.cmd.startinsert()
  end)
  if running("editor.terminal") then
    add("t", "Terminal", "ui.terminal", terminal)
  end
  if running("editor.session") then
    local session = require("nimblevim.modules").get("editor.session")
    if session and session.saved() then
      add("s", "Last session", "ui.recent", function()
        vim.cmd("NimbleSession")
      end)
    end
  end
  add("m", "Modules", "ui.module", function()
    vim.cmd("Nimble")
  end)
  add("q", "Quit", "ui.quit", function()
    vim.cmd("qa")
  end)
  return list
end

-- Layout ----------------------------------------------------------------------------------------

-- A row: chunks { text, hl } from col; sel marks the selected recent file.
local function line(chunks, col)
  return { chunks = chunks, col = col }
end

local function centred(chunks, cols)
  local w = 0
  for _, c in ipairs(chunks) do
    w = w + width(c[1])
  end
  return line(chunks, math.max(0, math.floor((cols - w) / 2)))
end

-- s cut to w cells, from the left (keeps the end) or the right.
local function cut(s, w, left)
  if width(s) <= w then
    return s
  end
  if w <= 0 then
    return ""
  end
  local chars = vim.fn.split(s, "\\zs")
  while #chars > 0 and width(table.concat(chars)) > w - 1 do
    if left then
      table.remove(chars, 1)
    else
      table.remove(chars)
    end
  end
  return left and "…" .. table.concat(chars) or table.concat(chars) .. "…"
end

-- A recent file's row, block cells wide: 2 cells of padding (the bar sits in the first), the
-- number, the file-type icon, the name, the folder filling the rest, the git state's icon at the
-- right.
local function recent_row(i, file, mark, block, selected)
  local inner = block - 4
  local git = mark and icons.git(mark)
  local tail = git and 3 or 0
  local name = cut(file.name, inner - 7 - tail)
  local room = inner - 7 - width(name) - tail
  local folder = cut(file.folder, room, true)
  local chunks = {
    { "  " },
    { tostring(i), "NimbleKey" },
    { "  " },
    icons.chunk(icons.file(file.name)),
    { name, selected and "NimbleStartSelectName" or "NimbleStartText" },
    { "  " },
    { folder .. (" "):rep(math.max(0, room - width(folder))), "NimbleStartMuted" },
  }
  if git then
    vim.list_extend(chunks, { { "  " }, { git.glyph, git.hl } })
  end
  chunks[#chunks + 1] = { "  " }
  return chunks
end

local function project_line(s)
  local chunks = { { vim.fs.basename(s.cwd), "NimbleStartText" } }
  local git = s.git
  if git and git.none then
    vim.list_extend(chunks, { { "  " }, { "not a git repository", "NimbleStartMuted" } })
  elseif git then
    if git.branch then
      vim.list_extend(chunks, { { "  " }, icons.chunk("git.branch"), { git.branch, "NimbleStartMuted" } })
    end
    if git.count > 0 then
      local count = git.count == 1 and "1 file changed" or (git.count .. " files changed")
      vim.list_extend(chunks, { { "  " }, { count, "Changed" } })
    end
  end
  return chunks
end

local function footer()
  local version = require("nimblevim").version
  local n = M.updates()
  if not (n and n > 0) then
    return { { version, "NimbleStartMuted" } }
  end
  return {
    { version .. "  ·  ", "NimbleStartMuted" },
    icons.chunk("mark.update"),
    { n == 1 and "1 plugin update waiting" or (n .. " plugin updates waiting"), "NimbleStartMuted" },
  }
end

local function key_items(s, gap)
  local items = {}
  for _, k in ipairs(s.keys) do
    items[#items + 1] = { " " .. k.key .. " ", k.label, label_icon = k.icon and icons.get(k.icon) }
  end
  return items, { gap = gap, key_hl = "NimbleStartKeycap", label_hl = "NimbleStartText" }
end

local function has_key(s, key)
  return vim.iter(s.keys):any(function(k)
    return k.key == key
  end)
end

-- Where everything goes in a window of rows x cols: { lines = { [row] = line }, rows = { [i] = row
-- of recent file i }, block = { col, width } }, rows 1-based. The stack (leaf to keys) is centred
-- over the rows above the footer, which sits 3 rows from the bottom. Short windows take the small
-- leaf, then tighter gaps, then the name alone, then fewer recent files.
function M.layout(s, rows, cols)
  local block = math.max(20, math.min(BLOCK, cols - 2))
  local block_col = math.max(0, math.floor((cols - block) / 2))
  local arts = {}
  for _, art in ipairs({ leaf.full, leaf.small }) do
    local lines = vim.split(art, "\n")
    local w = vim.iter(lines):fold(0, function(n, l)
      return math.max(n, width(l))
    end)
    if w <= cols then
      arts[#arts + 1] = { lines = lines, width = w }
    end
  end

  local function build(art, tight, shown)
    local out, rows_of = {}, {}
    local function blank(n)
      for _ = 1, n do
        out[#out + 1] = false
      end
    end
    if art then
      local col = math.max(0, math.floor((cols - art.width) / 2))
      for _, l in ipairs(art.lines) do
        out[#out + 1] = line({ { l, "NimbleStartLeaf" } }, col)
      end
      blank(tight and 1 or 2)
    end
    out[#out + 1] = centred({ { leaf.name, "NimbleStartName" } }, cols)
    out[#out + 1] = centred(project_line(s), cols)
    local list = vim.list_slice(s.recent, 1, shown)
    if #list > 0 then
      blank(tight and 1 or 2)
      -- The heading's icon over the file icons, its text over the names.
      local hint = "press a number  "
      out[#out + 1] = line({
        { "     " },
        icons.chunk(icons.heading("Recent files")),
        { "Recent files", "NimbleStartMuted" },
        { (" "):rep(math.max(1, block - 19 - #hint)) .. hint, "NimbleStartMuted" },
      }, block_col)
      blank(1)
      for i, file in ipairs(list) do
        local selected = i == s.selected
        out[#out + 1] = line(recent_row(i, file, git_state(s.git, file.path), block, selected), block_col)
        out[#out].sel = selected
        rows_of[i] = #out
      end
      blank(tight and 1 or 3)
    else
      blank(tight and 1 or 3)
      out[#out + 1] = centred({ { "Nothing opened in this folder yet.", "NimbleStartMuted" } }, cols)
      local hint = { { "Press ", "NimbleStartMuted" } }
      if has_key(s, "f") then
        vim.list_extend(hint, {
          { "f", "NimbleKey" },
          { " to find a file, or ", "NimbleStartMuted" },
          { "n", "NimbleKey" },
          { " to start a new one.", "NimbleStartMuted" },
        })
      else
        vim.list_extend(hint, { { "n", "NimbleKey" }, { " to start a new file.", "NimbleStartMuted" } })
      end
      out[#out + 1] = centred(hint, cols)
      blank(tight and 1 or 4)
    end
    -- The keys on one row, the gaps narrower when it is too wide, else on as many rows as needed.
    local keyrow = require("nimblevim.ui.keyrow")
    local items, opts
    for _, gap in ipairs({ 4, 2, 1 }) do
      items, opts = key_items(s, gap)
      if keyrow.width(items, opts) <= cols then
        break
      end
    end
    local row = {}
    for _, item in ipairs(items) do
      if #row > 0 and keyrow.width(vim.list_extend(vim.list_slice(row), { item }), opts) > cols then
        out[#out + 1] = centred(keyrow.chunks(row, nil, opts), cols)
        row = {}
      end
      row[#row + 1] = item
    end
    out[#out + 1] = centred(keyrow.chunks(row, math.min(cols, keyrow.width(row, opts)), opts), cols)
    return out, rows_of
  end

  -- Each try: the leaf, tight gaps, how many recent files.
  local tries = {}
  for _, art in ipairs(arts) do
    tries[#tries + 1] = { art, false, RECENT }
  end
  if #arts > 0 then
    tries[#tries + 1] = { arts[#arts], true, RECENT }
  end
  tries[#tries + 1] = { nil, false, RECENT }
  for n = RECENT, 1, -1 do
    tries[#tries + 1] = { nil, true, n }
  end
  local stack, rows_of, tight
  for _, try in ipairs(tries) do
    stack, rows_of = build(try[1], try[2], try[3])
    tight = try[2]
    if #stack + (tight and 2 or 5) <= rows then
      break
    end
  end

  -- With nothing opened yet the stack starts where a list of files would put it, so the leaf
  -- stays in its place between the two.
  local height = #stack + (#s.recent == 0 and (tight and 5 or 3) or 0)
  local top = tight and math.max(0, math.ceil((rows - 2 - height) / 2))
    or math.max(1, math.ceil((rows - 7 - height) / 2))
  local lines = {}
  for i, l in ipairs(stack) do
    lines[top + i] = l or nil
  end
  lines[math.max(tight and rows or rows - 2, top + #stack + 1)] = centred(footer(), cols)
  local at = {}
  for i, r in pairs(rows_of) do
    at[i] = top + r
  end
  return { lines = lines, rows = at, block = { col = block_col, width = block } }
end

-- Drawing ---------------------------------------------------------------------------------------

local function window(buf)
  for _, win in ipairs(vim.fn.win_findbuf(buf)) do
    if vim.api.nvim_win_get_config(win).relative == "" then
      return win
    end
  end
end

-- The rows of win (1-based) a frame over the screen covers in part: left out while it is open, so
-- nothing of them shows beside it.
local function covered(win, rows, cols)
  local out = {}
  local pos = vim.api.nvim_win_get_position(win)
  for _, o in ipairs(require("nimblevim.ui.frame").covers()) do
    if o.col < pos[2] + cols and o.col + o.width > pos[2] then
      for r = math.max(1, o.row - pos[1] + 1), math.min(rows, o.row + o.height - pos[1]) do
        out[r] = true
      end
    end
  end
  return out
end

function M.render(buf)
  local s, win = screens[buf], window(buf)
  if not (s and win and vim.api.nvim_buf_is_valid(buf)) then
    return
  end
  local rows, cols = vim.api.nvim_win_get_height(win), vim.api.nvim_win_get_width(win)
  local layout = M.layout(s, rows, cols)
  s.layout = layout
  local count = rows
  for r in pairs(layout.lines) do
    count = math.max(count, r)
  end
  local hidden = covered(win, rows, cols)
  local text, marks = {}, {}
  for r = 1, count do
    local l = not hidden[r] and layout.lines[r]
    local parts = {}
    if l then
      parts[1] = (" "):rep(l.col)
      local byte = l.col
      for _, chunk in ipairs(l.chunks) do
        parts[#parts + 1] = chunk[1]
        if chunk[2] then
          marks[#marks + 1] = { r - 1, byte, byte + #chunk[1], chunk[2] }
        end
        byte = byte + #chunk[1]
      end
      if l.sel then
        marks[#marks + 1] = { r - 1, l.col, byte, "NimbleStartSelect", sel = true }
      end
    end
    text[r] = table.concat(parts)
  end
  vim.bo[buf].modifiable = true
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, text)
  vim.bo[buf].modifiable = false
  vim.bo[buf].modified = false
  vim.api.nvim_buf_clear_namespace(buf, M.ns, 0, -1)
  for _, m in ipairs(marks) do
    -- The selected row's band under the text colours, the leaf bar over its first cell.
    vim.api.nvim_buf_set_extmark(buf, M.ns, m[1], m[2], { end_col = m[3], hl_group = m[4], priority = m.sel and 10 or 100 })
    if m.sel then
      vim.api.nvim_buf_set_extmark(buf, M.ns, m[1], 0, {
        virt_text = { { "▎", "NimbleStartBar" } },
        virt_text_pos = "overlay",
        virt_text_win_col = layout.block.col,
        priority = 200,
      })
    end
  end
  vim.api.nvim_win_call(win, function()
    vim.fn.winrestview({ topline = 1, leftcol = 0 })
  end)
  pcall(vim.api.nvim_win_set_cursor, win, { layout.rows[s.selected] or 1, 0 })
end

-- The start screen of buf (the current buffer when nil), or nil: { cwd, recent, keys, selected,
-- git, layout }.
function M.screen(buf)
  return screens[buf or vim.api.nvim_get_current_buf()]
end

function M.select(buf, i)
  local s = screens[buf]
  if not s or #s.recent == 0 then
    return
  end
  s.selected = math.max(1, math.min(i, #s.recent))
  M.render(buf)
end

local function open_recent(buf, i)
  local s = screens[buf]
  local file = s and s.recent[i]
  if file then
    vim.cmd.edit(vim.fn.fnameescape(file.path))
  end
end

-- The top bar goes while the screen shows only start screens (floats over them do not count), and
-- the cursor is hidden while one is the current window. Both come back as they were.
local saved = {}
local function only_start()
  local any = false
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if vim.api.nvim_win_get_config(win).relative == "" then
      if not screens[vim.api.nvim_win_get_buf(win)] then
        return false
      end
      any = true
    end
  end
  return any
end

local function no_tabline()
  if vim.o.showtabline ~= 0 then
    saved.setting = true
    vim.o.showtabline = 0
    saved.setting = nil
  end
end

local function sync()
  if only_start() then
    -- A top bar switched on meanwhile (a plugin loading) shows once the start screen goes.
    if saved.showtabline == nil or vim.o.showtabline ~= 0 then
      saved.showtabline = vim.o.showtabline
    end
    no_tabline()
  elseif saved.showtabline ~= nil then
    vim.o.showtabline = saved.showtabline
    saved.showtabline = nil
  end
  if screens[vim.api.nvim_get_current_buf()] then
    vim.api.nvim_set_hl(0, "NimbleStartCursor", { blend = 100, nocombine = true })
    if saved.guicursor == nil then
      saved.guicursor = vim.o.guicursor
      vim.o.guicursor = (saved.guicursor ~= "" and saved.guicursor .. "," or "") .. "n-v:block-NimbleStartCursor"
    end
  elseif saved.guicursor ~= nil then
    vim.o.guicursor = saved.guicursor
    saved.guicursor = nil
  end
end

local function map(buf, lhs, fn)
  vim.keymap.set("n", lhs, fn, { buffer = buf, nowait = true, silent = true })
end

local function set_keys(buf)
  local s = screens[buf]
  -- Keys that are not offered do nothing here, rather than move or edit.
  for _, key in ipairs({ "f", "t", "s" }) do
    map(buf, key, "<Nop>")
  end
  for _, k in ipairs(s.keys) do
    map(buf, k.key, k.fn)
  end
  for i = 1, RECENT do
    map(buf, tostring(i), function()
      open_recent(buf, i)
    end)
  end
  for _, lhs in ipairs({ "j", "<Down>" }) do
    map(buf, lhs, function()
      M.select(buf, s.selected + 1)
    end)
  end
  for _, lhs in ipairs({ "k", "<Up>" }) do
    map(buf, lhs, function()
      M.select(buf, s.selected - 1)
    end)
  end
  map(buf, "<CR>", function()
    open_recent(buf, s.selected)
  end)
end

local function read_git(buf)
  local s = screens[buf]
  local root = vim.fs.root(s.cwd, ".git")
  if not root or vim.fn.executable("git") == 0 then
    s.git = NO_GIT
    return
  end
  pcall(vim.system, { "git", "status", "--porcelain=v1", "--branch" }, { cwd = s.cwd, text = true }, function(res)
    vim.schedule(function()
      if screens[buf] ~= s then
        return
      end
      s.git = res.code == 0 and M.parse_git(res.stdout, root) or NO_GIT
      M.render(buf)
    end)
  end)
end

-- Shows the start screen in the current window: in its empty buffer at startup, else in a new one.
function M.open(reuse)
  colours()
  local buf = reuse and vim.api.nvim_get_current_buf() or vim.api.nvim_create_buf(false, true)
  if not reuse then
    vim.api.nvim_win_set_buf(0, buf)
  end
  local bo = vim.bo[buf]
  bo.buftype, bo.bufhidden, bo.swapfile, bo.buflisted = "nofile", "wipe", false, false
  local cwd = vim.fs.normalize(vim.fn.getcwd())
  screens[buf] = { cwd = cwd, recent = recent(cwd), keys = keys(), selected = 1 }
  bo.filetype = M.filetype
  local wo = vim.wo[0][0]
  wo.number, wo.relativenumber, wo.cursorline, wo.cursorcolumn = false, false, false, false
  wo.signcolumn, wo.statuscolumn, wo.foldcolumn, wo.colorcolumn = "no", "", "0", ""
  wo.list, wo.spell, wo.wrap, wo.winbar = false, false, false, ""
  wo.fillchars = "eob: "
  set_keys(buf)
  vim.api.nvim_create_autocmd("BufWipeout", {
    buffer = buf,
    callback = function()
      screens[buf] = nil
      vim.schedule(sync)
    end,
  })
  sync()
  read_git(buf)
  M.render(buf)
  vim.api.nvim_exec_autocmds("User", { pattern = "NimbleStartReady", modeline = false })
  return buf
end

-- As alpha-nvim did: no start screen when nvim opens a file, reads a buffer or runs commands, nor
-- after a restart from the panel (its files come back).
local function skip()
  if vim.fn.argc() > 0 or vim.g.nimblevim_resuming then
    return true
  end
  local lines = vim.api.nvim_buf_get_lines(0, 0, 2, false)
  if #lines > 1 or (lines[1] or "") ~= "" or vim.bo.modified or vim.api.nvim_buf_get_name(0) ~= "" then
    return true
  end
  local cur = vim.api.nvim_get_current_buf()
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    local b = vim.api.nvim_win_get_buf(win)
    if b ~= cur and vim.bo[b].buflisted then
      return true
    end
  end
  if not vim.o.modifiable then
    return true
  end
  for _, arg in ipairs(vim.v.argv) do
    if arg == "-b" or arg == "-c" or arg == "-S" or vim.startswith(arg, "+") then
      return true
    end
  end
  return false
end

local function on_vimenter()
  -- lazy.nvim's install window closes and shows again over the start screen.
  local installing = vim.bo.filetype == "lazy"
  if installing then
    vim.cmd.close()
  end
  if not skip() then
    M.open(true)
  end
  if installing then
    vim.schedule(function()
      require("lazy").show()
    end)
  end
end

local function render_all()
  for buf in pairs(screens) do
    M.render(buf)
  end
end

local function setup()
  local group = vim.api.nvim_create_augroup("nimblevim.start", { clear = true })
  vim.api.nvim_create_user_command("NimbleStart", function()
    if not screens[vim.api.nvim_get_current_buf()] then
      M.open(false)
    end
  end, { desc = "Show the start screen" })
  vim.api.nvim_create_autocmd({ "VimResized", "WinResized" }, { group = group, callback = render_all })
  -- lazy.nvim's checker (or Health) has looked for updates: the count. The checker compares what
  -- it fetched before at once, then reads the logs (LazyLog) or fetches again (LazyCheck).
  vim.api.nvim_create_autocmd("User", { group = group, pattern = { "LazyCheck", "LazyLog" }, callback = render_all })
  -- A frame opened, moved or closed over the screen: the rows it covers go, or come back.
  vim.api.nvim_create_autocmd("User", {
    group = group,
    pattern = "NimbleFrame",
    callback = function()
      vim.schedule(render_all)
    end,
  })
  vim.api.nvim_create_autocmd({ "BufEnter", "WinEnter" }, { group = group, callback = sync })
  vim.api.nvim_create_autocmd("WinClosed", {
    group = group,
    callback = function()
      vim.schedule(sync)
    end,
  })
  -- Plugins that load later may switch the top bar on (lazy.nvim fires no OptionSet for them).
  vim.api.nvim_create_autocmd("User", {
    group = group,
    pattern = { "VeryLazy", "LazyLoad" },
    callback = function()
      vim.schedule(sync)
    end,
  })
  vim.api.nvim_create_autocmd("OptionSet", {
    group = group,
    pattern = "showtabline",
    callback = function()
      if not saved.setting then
        vim.schedule(sync)
      end
    end,
  })
  -- Switched on live: no start screen now, only :NimbleStart.
  if vim.v.vim_did_enter == 0 then
    vim.api.nvim_create_autocmd("VimEnter", { group = group, once = true, callback = on_vimenter })
  end
end

-- No plugin to install: lazy.nvim runs setup at startup, or at once when switched on live.
function M.plugins()
  return { { "nimblevim-start", virtual = true, lazy = false, config = setup } }
end

return M
