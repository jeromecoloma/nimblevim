-- The command line's look on top of noice.nvim (modules/ui/messages.lua):
--   - the completion list under the command line's box: a frame with the items lined up with the
--     word being completed, the selected row marked, a blank row, and "tab next    enter run" under
--     a rule joined to the border
--   - the message box at the top right: a bold title row ("Nimble Vim" with its leaf, a
--     notification's title, Error, Warning) over the message, which starts with its kind's icon
local M = {}

local icons = require("nimblevim.ui.icons")
local keyrow = require("nimblevim.ui.keyrow")
local mark = require("nimblevim.ui.mark")

-- The completion list, as a noice popupmenu backend for the command line. Insert mode's list
-- (Vim's own completion, when nvim-cmp does not have it) stays with noice's nui backend.
local MAX = 10
local KEYS = { { "<Tab>", "next" }, { "<CR>", "run" } }
local GAP = 4
local PAD = 2
-- Cells right of the longest item, so the frame is as wide as drawn.
local SLACK = 4

local pum = { win = nil, buf = nil, top = 0, joins = nil }
local pum_ns = vim.api.nvim_create_namespace("nimblevim.cmdline.pum")

local function nui()
  return require("noice.ui.popupmenu.nui")
end

local function close()
  if pum.win and vim.api.nvim_win_is_valid(pum.win) then
    pcall(vim.api.nvim_win_close, pum.win, true)
  end
  pum.win = nil
  pum.joins = require("nimblevim.ui.frame").place_joins(pum.joins, {})
end

local function label(item)
  return ((item.abbr or item.word or ""):gsub("[\n\r]+", " "))
end

-- The first byte of the command the box shows: it leaves out what the kind's title says ("lua ",
-- "help "), matched as noice matches its formats. noice's own record of the line can lag behind
-- the list.
local function shown_from(cmd)
  local line = vim.fn.getcmdtype() .. cmd
  local to, conceal = 0, false
  for _, format in pairs(require("noice.config").options.cmdline.format) do
    local patterns = type(format.pattern) == "table" and format.pattern or { format.pattern }
    for _, pattern in ipairs(patterns) do
      local _, e = line:find(pattern)
      if e and e > to then
        to, conceal = e, format.conceal
      end
    end
  end
  return conceal and math.max(1, to) or 1
end

-- Where the list goes: its outer row, col, and the rows it may take. Under the command line's box,
-- its border on the row after the box's; above the command line when there is no room under it.
local function geometry(state, inner_w, rows)
  local pos = require("noice.api").get_cmdline_position()
  local row = vim.o.lines - 1
  local col = 0
  if pos then
    row = pos.screenpos.row - 1
    col = pos.screenpos.col
  end
  local cmd = vim.fn.getcmdline()
  local typed = cmd:sub(shown_from(cmd), state.col)
  local word = col + vim.api.nvim_strwidth(typed)
  local top = row + 2
  if vim.o.lines - top - 5 >= 1 then
    rows = math.min(rows, vim.o.lines - top - 5)
  else
    top = math.max(0, row - rows - 5)
    rows = math.min(rows, row - 5)
  end
  local left = math.max(0, math.min(word - PAD - 1, vim.o.columns - inner_w - 2))
  return top, left, rows
end

local function render(state)
  local items = state.items or {}
  if #items == 0 then
    return close()
  end
  local widest = 0
  for _, item in ipairs(items) do
    widest = math.max(widest, vim.api.nvim_strwidth(label(item)))
  end
  local inner_w = math.max(PAD + widest + SLACK, keyrow.width(KEYS, { pad = PAD, gap = GAP }))
  inner_w = math.min(inner_w, vim.o.columns - 2)
  local top, left, rows = geometry(state, inner_w, math.min(#items, MAX))
  if rows < 1 then
    return close()
  end

  local sel = state.selected or -1
  if sel >= 0 then
    if sel < pum.top then
      pum.top = sel
    elseif sel >= pum.top + rows then
      pum.top = sel - rows + 1
    end
  end
  pum.top = math.max(0, math.min(pum.top, #items - rows))

  if not (pum.buf and vim.api.nvim_buf_is_valid(pum.buf)) then
    pum.buf = vim.api.nvim_create_buf(false, true)
    vim.bo[pum.buf].bufhidden = "hide"
  end
  local buf = pum.buf
  local lines = {}
  for i = 1, rows do
    lines[i] = string.rep(" ", PAD) .. label(items[pum.top + i])
  end
  local keys, hls = keyrow.line(KEYS, inner_w, { pad = PAD, gap = GAP })
  lines[#lines + 1] = ""
  lines[#lines + 1] = string.rep("─", inner_w)
  lines[#lines + 1] = keys
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.api.nvim_buf_clear_namespace(buf, pum_ns, 0, -1)
  vim.api.nvim_buf_set_extmark(buf, pum_ns, rows + 1, 0, { end_row = rows + 2, hl_group = "NimbleRule" })
  for _, h in ipairs(hls) do
    vim.api.nvim_buf_set_extmark(buf, pum_ns, rows + 2, h[1], { end_col = h[2], hl_group = h[3] })
  end
  if sel >= 0 then
    mark.set(buf, sel - pum.top)
  else
    mark.clear(buf)
  end

  local config = {
    relative = "editor",
    row = top,
    col = left,
    width = inner_w,
    height = rows + 3,
  }
  if pum.win and vim.api.nvim_win_is_valid(pum.win) then
    vim.api.nvim_win_set_config(pum.win, config)
  else
    config.style = "minimal"
    config.border = require("nimblevim.ui.frame").border
    config.focusable = false
    config.noautocmd = true
    config.zindex = 250
    pum.win = vim.api.nvim_open_win(buf, false, config)
    vim.wo[pum.win].winhighlight = "Normal:NimbleFrame,NormalFloat:NimbleFrame,FloatBorder:NimbleFrameBorder"
    vim.wo[pum.win].wrap = false
  end
  local rule = top + 1 + rows + 1
  pum.joins = require("nimblevim.ui.frame").place_joins(
    pum.joins,
    { { rule, left, "├" }, { rule, left + inner_w + 1, "┤" } },
    251
  )
  local util = require("noice.util")
  if util.is_blocking() then
    util.redraw()
  end
end

M.popupmenu = {
  setup = function() end,
  on_show = function(state)
    if state.grid ~= -1 then
      close()
      return nui().on_show(state)
    end
    nui().on_hide()
    pum.top = 0
    render(state)
  end,
  on_select = function(state)
    if state.grid ~= -1 then
      return nui().on_select(state)
    end
    render(state)
  end,
  on_hide = function()
    close()
    nui().on_hide()
  end,
}

-- For tests: the list's window and buffer while it shows.
function M.popupmenu_win()
  return pum.win and vim.api.nvim_win_is_valid(pum.win) and pum.win or nil, pum.buf
end

-- The message box's title: "Nimble Vim" for our own messages (taken off the text, with the leaf
-- as its icon), a notification's title, or Error and Warning. Returns title, hl, rest, icon.
function M.title(message)
  local text = message:content()
  if vim.startswith(text, "Nimble Vim: ") then
    return "Nimble Vim", "NimbleFrameTitle", text:sub(#"Nimble Vim: " + 1), icons.get("ui.nimble_vim")
  end
  local title = message.opts and message.opts.title
  if type(title) == "string" and title ~= "" then
    return title, "NimbleFrameTitle"
  end
  if message.level == "error" then
    return "Error", "NimbleFrameError"
  elseif message.level == "warn" then
    return "Warning", "NimbleFrameWarn"
  end
end

-- The icon a message starts with: its kind's status icon, info for any other message.
function M.kind_icon(message)
  return icons.diagnostic(message.level == "error" and "error" or message.level == "warn" and "warn" or "info")
end

local function format_message(message, _, input)
  local title, hl, rest, icon = M.title(input)
  if title then
    if icon then
      message:append(unpack(icons.chunk(icon)))
    end
    message:append(title, hl)
    message:newline()
  end
  message:append(unpack(icons.chunk(M.kind_icon(input))))
  if rest then
    message:append(rest)
  else
    message:append(input)
  end
end

-- The command line's box is 60 cells wide and widens with a long command up to two cells inside
-- each screen edge, as every window over the editor (noice's own limit lets the border touch the edges). Set on each
-- view's own options as the command line opens: noice makes its views once, and the screen may have changed size.
local BOXES = { cmdline_popup = true, cmdline_input = true }
local function fit()
  local max = math.max(20, vim.o.columns - 2 * (2 + 1 + 1))
  for view in pairs(require("noice.message.router").get_views()) do
    local size = view._view_opts and BOXES[view._view_opts.view] and view._view_opts.size
    if type(size) == "table" then
      size.max_width = max
      size.min_width = math.min(60, max)
    end
  end
end

-- Run when noice is set up (its own setup finishes later, on the event loop): noice picks the
-- popupmenu backend at the first list it shows.
function M.setup()
  vim.api.nvim_create_autocmd("CmdlineEnter", {
    group = vim.api.nvim_create_augroup("nimblevim.cmdline", { clear = true }),
    callback = function()
      pcall(fit)
    end,
  })
  require("noice.text.format.formatters").nimble_message = format_message
  local popupmenu = require("noice.ui.popupmenu")
  popupmenu.setup = function()
    popupmenu.backend = M.popupmenu
  end
end

return M
