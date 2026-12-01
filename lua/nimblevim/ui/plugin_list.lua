-- Lists in buffers a plugin owns (the diagnostics list, the diff viewer's file panel, git
-- status): the Nimble look laid over the plugin's text with extmarks in our own namespace, so
-- the plugin can rewrite its buffer freely and the look comes back after each render.
--
--   local undo = list.window(win)                -- deep background, padding, selected-row look
--   local stop = list.attach(buf, function(d)    -- after every change of buf's lines
--     d:title(0, "Diagnostics", { { "1 error", "DiagnosticError" }, { "  all files" } })
--     d:right(3, "16:27")                        -- right-aligned, 3 cells from the edge
--     d:gap(5)                                   -- a blank row under row 5
--     d:hide(3, 0, 2)                            -- text the drawing does not show
--   end)
local M = {}

local mark = require("nimblevim.ui.mark")

-- Cells of padding at each side. The selected row's bar takes the first one on the left.
M.pad = 3
M.ns = vim.api.nvim_create_namespace("nimblevim.plugin_list")

local column = "%{%v:lua.require'nimblevim.ui.plugin_list'.column()%}"
local attached = {} -- buf -> { decorate, pending, listening, failed }
local group = vim.api.nvim_create_augroup("nimblevim.plugin_list", { clear = true })

local own_hl = {
  Normal = "NimbleList",
  NormalNC = "NimbleList",
  EndOfBuffer = "NimbleList",
  WinSeparator = "NimbleList",
  WinBar = "NimbleList",
  WinBarNC = "NimbleList",
  CursorLine = "NimbleSelectLine",
}

-- The 'statuscolumn' of list windows: the left padding, with the bar on the cursor row.
function M.column()
  if vim.v.relnum == 0 and vim.v.virtnum == 0 then
    return "%#NimbleSelectBar#" .. mark.bar .. "%#NimbleSelectLine#" .. (" "):rep(M.pad - 1)
  elseif vim.v.relnum == 0 and vim.v.virtnum > 0 then
    return "%#NimbleSelectLine#" .. (" "):rep(M.pad)
  end
  return "%#NimbleList#" .. (" "):rep(M.pad)
end

local function merge_hl(value)
  local out = vim.tbl_filter(function(item)
    return item ~= "" and own_hl[item:match("^([^:]+):")] == nil
  end, vim.split(value, ",", { plain = true }))
  for from, to in pairs(own_hl) do
    out[#out + 1] = from .. ":" .. to
  end
  table.sort(out)
  return table.concat(out, ",")
end

local function merge_fillchars(value)
  local out = vim.tbl_filter(function(item)
    local key = item:match("^([^:]+):")
    return item ~= "" and key ~= "eob" and key ~= "vert" and key ~= "horiz"
  end, vim.split(value, ",", { plain = true }))
  vim.list_extend(out, { "eob: ", "vert: ", "horiz: " })
  return table.concat(out, ",")
end

local function merge_flags(value, flags)
  for flag in flags:gmatch(".") do
    if not value:find(flag, 1, true) then
      value = value .. flag
    end
  end
  return value
end

-- Gives a plugin's list window the panel look: the deep background (also under its end of
-- buffer, separators and window bar), the left padding with the selected-row bar and colour on
-- the cursor row (ui/mark.lua's look), no number, sign or fold column, and hidden text kept
-- hidden on the cursor row. Call it after the plugin set its own window options. Returns a
-- function that puts the options back.
function M.window(win)
  win = win == 0 and vim.api.nvim_get_current_win() or win
  local wo = vim.wo[win]
  local set = {
    number = false,
    relativenumber = false,
    signcolumn = "no",
    foldcolumn = "0",
    numberwidth = 1,
    statuscolumn = column,
    cursorline = true,
    winhighlight = merge_hl(wo.winhighlight),
    fillchars = merge_fillchars(wo.fillchars),
    conceallevel = math.max(wo.conceallevel, 2),
    concealcursor = merge_flags(wo.concealcursor, "nc"),
  }
  local old = {}
  for name, value in pairs(set) do
    old[name] = wo[name]
    wo[name] = value
  end
  return function()
    if vim.api.nvim_win_is_valid(win) then
      for name, value in pairs(old) do
        vim.wo[win][name] = value
      end
    end
  end
end

local function chunks(value, hl)
  if value == nil then
    return {}
  elseif type(value) == "string" then
    return { { value, hl } }
  end
  return vim.tbl_map(function(chunk)
    return { chunk[1], chunk[2] or hl }
  end, value)
end

local function width_of(list)
  local n = 0
  for _, chunk in ipairs(list) do
    n = n + vim.api.nvim_strwidth(chunk[1])
  end
  return n
end

local function escape(text)
  return (text:gsub("%%", "%%%%"))
end

-- A 'winbar' value: title on the left, meta on the right, each a string or { {text, hl}, ... },
-- padded like the list rows. For lists whose first buffer line cannot be left blank.
function M.winbar(title, meta)
  local out = { "%#NimbleList#", (" "):rep(M.pad) }
  local function add(list)
    for _, chunk in ipairs(list) do
      out[#out + 1] = "%#" .. (chunk[2] or "NimbleList") .. "#" .. escape(chunk[1])
    end
  end
  add(chunks(title, "NimbleListTitle"))
  out[#out + 1] = "%#NimbleList#%="
  add(chunks(meta, "NimbleListMeta"))
  out[#out + 1] = "%#NimbleList#" .. (" "):rep(M.pad)
  return table.concat(out)
end

-- What decorate(d) gets: d.buf, d.win (a window showing the list, nil when none does) and
-- d.width (that window's text width, after the left padding). Rows are 0-based.
local Deco = {}
Deco.__index = Deco

-- Any extmark in the list's namespace.
function Deco:set(row, col, opts)
  return vim.api.nvim_buf_set_extmark(self.buf, M.ns, row, col, opts)
end

-- Text at the right edge of row, ending M.pad cells before it: a string (in NimbleListMeta) or
-- { {text, hl}, ... }.
function Deco:right(row, text)
  local list = chunks(text, "NimbleListMeta")
  list[#list + 1] = { (" "):rep(M.pad) }
  return self:set(row, 0, { virt_text = list, virt_text_pos = "right_align", hl_mode = "combine" })
end

-- count (default 1) blank rows under row: the gaps between groups.
function Deco:gap(row, count)
  local lines = {}
  for i = 1, count or 1 do
    lines[i] = { { "", "NimbleList" } }
  end
  return self:set(row, 0, { virt_lines = lines })
end

-- A title row under row, title on the left (NimbleListTitle) and meta at the right edge
-- (NimbleListMeta), then a blank row unless opts.blank is false. Rows above the first line only
-- show once scrolled, so give it a blank first line (trouble renders one) and pass 0.
function Deco:title(row, title, meta, opts)
  local left = chunks(title, "NimbleListTitle")
  local right = chunks(meta, "NimbleListMeta")
  local fill = self.width - width_of(left) - width_of(right) - M.pad
  if fill < 1 then
    right, fill = {}, 0
  end
  local line = vim.list_extend(vim.list_extend(left, { { (" "):rep(fill), "NimbleList" } }), right)
  local lines = { line }
  if not (opts and opts.blank == false) then
    lines[2] = { { "", "NimbleList" } }
  end
  return self:set(row, 0, { virt_lines = lines })
end

-- Hides row's text from col to end_col (bytes, end exclusive), or shows repl (one cell) there.
function Deco:hide(row, col, end_col, repl)
  return self:set(row, col, { end_col = end_col, conceal = repl or "" })
end

-- The current window when it shows buf, else one in this tab page, else any.
local function window_of(buf)
  if vim.api.nvim_get_current_buf() == buf then
    return vim.api.nvim_get_current_win()
  end
  local wins = vim.fn.win_findbuf(buf)
  local tab = vim.api.nvim_get_current_tabpage()
  for _, win in ipairs(wins) do
    if vim.api.nvim_win_get_tabpage(win) == tab then
      return win
    end
  end
  return wins[1]
end

-- Clears and runs the list's decorate(d) now.
function M.redecorate(buf)
  buf = buf == 0 and vim.api.nvim_get_current_buf() or buf
  local state = attached[buf]
  if not state or not vim.api.nvim_buf_is_loaded(buf) then
    return
  end
  vim.api.nvim_buf_clear_namespace(buf, M.ns, 0, -1)
  local win = window_of(buf)
  local width = vim.o.columns - M.pad
  if win then
    -- Before the first redraw getwininfo() counts no 'statuscolumn'; ours is M.pad wide.
    local off = vim.wo[win].statuscolumn == column and M.pad or vim.fn.getwininfo(win)[1].textoff
    width = vim.api.nvim_win_get_width(win) - off
  end
  local d = setmetatable({ buf = buf, win = win, width = width }, Deco)
  local ok, err = pcall(state.decorate, d)
  if not ok then
    vim.api.nvim_buf_clear_namespace(buf, M.ns, 0, -1)
    if not state.failed then
      state.failed = true
      vim.notify("Nimble Vim: could not decorate a list: " .. tostring(err), vim.log.levels.WARN)
    end
  end
end

-- Runs once the plugin's render is done: several changes in one go decorate once.
local function later(buf)
  local state = attached[buf]
  if not state or state.pending then
    return
  end
  state.pending = true
  vim.schedule(function()
    state.pending = false
    if attached[buf] == state then
      M.redecorate(buf)
    end
  end)
end

local function listen(buf, state)
  if state.listening or not vim.api.nvim_buf_is_loaded(buf) then
    return
  end
  state.listening = vim.api.nvim_buf_attach(buf, false, {
    on_lines = function()
      if attached[buf] ~= state then
        return true
      end
      later(buf)
    end,
    on_reload = function()
      later(buf)
    end,
    on_detach = function()
      state.listening = false
    end,
  })
end

-- Runs decorate(d) on buf now, after every change of its lines (scheduled, so after the
-- plugin's whole render), when a window shows it again and when one showing it changes size.
-- Attaching again replaces decorate. Returns a function that stops and clears it.
function M.attach(buf, decorate)
  buf = buf == 0 and vim.api.nvim_get_current_buf() or buf
  M.detach(buf)
  local state = { decorate = decorate, listening = false }
  attached[buf] = state
  listen(buf, state)
  vim.api.nvim_create_autocmd("BufWinEnter", {
    group = group,
    buffer = buf,
    callback = function()
      if attached[buf] == state then
        listen(buf, state)
        later(buf)
      end
    end,
  })
  vim.api.nvim_create_autocmd("BufWipeout", {
    group = group,
    buffer = buf,
    once = true,
    callback = function()
      if attached[buf] == state then
        attached[buf] = nil
      end
    end,
  })
  M.redecorate(buf)
  return function()
    if attached[buf] == state then
      M.detach(buf)
    end
  end
end

function M.detach(buf)
  buf = buf == 0 and vim.api.nvim_get_current_buf() or buf
  if not attached[buf] then
    return
  end
  attached[buf] = nil
  pcall(vim.api.nvim_clear_autocmds, { group = group, buffer = buf })
  if vim.api.nvim_buf_is_valid(buf) then
    vim.api.nvim_buf_clear_namespace(buf, M.ns, 0, -1)
  end
end

-- Buffers with a decorator, for tests.
function M.buffers()
  return vim.tbl_keys(attached)
end

vim.api.nvim_create_autocmd("WinResized", {
  group = group,
  callback = function()
    for _, win in ipairs(vim.v.event.windows or {}) do
      if vim.api.nvim_win_is_valid(win) then
        later(vim.api.nvim_win_get_buf(win))
      end
    end
  end,
})

return M
