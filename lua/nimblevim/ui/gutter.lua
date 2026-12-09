-- The line-number gutter set apart from the code, in one of two looks on trial (:NimbleGutter):
--   tint  the gutter on a shade of its own (NimbleGutter), down the whole window
--   line  a thin rule (NimbleGutterEdge) down the gutter's right edge, the code where it was
--   off   neither
-- The gutter (config/options.lua statuscolumn) asks here for its groups and its last cells. The
-- band of the cursor line stays as it is in both: its cells keep CursorLineNr under them.
--
-- Neovim draws no 'statuscolumn' on the rows past the end of a file, so there each file window
-- gets a float the gutter's width (its filler) drawn the same way: blank on the tint, or the rule.
-- It sits under every other float and takes no focus, keys or clicks. Fillers are opened, moved and
-- closed in update(), from vim.schedule, as in ui/band_edge.lua.
local M = {}

M.looks = { "tint", "line", "off" }
M.look = "tint"
M.width = 10 -- the gutter's cells
M.zindex = 1
-- Fillers with no screen attached too (tests). Off, a headless Neovim opens none: a float it opens
-- has it redraw the tab line, which overruns the screen when 'columns' was set with no screen.
M.without_ui = false

local group = vim.api.nvim_create_augroup("nimblevim.gutter", { clear = true })
local ns = vim.api.nvim_create_namespace("nimblevim.gutter")
local fillers = {} -- file window -> its filler's window
local bufs = {} -- look -> the buffer every filler of that look shows
local tinted = {} -- group -> the same group on the gutter's shade
local drawn_at = {} -- filler -> its screen place when last drawn
local queue -- asks for an update after this tick (below)

local function shade()
  return vim.api.nvim_get_hl(0, { name = "NimbleGutter", link = false }).bg
end

-- The same group on the gutter's shade. Not from inside a redraw: a group set while Neovim draws
-- the gutter can take its highlight table away under it.
local function tint(name)
  local bg = shade()
  if not bg then
    return nil
  end
  local h = vim.api.nvim_get_hl(0, { name = name, link = false })
  local own = "NimbleGutter_" .. name
  vim.api.nvim_set_hl(0, own, { fg = h.fg, bg = bg, bold = h.bold, italic = h.italic })
  tinted[name] = own
  return own
end

-- Groups not made yet, made after the redraw that asked for them.
local wanting = {}
local function want(name)
  if next(wanting) == nil then
    vim.schedule(function()
      for n in pairs(wanting) do
        tint(n)
      end
      wanting = {}
      vim.cmd.redraw({ bang = true })
    end)
  end
  wanting[name] = true
end

-- The groups the gutter draws in, made on the shade ahead of any redraw.
local function prime()
  tinted = {}
  local icons = require("nimblevim.ui.icons")
  local names = { "LineNr", "LineNrAbove", "LineNrBelow" }
  for sev = 1, 4 do
    names[#names + 1] = icons.diagnostic(sev).hl
  end
  names[#names + 1] = icons.get("diagnostic.ok").hl -- a test that passed
  for _, kind in ipairs({ "Add", "Change", "Delete", "Topdelete", "Changedelete", "Untracked" }) do
    names[#names + 1] = "GitSigns" .. kind
    names[#names + 1] = "GitSignsStaged" .. kind
  end
  for _, name in ipairs(names) do
    tint(name)
  end
end

local registered = false
local function colours()
  if registered then
    return
  end
  registered = true
  -- Under tokyonight: no shade of its own, and the rule in its line colour.
  vim.api.nvim_set_hl(0, "NimbleGutter", { link = "LineNr", default = true })
  vim.api.nvim_set_hl(0, "NimbleGutterEdge", { link = "NonText", default = true })
  require("nimblevim.theme").add(function(p)
    return {
      NimbleGutter = { fg = p.gutter, bg = p.gutter_bg },
      NimbleGutterEdge = { fg = p.rule },
    }
  end)
  vim.api.nvim_create_autocmd("ColorScheme", {
    group = group,
    callback = function()
      prime()
      queue(true)
    end,
  })
end

-- The group to draw name in, on a row off the band: with the tint, name's colours on the shade. A
-- group not made yet shows as itself for one redraw.
function M.hl(name)
  if M.look ~= "tint" or not name then
    return name
  end
  local hit = tinted[name]
  if hit then
    return hit
  end
  if shade() then
    want(name)
  end
  return name
end

-- The gutter's last 2 cells, after the change mark.
function M.tail()
  if M.look == "line" then
    return "%#NimbleGutterEdge#│ "
  end
  return "  "
end

-- A row of the gutter with no line number: a blank row of virtual text (the row under the path
-- row, ui/gap.lua) or a wrapped line's next rows. band: a wrapped row of the cursor line, which
-- keeps the band.
function M.blank(band)
  if M.look == "tint" and not band then
    return "%#" .. M.hl("LineNr") .. "#" .. (" "):rep(M.width)
  elseif M.look == "line" then
    return (" "):rep(M.width - 2) .. M.tail()
  end
  return ""
end

local function valid(win)
  return win ~= nil and vim.api.nvim_win_is_valid(win)
end

-- A file window with the gutter, in the tab page shown.
local function wanted(win)
  if
    M.look == "off"
    or not (M.without_ui or #vim.api.nvim_list_uis() > 0)
    or not valid(win)
    or vim.api.nvim_win_get_tabpage(win) ~= vim.api.nvim_get_current_tabpage()
    or vim.api.nvim_win_get_config(win).relative ~= ""
  then
    return false
  end
  local wo = vim.wo[win]
  return vim.bo[vim.api.nvim_win_get_buf(win)].buftype == ""
    and (wo.number or wo.relativenumber)
    and wo.statuscolumn == vim.go.statuscolumn
end

-- Rows of the window under the end of its file, from its first text row: { row, height }, or nil
-- when the last line is not shown or fills the window.
local function past_end(win)
  local info = vim.fn.getwininfo(win)[1]
  local last = vim.api.nvim_buf_line_count(vim.api.nvim_win_get_buf(win))
  if info.botline < last then
    return nil
  end
  local top = info.topline - 1
  local view = vim.api.nvim_win_call(win, vim.fn.winsaveview)
  -- Lines from the top one to the last, with the virtual rows above the top one that show (topfill).
  local used = vim.api.nvim_win_text_height(win, { start_row = top, end_row = last - 1 }).all
  local above = used - vim.api.nvim_win_text_height(win, { start_row = top, start_vcol = 0, end_row = last - 1 }).all
  used = used - above + view.topfill
  if used >= info.height then
    return nil
  end
  return { row = used, height = info.height - used }
end

local function config(win)
  local rows = past_end(win)
  return rows and {
    relative = "win",
    win = win,
    row = rows.row,
    col = 0,
    width = math.min(M.width, vim.fn.getwininfo(win)[1].textoff),
    height = rows.height,
  }
end

local function same(a, b)
  return a.win == b.win and a.row == b.row and a.col == b.col and a.width == b.width and a.height == b.height
end

local function close(win)
  local filler = fillers[win]
  fillers[win] = nil
  if filler then
    drawn_at[filler] = nil
  end
  if valid(filler) then
    pcall(vim.cmd, ("noautocmd call nvim_win_close(%d, v:true)"):format(filler))
  end
end

-- The rows a filler of the look shows, as many as the screen has.
local function look_buf()
  local buf = bufs[M.look]
  if buf and vim.api.nvim_buf_is_valid(buf) and vim.api.nvim_buf_line_count(buf) >= vim.o.lines then
    return buf
  end
  buf = buf and vim.api.nvim_buf_is_valid(buf) and buf or vim.api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = "hide"
  local row = M.look == "line" and (" "):rep(M.width - 2) .. "│ " or (" "):rep(M.width)
  local lines = {}
  for i = 1, vim.o.lines do
    lines[i] = row
  end
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  bufs[M.look] = buf
  return buf
end

local function place(win, force)
  local want = config(win)
  if not want then
    close(win)
    return
  end
  local filler = fillers[win]
  local buf = look_buf()
  if valid(filler) then
    if force or not same(vim.api.nvim_win_get_config(filler), want) then
      vim.api.nvim_win_set_config(filler, want)
    end
    if vim.api.nvim_win_get_buf(filler) ~= buf then
      vim.api.nvim_win_set_buf(filler, buf)
    end
  else
    filler = vim.api.nvim_open_win(buf, false, vim.tbl_extend("force", want, {
      style = "minimal",
      border = "none",
      focusable = false,
      mouse = false,
      zindex = M.zindex,
      noautocmd = true,
    }))
    fillers[win] = filler
  end
  local hl = M.look == "line" and "NimbleGutterEdge" or M.hl("LineNr")
  local whl = ("Normal:%s,NormalFloat:%s"):format(hl, hl)
  if vim.wo[filler].winhighlight ~= whl then
    vim.wo[filler].winhighlight = whl
  end
end

function M.update(force)
  for win in pairs(fillers) do
    if not wanted(win) then
      close(win)
    end
  end
  if M.look ~= "off" then
    for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
      if wanted(win) and not pcall(place, win, force) then
        close(win)
      end
    end
  end
end

local queued, forced = false, false
function queue(force)
  forced = forced or force == true
  if not queued then
    queued = true
    vim.schedule(function()
      local f = forced
      queued, forced = false, false
      M.update(f)
    end)
  end
end

-- For tests: the filler of a file window, or nil.
function M.filler(win)
  return valid(fillers[win]) and fillers[win] or nil
end

-- Shows the gutter in look ("tint", "line" or "off").
function M.set(look)
  assert(vim.tbl_contains(M.looks, look), "unknown gutter look: " .. tostring(look))
  M.look = look
  M.update(true)
  vim.cmd.redraw({ bang = true })
end

function M.setup()
  colours()
  prime()
  -- For the trial only, until a look is chosen.
  vim.api.nvim_create_user_command("NimbleGutter", function(cmd)
    M.set(cmd.args)
  end, {
    nargs = 1,
    complete = function()
      return M.looks
    end,
    desc = "Gutter look on trial: tint, line or off",
  })
  vim.api.nvim_create_autocmd({ "VimResized", "WinNew", "WinClosed", "WinResized", "TabEnter" }, {
    group = group,
    callback = function()
      queue(true)
    end,
  })
  vim.api.nvim_create_autocmd({ "WinEnter", "WinScrolled", "BufWinEnter", "TextChanged", "TextChangedI" }, {
    group = group,
    callback = function()
      queue()
    end,
  })
  -- A filler no longer where the end of its file is (a fold closed or opened, a line added in
  -- another window of the file, the numbers switched off): read during the redraw, updated after.
  vim.api.nvim_set_decoration_provider(ns, {
    on_win = function(_, win)
      if queued or M.look == "off" then
        return false
      end
      local filler = fillers[win]
      -- A filler placed while its window's place on the screen was not settled (at startup) is
      -- moved once the screen is drawn, with no redraw of its own: drawn again where it is now
      -- (as ui/scroll_marks.lua does for the scrollbar).
      if valid(filler) then
        local pos = table.concat(vim.api.nvim_win_get_position(filler), ",")
        if drawn_at[filler] ~= pos then
          drawn_at[filler] = pos
          pcall(vim.api.nvim__redraw, { win = filler, valid = false, flush = false })
        end
      end
      local wants = wanted(win)
      if filler and not wants then
        queue()
      elseif wants then
        local ok, cfg = pcall(config, win)
        local moved = valid(filler) and not (cfg and same(vim.api.nvim_win_get_config(filler), cfg))
        if ok and (moved or cfg and not filler) then
          queue()
        end
      end
      return false
    end,
  })
  queue()
end

return M
