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
-- While a dialog opened from the row's window has focus: above that dialog's backdrop.
M.faded_zindex = 50
M.pad = 3

local stack = {} -- { owner, spec }, the last one shown
local faded = false -- a dialog opened from the row's window has focus: the row shows behind its fade
local fades = {} -- group -> its faded copy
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
    out[1] = { text = spec.title, hl = spec.title_hl or "NimbleKeyTitle", icon = spec.icon, keep = true }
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

-- A copy of a group in the colours a dialog's backdrop (ui/frame.lua) gives it. Neovim blends that
-- backdrop over the editor's grid only, so a row under it would not show at all: while faded, the
-- row goes above the backdrop in these colours. under: the group whose colours fill in for unset ones.
local function fade(name, under)
  local key = name .. "/" .. under
  if fades[key] then
    return fades[key]
  end
  local function rgb(n)
    return n and ("#%06x"):format(n)
  end
  local function get(group)
    return vim.api.nvim_get_hl(0, { name = group, link = false })
  end
  local hl, base = get(name), rgb(get("NimbleBackdrop").bg) or rgb(get("Normal").bg) or "#000000"
  local blend = require("nimblevim.ui.frame").blend
  local function mix(c)
    local a, b = tonumber(c:sub(2), 16), tonumber(base:sub(2), 16)
    local out = 0
    for shift = 16, 0, -8 do
      local x, y = bit.band(bit.rshift(a, shift), 255), bit.band(bit.rshift(b, shift), 255)
      -- As Neovim blends: whole numbers, rounded down.
      out = out + bit.lshift(math.floor((x * blend + y * (100 - blend)) / 100), shift)
    end
    return ("#%06x"):format(out)
  end
  local fg = rgb(hl.fg) or rgb(get(under).fg) or rgb(get("Normal").fg) or base
  local bg = rgb(hl.bg) or rgb(get(under).bg) or base
  local group = ("NimbleSidebarFaded%d"):format(vim.tbl_count(fades) + 1)
  vim.api.nvim_set_hl(0, group, { fg = mix(fg), bg = mix(bg), bold = hl.bold, italic = hl.italic })
  fades[key] = group
  return group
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
  -- Faded: over the dialog's backdrop (one below the dialog), clear of the dialog itself. Only a
  -- watched row: one a dialog shows for itself (ui/input.lua keys_at = "bottom") is its own.
  local dim = faded and watched[entry.owner] ~= nil
  vim.api.nvim_win_set_config(win, { zindex = dim and M.faded_zindex or M.zindex })
  local hl = entry.spec.hl or "NimbleKeyRow"
  local row_hl = dim and fade(hl, hl) or hl
  vim.wo[win].winhighlight = ("Normal:%s,NormalFloat:%s"):format(row_hl, row_hl)
  vim.wo[win].wrap = false
  local text, hls = keyrow.line(items(entry.spec), vim.o.columns, { pad = entry.spec.pad or M.pad })
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, { text })
  vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
  for _, h in ipairs(hls) do
    local group = dim and fade(h[3], hl) or h[3]
    vim.api.nvim_buf_set_extmark(buf, ns, 0, h[1], { end_col = h[2], hl_group = group })
  end
end

-- Shows the owner's row, on top of any other. spec: { title?, title_hl?, icon?, keys, hl?, pad? }
-- where keys are key row items (ui/keyrow.lua), title_hl defaults to NimbleKeyTitle, icon is shown
-- before the title, hl, the row's own group, to NimbleKeyRow and pad, the blank cells at each end,
-- to M.pad. Showing again replaces the owner's spec and brings it to the top.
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
-- and Visual mode. Only the entry of 'guicursor' for the group hl (default NimbleCursorHidden, the
-- watched windows') is added or taken away, so each owner hides and shows it by itself.
function M.cursor(hide, hl)
  hl = hl or "NimbleCursorHidden"
  local entry = "n-v:block-" .. hl
  local parts = vim.tbl_filter(function(part)
    return part ~= entry
  end, vim.split(vim.o.guicursor, ",", { plain = true }))
  if hide then
    vim.api.nvim_set_hl(0, hl, { blend = 100, nocombine = true })
    parts[#parts + 1] = entry
  end
  local value = table.concat(parts, ",")
  if value ~= vim.o.guicursor then
    vim.o.guicursor = value
  end
end

-- The window whose row shows while win has focus: a dialog opened from a window (ui/input.lua's
-- w:nimble_over) keeps that window's row, faded behind it with the rest.
local function row_win(win)
  local over = vim.w[win].nimble_over
  return type(over) == "number" and vim.api.nvim_win_is_valid(over) and over or win
end

-- Shows or hides every watched row for the windows as they are now.
local function update()
  local cur = vim.api.nvim_get_current_win()
  local hide = false
  local was = faded
  faded = row_win(cur) ~= cur and vim.api.nvim_win_get_config(row_win(cur)).relative == ""
  -- Rows of windows that show first, then the focused window's, so that one comes out on top.
  for _, focused in ipairs({ false, true }) do
    for owner, spec in pairs(watched) do
      if (spec.when ~= "visible") == focused then
        hide = hide or (spec.hide_cursor and matches(spec, vim.api.nvim_win_get_buf(cur))) or false
        local active
        if not focused then
          active = vim.iter(vim.api.nvim_tabpage_list_wins(0)):any(function(w)
            return matches(spec, vim.api.nvim_win_get_buf(w))
          end)
        else
          active = matches(spec, vim.api.nvim_win_get_buf(row_win(cur)))
        end
        local shown = find(owner) ~= nil
        if active and not shown then
          M.show(owner, spec)
        elseif not active and shown then
          M.hide(owner)
        end
      end
    end
  end
  if faded ~= was and top() then
    draw()
  end
  M.cursor(hide)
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

vim.api.nvim_create_autocmd({ "WinEnter", "BufWinEnter", "FileType", "WinClosed", "TabEnter" }, {
  group = group,
  callback = function()
    if next(watched) then
      later()
    end
  end,
})
vim.api.nvim_create_autocmd("ColorScheme", {
  group = group,
  callback = function()
    fades = {}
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
