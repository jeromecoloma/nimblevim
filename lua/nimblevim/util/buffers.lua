-- Buffer switching and closing, shared by editor.buffers and the Option-key twins in keys.mac-option.
local M = {}

-- The buffers in the tab line, in its order: listed buffers by number.
function M.list()
  return vim.tbl_filter(function(buf)
    return vim.bo[buf].buflisted
  end, vim.api.nvim_list_bufs())
end

-- Goes to the buffer shown as number n in the tab line; past the end or -1 is the last one.
function M.go_to(n)
  local bufs = M.list()
  local buf = bufs[n] or bufs[#bufs]
  if buf then
    vim.api.nvim_set_current_buf(buf)
  end
end

function M.last()
  M.go_to(-1)
end

-- The switcher: a small window at the bottom right of the editor window naming the open files
-- around the one just switched to, for a moment after [b or ]b. Its title and count sit in the top
-- edge; each row has the file's type icon, its name, its folder (lined up under the others) and a
-- dot when it is not saved.
--
--   ┌─ ▣ Buffers ───────────────── 1 of 3 ─┐
--   │▎ ▣ CartService.php  app/Services   ● │   the current file, selected
--   │  ▣ web.php          routes           │
--   │  ▣ Product.php      app/Models       │
--   └──────────────────────────────────────┘
M.switcher = {
  rows = 3, -- files shown at once
  width = 36, -- outer width, at least
  right = 3, -- cells between its right edge and the window's, as the multi-cursor panel keeps
  time = 750, -- ms it stays after the last switch
}

local icons = require("nimblevim.ui.icons")
local shown -- the frame
local timer
local registered = false

local function colours()
  if registered then
    return
  end
  registered = true
  -- Under tokyonight these take its colours. A default link comes back after every :colorscheme.
  vim.api.nvim_set_hl(0, "NimbleSwitcherDir", { link = "Comment", default = true })
  vim.api.nvim_set_hl(0, "NimbleSwitcherDirCurrent", { link = "PmenuSel", default = true })
  require("nimblevim.theme").add(function(p)
    return {
      NimbleSwitcherDir = { fg = p.muted },
      -- Not bold on the selected row: only the name is.
      NimbleSwitcherDirCurrent = { fg = p.fg_bright, bg = p.selection, nocombine = true },
    }
  end)
end

-- A buffer's folder (relative to the working folder) and name.
local function label(buf)
  local name = vim.api.nvim_buf_get_name(buf)
  if name == "" then
    return "", "[No Name]"
  end
  local path = vim.fn.fnamemodify(name, ":~:.")
  local folder = vim.fs.dirname(path)
  return (folder == "." or folder == "") and "" or folder, vim.fs.basename(path)
end

-- The top edge: "─ <icon> Buffers ───── 1 of 3 ─", as a border title over the whole edge.
local function top_edge(width, count)
  local icon = icons.chunk("ui.buffers")
  local left = { { "─ ", "NimbleFrameBorder" }, icon, { "Buffers", "NimbleFrameTitle" }, { " " } }
  local right = { { " " }, { count, "NimbleFrameCount" }, { " ─", "NimbleFrameBorder" } }
  local used = 0
  for _, c in ipairs(vim.list_extend(vim.list_extend({}, left), right)) do
    used = used + vim.api.nvim_strwidth(c[1])
  end
  local edge = vim.list_extend(left, { { ("─"):rep(math.max(0, width - 2 - used)), "NimbleFrameBorder" } })
  return vim.list_extend(edge, right)
end

function M.hide()
  if timer then
    timer:stop()
  end
  if shown and shown:valid() then
    shown:close()
  end
  shown = nil
end

-- Shows the switcher over the editor window win (default: the current one) with its buffer
-- selected. It goes after M.switcher.time ms; showing it again starts the time over.
function M.show(win)
  M.hide()
  win = win or vim.api.nvim_get_current_win()
  local bufs = M.list()
  local index
  for i, buf in ipairs(bufs) do
    if buf == vim.api.nvim_win_get_buf(win) then
      index = i
    end
  end
  if not index or vim.api.nvim_win_get_config(win).relative ~= "" then
    return
  end
  colours()
  local frame = require("nimblevim.ui.frame")
  local s = M.switcher
  -- The page of files that holds the current one, kept full at the end of the list.
  local count = math.min(#bufs, s.rows)
  local first = math.floor((index - 1) / s.rows) * s.rows + 1
  first = math.max(1, math.min(first, #bufs - count + 1))

  -- Up to half the window wide; a folder too long for that loses its start. Each row keeps room
  -- for its icon, the names take the widest one's cells so the folders line up, and when a file
  -- shown is not saved, every row keeps room at the right for its dot.
  local most = math.min(math.max(s.width, math.floor(vim.api.nvim_win_get_width(win) / 2)), vim.o.columns)
  local room = most - 2 - 2 * frame.pad
  local dot = icons.chunk("mark.modified")
  local names, dots = 0, 0
  for i = first, first + count - 1 do
    local _, name = label(bufs[i])
    names = math.max(names, vim.api.nvim_strwidth(name))
    if vim.bo[bufs[i]].modified then
      dots = 3
    end
  end
  local rows, need = {}, 0
  for i = first, first + count - 1 do
    local folder, name = label(bufs[i])
    local fits = math.max(0, room - 2 - names - 2 - dots)
    if vim.api.nvim_strwidth(folder) > fits then
      folder = fits > 1 and "…" .. vim.fn.strcharpart(folder, vim.fn.strchars(folder) - fits + 1) or ""
    end
    local row = {
      icons.chunk(icons.file(name)),
      { name },
      { folder ~= "" and (" "):rep(names - vim.api.nvim_strwidth(name) + 2) or "" },
      { folder, i == index and "NimbleSwitcherDirCurrent" or "NimbleSwitcherDir" },
    }
    local width = 0
    for _, c in ipairs(row) do
      width = width + vim.api.nvim_strwidth(c[1])
    end
    rows[#rows + 1] = { row = row, width = width, modified = vim.bo[bufs[i]].modified }
    need = math.max(need, width + dots)
  end
  local width = math.max(s.width, math.min(need + 2 + 2 * frame.pad, most))
  local inner = width - 2 - 2 * frame.pad
  local body = {}
  for _, r in ipairs(rows) do
    if r.modified then
      vim.list_extend(r.row, { { (" "):rep(math.max(1, inner - r.width - 1)) }, { dot[1]:sub(1, -2), dot[2] } })
    end
    body[#body + 1] = r.row
  end
  local selected = index - first + 1

  -- At the window's right, s.right cells in (past the scrollbar); its last row stays free under
  -- the frame.
  local info = vim.fn.getwininfo(win)[1]
  local last = info.winrow - 1 + info.winbar + info.height - 1
  local left = math.max(info.wincol - 1, info.wincol - 1 + info.width - width - s.right)
  shown = frame.open({
    width = width,
    body = body,
    body_height = count,
    at = { top = math.max(0, last - count - 2), left = left },
    margin = 0,
    backdrop = false,
    focusable = false,
    filetype = "nimbleswitcher",
  })
  vim.api.nvim_win_set_config(shown.win, {
    title = top_edge(width, ("%d of %d"):format(index, #bufs)),
    title_pos = "left",
  })
  require("nimblevim.ui.mark").set(shown.buf, shown.layout.body.row - shown.layout.inner.row + selected - 1)

  timer = timer or vim.uv.new_timer()
  timer:start(s.time, 0, vim.schedule_wrap(M.hide))
end

-- The switcher's frame while it shows (tests).
function M.switcher_frame()
  return shown and shown:valid() and shown or nil
end

-- Goes count files on in the tab line's order (back when negative), wrapping, and shows the switcher.
local function cycle(count)
  local bufs = M.list()
  if #bufs == 0 then
    return
  end
  local cur, index = vim.api.nvim_get_current_buf(), nil
  for i, buf in ipairs(bufs) do
    if buf == cur then
      index = i
    end
  end
  index = index or (count > 0 and 0 or 1)
  local target = bufs[(index - 1 + count) % #bufs + 1]
  if target ~= cur then
    vim.api.nvim_set_current_buf(target)
  end
  M.show()
end

function M.prev()
  cycle(-1)
end

function M.next()
  cycle(1)
end

-- Closes the buffer and keeps its windows open.
function M.close(buf)
  require("mini.bufremove").delete(buf or 0)
end

function M.close_all()
  for _, buf in ipairs(M.list()) do
    M.close(buf)
  end
end

return M
