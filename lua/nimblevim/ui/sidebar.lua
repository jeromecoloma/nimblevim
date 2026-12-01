-- The key row at the bottom of the screen while a sidebar or a mode is active: "File tree   enter
-- open   a add ...   ? all keys". One row float over the last screen row, so no window changes
-- size. One owner shows at a time: the latest to show; when it hides, the one before comes back.
--
--   sidebar.show("tree", { title = "File tree", keys = { { "<CR>", "open" }, ... } })
--   sidebar.hide("tree")
--   sidebar.watch("tree", { filetype = "neo-tree", title = ..., keys = ... })  -- by itself
local M = {}

local keyrow = require("nimblevim.ui.keyrow")

-- Below windows over the editor (50) and their backdrop (49).
M.zindex = 45
M.pad = 3

local stack = {} -- { owner, spec }, the last one shown
local watched = {} -- owner -> spec
local buf, win
local ns = vim.api.nvim_create_namespace("nimblevim.sidebar")
local group = vim.api.nvim_create_augroup("nimblevim.sidebar", { clear = true })

local function top()
  return stack[#stack]
end

local function find(owner)
  for i, entry in ipairs(stack) do
    if entry.owner == owner then
      return i
    end
  end
end

local function items(spec)
  local out = {}
  if spec.title then
    out[1] = { text = spec.title, hl = spec.title_hl or "NimbleKeyTitle", keep = true }
  end
  return vim.list_extend(out, spec.keys or {})
end

local function config()
  return {
    relative = "editor",
    row = math.max(0, vim.o.lines - 1),
    col = 0,
    width = math.max(1, vim.o.columns),
    height = 1,
  }
end

local function close()
  if win and vim.api.nvim_win_is_valid(win) then
    pcall(vim.api.nvim_win_close, win, true)
  end
  win = nil
end

-- Draws the row of the owner on top, or closes it when nobody is left.
local function draw()
  local entry = top()
  if not entry then
    return close()
  end
  if not (buf and vim.api.nvim_buf_is_valid(buf)) then
    buf = vim.api.nvim_create_buf(false, true)
    vim.bo[buf].bufhidden = "hide"
  end
  if win and vim.api.nvim_win_is_valid(win) then
    vim.api.nvim_win_set_config(win, config())
  else
    win = vim.api.nvim_open_win(buf, false, vim.tbl_extend("force", config(), {
      style = "minimal",
      focusable = false,
      mouse = false,
      zindex = M.zindex,
      border = "none",
      noautocmd = true,
    }))
  end
  local hl = entry.spec.hl or "NimbleKeyRow"
  vim.wo[win].winhighlight = ("Normal:%s,NormalFloat:%s"):format(hl, hl)
  vim.wo[win].wrap = false
  local text, hls = keyrow.line(items(entry.spec), vim.o.columns, { pad = entry.spec.pad or M.pad })
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, { text })
  vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
  for _, h in ipairs(hls) do
    vim.api.nvim_buf_set_extmark(buf, ns, 0, h[1], { end_col = h[2], hl_group = h[3] })
  end
end

-- Shows the owner's row, on top of any other. spec: { title?, title_hl?, keys, hl?, pad? } where
-- keys are key row items (ui/keyrow.lua), title_hl defaults to NimbleKeyTitle, hl, the row's own
-- group, to NimbleKeyRow and pad, the blank cells at each end, to M.pad. Showing again replaces the owner's spec and brings it to the top.
---@param owner string
function M.show(owner, spec)
  local i = find(owner)
  if i then
    table.remove(stack, i)
  end
  stack[#stack + 1] = { owner = owner, spec = spec or {} }
  draw()
end

-- Takes the owner's row away; the row shown before it comes back.
function M.hide(owner)
  local i = find(owner)
  if not i then
    return
  end
  table.remove(stack, i)
  draw()
end

-- The owner whose row shows, or nil.
function M.current()
  local entry = top()
  return entry and entry.owner
end

-- For tests: the row's window and its text.
function M.win()
  return win and vim.api.nvim_win_is_valid(win) and win or nil
end

function M.text()
  return M.win() and vim.api.nvim_buf_get_lines(buf, 0, 1, false)[1] or nil
end

local function matches(spec, b)
  local ft = vim.bo[b].filetype
  local fts = type(spec.filetype) == "table" and spec.filetype or { spec.filetype }
  return vim.tbl_contains(fts, ft)
end

-- The terminal cursor hidden by a cursor group with blend 100 (:help tui-cursor-shape), in Normal
-- and Visual mode. Only this entry of 'guicursor' is added or taken away.
local HIDDEN = "n-v:block-NimbleCursorHidden"

local function cursor(hide)
  local parts = vim.tbl_filter(function(part)
    return part ~= HIDDEN
  end, vim.split(vim.o.guicursor, ",", { plain = true }))
  if hide then
    vim.api.nvim_set_hl(0, "NimbleCursorHidden", { blend = 100, nocombine = true })
    parts[#parts + 1] = HIDDEN
  end
  local value = table.concat(parts, ",")
  if value ~= vim.o.guicursor then
    vim.o.guicursor = value
  end
end

-- Shows or hides every watched row for the windows as they are now.
local function update()
  local cur = vim.api.nvim_get_current_win()
  local hide = false
  for owner, spec in pairs(watched) do
    hide = hide or (spec.hide_cursor and matches(spec, vim.api.nvim_win_get_buf(cur))) or false
    local active
    if spec.when == "visible" then
      active = vim.iter(vim.api.nvim_tabpage_list_wins(0)):any(function(w)
        return matches(spec, vim.api.nvim_win_get_buf(w))
      end)
    else
      active = matches(spec, vim.api.nvim_win_get_buf(cur))
    end
    local shown = find(owner) ~= nil
    if active and not shown then
      M.show(owner, spec)
    elseif not active and shown then
      M.hide(owner)
    end
  end
  cursor(hide)
end

local scheduled = false
local function later()
  if scheduled then
    return
  end
  scheduled = true
  vim.schedule(function()
    scheduled = false
    update()
  end)
end

-- Shows the owner's row by itself: while a window of spec.filetype (a name or a list) has focus,
-- or with spec.when = "visible" while one shows in the tab page. spec as M.show() takes it, plus
-- hide_cursor = true to hide the terminal cursor while such a window has focus.
-- Returns a function that stops watching and hides the row.
function M.watch(owner, spec)
  watched[owner] = spec
  later()
  return function()
    watched[owner] = nil
    M.hide(owner)
    later()
  end
end

-- A sidebar on the right sits beside the editor's background, as drawn: the split separator to its
-- left, drawn by the window on that side, takes the editor's background, not the deep one.
local right = {} -- filetype -> true
local GAP = "WinSeparator:NimbleSideGap"

local function gaps()
  local wins = vim.tbl_filter(function(w)
    return vim.api.nvim_win_get_config(w).relative == ""
  end, vim.api.nvim_tabpage_list_wins(0))
  local edges = {}
  for _, w in ipairs(wins) do
    if right[vim.bo[vim.api.nvim_win_get_buf(w)].filetype] then
      local pos = vim.api.nvim_win_get_position(w)
      edges[#edges + 1] = { col = pos[2], top = pos[1], bottom = pos[1] + vim.api.nvim_win_get_height(w) }
    end
  end
  for _, w in ipairs(wins) do
    local pos = vim.api.nvim_win_get_position(w)
    local bottom = pos[1] + vim.api.nvim_win_get_height(w)
    local beside = vim.iter(edges):any(function(e)
      return e.col == pos[2] + vim.api.nvim_win_get_width(w) + 1 and pos[1] < e.bottom and e.top < bottom
    end)
    local parts = vim.tbl_filter(function(part)
      return part ~= "" and part ~= GAP
    end, vim.split(vim.wo[w].winhighlight, ",", { plain = true }))
    local own = vim.iter(parts):any(function(part)
      return part:match("^WinSeparator:") ~= nil
    end)
    if beside and not own then
      parts[#parts + 1] = GAP
    end
    local value = table.concat(parts, ",")
    if value ~= vim.wo[w].winhighlight then
      vim.wo[w].winhighlight = value
    end
  end
end

local gaps_scheduled = false
local function gaps_later()
  if gaps_scheduled or not next(right) then
    return
  end
  gaps_scheduled = true
  vim.schedule(function()
    gaps_scheduled = false
    gaps()
  end)
end

-- Windows of filetype are sidebars on the right: see gaps().
function M.right(filetype)
  if not next(right) then
    vim.api.nvim_set_hl(0, "NimbleSideGap", { link = "Normal", default = true })
    require("nimblevim.theme").add(function(p)
      return { NimbleSideGap = { fg = p.bg, bg = p.bg } }
    end)
  end
  right[filetype] = true
  gaps_later()
end

vim.api.nvim_create_autocmd(
  { "WinNew", "WinClosed", "WinResized", "BufWinEnter", "FileType", "TabEnter", "VimResized" },
  {
    group = group,
    callback = gaps_later,
  }
)

vim.api.nvim_create_autocmd({ "WinEnter", "BufWinEnter", "FileType", "WinClosed", "TabEnter" }, {
  group = group,
  callback = function()
    if next(watched) then
      later()
    end
  end,
})
vim.api.nvim_create_autocmd("VimResized", {
  group = group,
  callback = function()
    if top() then
      draw()
    end
  end,
})

return M
