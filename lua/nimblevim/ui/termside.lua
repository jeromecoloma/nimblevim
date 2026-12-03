-- A terminal on the right of the screen (the Python REPL, the AI tools) in the sidebar look: the
-- deep background, a title row with a blank row above and below it, the left padding (the
-- separator column plus 2 cells) and a blank last row under the key row. The program in the
-- terminal draws everything else.
--
-- The title rows are a small window above the terminal and the last row one below it, so the
-- program keeps a whole terminal of its own and its last line is never under the key row.
--
--   local win = vim.api.nvim_open_win(buf, false, { split = "right", win = -1, width = side.width(74) })
--   side.dress(win, { title = "Python REPL", icon = "ui.repl", meta = "python3", meta_icon = "file.python",
--     panel = 74 })
local M = {}

-- The drawn width at 150 columns that a panel keeps at other sizes is panel / 150 of the screen.
M.columns = 150
-- Cells of padding inside the window; the separator on its left is the third.
M.pad = 2

M.winhighlight = table.concat({
  "Normal:NimbleList",
  "NormalNC:NimbleList",
  "EndOfBuffer:NimbleList",
  "FoldColumn:NimbleList",
  "SignColumn:NimbleList",
  "StatusLine:NimbleList",
  "StatusLineNC:NimbleList",
  "WinSeparator:NimbleList",
}, ",")

-- The terminal window's options. The padding is a fold column: a fixed width that the terminal's
-- size leaves out, so the program wraps its lines inside it. They are set for the window, not only
-- for its buffer, so a new terminal in the same window (a REPL restart) starts with them too, and
-- not with those of the file window it was split from.
M.wo = {
  number = false,
  relativenumber = false,
  signcolumn = "no",
  statuscolumn = "",
  foldcolumn = tostring(M.pad),
  winfixwidth = true,
  winhighlight = M.winhighlight,
  fillchars = "eob: ,fold: ,foldopen: ,foldclose: ,foldsep: ,vert: ",
}

local state = {} -- terminal win -> { header, footer, margin, spec }
local ns = vim.api.nvim_create_namespace("nimblevim.termside")
local group = vim.api.nvim_create_augroup("nimblevim.termside", { clear = true })

local function valid(win)
  return win and vim.api.nvim_win_is_valid(win)
end

local function close(w)
  if valid(w) then
    pcall(vim.api.nvim_win_close, w, true)
  end
end

-- The width of a terminal window whose panel (window and the separator on its left) is drawn
-- panel cells wide at 150 columns.
function M.width(panel, columns)
  columns = columns or vim.o.columns
  return math.max(1, math.floor(columns * panel / M.columns + 0.5) - 1)
end

-- One of the windows around the terminal: blank, deep, never the one you work in. size is the
-- height of a row above or below, the width of a margin on the right.
local function aux(win, where, size)
  local buf = vim.api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = "wipe"
  vim.bo[buf].filetype = "nimbleside"
  local right = where == "right"
  local w = vim.api.nvim_open_win(buf, false, {
    split = where,
    win = win,
    height = not right and size or nil,
    width = right and math.max(1, size) or nil,
    style = "minimal",
    focusable = false,
    noautocmd = true,
  })
  local wo = vim.wo[w]
  wo.winfixheight = true
  wo.winfixwidth = true
  wo.foldcolumn = tostring(M.pad)
  wo.winhighlight = M.winhighlight
  wo.statusline = " "
  wo.winbar = ""
  wo.fillchars = M.wo.fillchars
  vim.w[w].nimble_side = win
  return w
end

local function meta(spec)
  local value = spec.meta
  if type(value) == "function" then
    local ok, got = pcall(value)
    value = ok and got or nil
  end
  return value
end

-- Writes the title row: the title after its muted icon on the left, the meta (after its icon)
-- ending 3 cells from the right edge.
local function render(s)
  if not valid(s.header) then
    return
  end
  local icons = require("nimblevim.ui.icons")
  local buf = vim.api.nvim_win_get_buf(s.header)
  local icon = s.spec.icon and icons.chunk(s.spec.icon) or { "" }
  local title = icon[1] .. (s.spec.title or "")
  vim.bo[buf].modifiable = true
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "", title })
  vim.bo[buf].modifiable = false
  vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
  if icon[2] then
    vim.api.nvim_buf_set_extmark(buf, ns, 1, 0, { end_col = #icon[1], hl_group = icon[2] })
  end
  vim.api.nvim_buf_set_extmark(buf, ns, 1, #icon[1], { end_col = #title, hl_group = "NimbleListTitle" })
  local right = meta(s.spec)
  if right and right ~= "" then
    local chunks = { { right, "NimbleListMeta" }, { (" "):rep(M.pad + 1), "NimbleList" } }
    if s.spec.meta_icon then
      table.insert(chunks, 1, icons.chunk(s.spec.meta_icon))
    end
    vim.api.nvim_buf_set_extmark(buf, ns, 1, 0, { virt_text = chunks, virt_text_pos = "right_align" })
  end
end

-- The terminal's right margin: the separator on its right (blank, deep) and a window of margin - 1
-- cells after it. A margin of one cell is the separator alone, before a window 0 cells wide, which
-- only a moment's 'winminwidth' of 0 allows.
local function margin_width(w, cells)
  if cells > 0 then
    return vim.api.nvim_win_set_width(w, cells)
  end
  local min = vim.go.winminwidth
  vim.go.winminwidth = 0
  pcall(vim.api.nvim_win_set_width, w, 0)
  vim.go.winminwidth = min
end

local function sizes(win, s)
  -- The rows above and below span the terminal and its margin: their width is the panel's.
  if s.spec.panel then
    vim.api.nvim_win_set_width(valid(s.header) and s.header or win, M.width(s.spec.panel))
  end
  if valid(s.margin) then
    margin_width(s.margin, (s.spec.margin or 0) - 1)
  end
  if valid(s.header) then
    vim.api.nvim_win_set_height(s.header, 2)
  end
  if valid(s.footer) then
    vim.api.nvim_win_set_height(s.footer, 1)
  end
end

-- Gives the terminal window win the sidebar look and the rows around it. spec: { title, icon (a
-- role of ui/icons.lua or its name), meta (a string, or a function giving one), meta_icon, panel
-- (drawn width at 150 columns, separator included), margin (blank cells on the right, inside the
-- panel, so the program wraps its lines before the screen's edge) }. Dressing again updates the
-- title and the width.
function M.dress(win, spec)
  if not valid(win) then
    return
  end
  local s = state[win]
  if not s then
    s = {}
    state[win] = s
  end
  s.spec = spec
  for name, value in pairs(M.wo) do
    vim.api.nvim_set_option_value(name, value, { win = win })
  end
  if not valid(s.header) then
    s.header = aux(win, "above", 2)
  end
  if not valid(s.footer) then
    s.footer = aux(win, "below", 1)
  end
  -- After the rows, so they run over the margin too.
  if (spec.margin or 0) > 0 and not valid(s.margin) then
    s.margin = aux(win, "right", spec.margin - 1)
  elseif (spec.margin or 0) == 0 and valid(s.margin) then
    close(s.margin)
    s.margin = nil
  end
  sizes(win, s)
  render(s)
end

-- Redraws the title row, e.g. when the program behind the meta changed.
function M.refresh(win)
  local s = state[win]
  if s then
    render(s)
  end
end

-- Takes the rows away again (the terminal window stays).
function M.undress(win)
  local s = state[win]
  state[win] = nil
  if s then
    close(s.header)
    close(s.footer)
    close(s.margin)
  end
end

-- For tests: the windows around a dressed terminal window, or nil.
function M.parts(win)
  local s = state[win]
  if s then
    return {
      header = valid(s.header) and s.header or nil,
      footer = valid(s.footer) and s.footer or nil,
      margin = valid(s.margin) and s.margin or nil,
    }
  end
end

-- The dressed terminal windows.
function M.windows()
  return vim.tbl_filter(valid, vim.tbl_keys(state))
end

-- Neovim's own TermOpen handler takes the fold column away again.
vim.api.nvim_create_autocmd("TermOpen", {
  group = group,
  callback = function(ev)
    for win in pairs(state) do
      if valid(win) and vim.api.nvim_win_get_buf(win) == ev.buf then
        for name, value in pairs(M.wo) do
          vim.api.nvim_set_option_value(name, value, { win = win })
        end
      end
    end
  end,
})

vim.api.nvim_create_autocmd("WinClosed", {
  group = group,
  callback = function(ev)
    local win = tonumber(ev.match)
    if state[win] then
      M.undress(win)
    end
  end,
})

-- Focus that lands on a row around a terminal goes to the terminal, or on past it when it comes
-- from the terminal itself (Ctrl-w w and Ctrl-w W keep going round).
vim.api.nvim_create_autocmd("WinEnter", {
  group = group,
  nested = true,
  callback = function()
    local cur = vim.api.nvim_get_current_win()
    local term = vim.w[cur].nimble_side
    if not term then
      return
    end
    if not valid(term) then
      return close(cur)
    end
    local prev = vim.fn.win_getid(vim.fn.winnr("#"))
    if prev ~= term and vim.w[prev].nimble_side ~= term then
      vim.api.nvim_set_current_win(term)
    elseif state[term] and cur == state[term].header then
      vim.cmd.wincmd("W")
    else
      vim.cmd.wincmd("w")
    end
  end,
})

vim.api.nvim_create_autocmd("VimResized", {
  group = group,
  callback = function()
    for win, s in pairs(state) do
      if valid(win) then
        sizes(win, s)
        render(s)
      end
    end
  end,
})

-- :q in the last window with a file in it quits, as it did while these were floats: the
-- terminals and their rows go first.
vim.api.nvim_create_autocmd("QuitPre", {
  group = group,
  callback = function()
    local cur = vim.api.nvim_get_current_win()
    if state[cur] or vim.w[cur].nimble_side or vim.api.nvim_win_get_config(cur).relative ~= "" then
      return
    end
    local sides = {}
    for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
      if w ~= cur and vim.api.nvim_win_get_config(w).relative == "" then
        if state[w] then
          sides[#sides + 1] = w
        elseif not vim.w[w].nimble_side then
          return
        end
      end
    end
    for _, w in ipairs(sides) do
      M.undress(w)
      close(w)
    end
  end,
})

return M
