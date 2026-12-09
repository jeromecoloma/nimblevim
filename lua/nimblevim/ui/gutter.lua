-- The line-number gutter set apart from the code: on a shade of its own (NimbleGutter), with a faint
-- rule (NimbleGutterEdge) down its right edge and the cell after it in the editor's colour
-- (NimbleGutterGap), so the shade ends at the rule. The code is where it was. The gutter
-- (config/options.lua statuscolumn) asks here for its groups and its last cells. The band of the
-- cursor line stays as it is: its cells keep CursorLineNr under them, the rule on the band.
--
-- Neovim draws no 'statuscolumn' on the rows past the end of a file, so there each file window
-- gets a float the gutter's width (its filler) drawn the same way: the shade, the rule and the gap.
-- It sits under every other float and takes no focus, keys or clicks. Fillers are opened, moved and
-- closed in update(), from vim.schedule, as in ui/band_edge.lua.
--
-- Its first 2 cells hold a problem's icon or a test's pass or fail. With the core setting
-- gutter_fit on, a window's gutter has them only while its file has such a mark somewhere (not
-- only on the rows shown, so scrolling never moves the code): without, it is 2 cells narrower.
-- Neovim makes a 'statuscolumn' wider by itself when a row needs it, never narrower, so a window's
-- width is chosen here (fit()) and its 'statuscolumn' set again, which has Neovim measure it anew.
local M = {}

M.width = 10 -- the gutter's cells, with the icon's
M.icon_cells = 2
M.fit = true -- the core setting gutter_fit, set in setup()
M.zindex = 1
-- Fillers with no screen attached too (tests). Off, a headless Neovim opens none: a float it opens
-- has it redraw the tab line, which overruns the screen when 'columns' was set with no screen.
M.without_ui = false

local group = vim.api.nvim_create_augroup("nimblevim.gutter", { clear = true })
local ns = vim.api.nvim_create_namespace("nimblevim.gutter")
local gap_ns = vim.api.nvim_create_namespace("nimblevim.gutter.gap")
local fillers = {} -- file window -> its filler's window
local bufs = {} -- gutter width -> the buffer every filler of that width shows, for the session
local tinted = {} -- group -> the same group on the gutter's shade
local drawn_at = {} -- filler -> its screen place when last drawn
local queue -- asks for an update after this tick (below)

local function shade()
  return vim.api.nvim_get_hl(0, { name = "NimbleGutter", link = false }).bg
end

-- The same group on the gutter's shade, or nil while name is not set yet (a plugin's group, such
-- as gitsigns', before the plugin sets it up). Not from inside a redraw: a group set while Neovim
-- draws the gutter can take its highlight table away under it.
local function tint(name)
  local bg = shade()
  if not bg then
    return nil
  end
  local h = vim.api.nvim_get_hl(0, { name = name, link = false })
  if next(h) == nil then
    return nil
  end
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
      local made = false
      for n in pairs(wanting) do
        made = tint(n) ~= nil or made
      end
      wanting = {}
      if made then
        vim.cmd.redraw({ bang = true })
      end
    end)
  end
  wanting[name] = true
end

-- The groups the gutter draws in, made on the shade ahead of any redraw.
local function prime()
  tinted = {}
  local icons = require("nimblevim.ui.icons")
  local names = { "LineNr", "LineNrAbove", "LineNrBelow", "NimbleGutterEdge" }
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
  vim.api.nvim_set_hl(0, "NimbleGutterGap", { link = "Normal", default = true })
  require("nimblevim.theme").add(function(p)
    return {
      NimbleGutter = { fg = p.gutter, bg = p.gutter_bg },
      NimbleGutterEdge = { fg = p.gutter_edge },
      NimbleGutterGap = { bg = p.bg },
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

-- The group to draw name in, on a row off the band: name's colours on the shade. A group not made yet
-- shows as itself for one redraw.
function M.hl(name)
  if not name then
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

-- The gutter's last 2 cells, after the change mark: the rule and a space. band: on the cursor line's
-- band, which they keep. Off it the space is in the editor's colour, not the shade.
function M.tail(band)
  if band then
    return "%#NimbleGutterEdge#▕ "
  end
  return "%#" .. M.hl("NimbleGutterEdge") .. "#▕%#NimbleGutterGap# "
end

-- A row of the gutter with no line number: a blank row of virtual text (the row under the path
-- row, ui/gap.lua) or a wrapped line's next rows. band: a wrapped row of the cursor line, which
-- keeps the band. win: the window, for its width.
function M.blank(band, win)
  local spaces = (" "):rep(M.cells(win) - 2)
  if band then
    return spaces .. M.tail(true)
  end
  return "%#" .. M.hl("LineNr") .. "#" .. spaces .. M.tail()
end

local function valid(win)
  return win ~= nil and vim.api.nvim_win_is_valid(win)
end

-- A window that draws this gutter: not a float, numbers on, the global 'statuscolumn'.
local function ours(win)
  if not valid(win) or vim.api.nvim_win_get_config(win).relative ~= "" then
    return false
  end
  local wo = vim.wo[win]
  return (wo.number or wo.relativenumber) and wo.statuscolumn == vim.go.statuscolumn
end

-- The icons the gutter draws in its first cells: vim.diagnostic's signs (config/options.lua) and
-- the test runner's (ui/tests.lua).
local SIGNS = {
  DiagnosticSignError = true,
  DiagnosticSignWarn = true,
  DiagnosticSignInfo = true,
  DiagnosticSignHint = true,
}

local marked = {} -- buf -> it has a mark for the icon cells (nil: not looked at yet)
local fitted = {} -- win -> { buf, icons }: the width its 'statuscolumn' was last measured for

-- Whether buf needs the icon cells: a mark on any line. A file of 10000 lines or more keeps them,
-- for the number in 6 cells.
local function needs(buf)
  if vim.api.nvim_buf_line_count(buf) >= 10000 then
    return true
  end
  local tests = vim.api.nvim_get_namespaces()["nimblevim.tests.signs"]
  if tests and #vim.api.nvim_buf_get_extmarks(buf, tests, 0, -1, { limit = 1 }) > 0 then
    return true
  end
  for _, m in ipairs(vim.api.nvim_buf_get_extmarks(buf, -1, 0, -1, { details = true, type = "sign" })) do
    if SIGNS[m[4].sign_hl_group] then
      return true
    end
  end
  return false
end

local function wants_icons(buf)
  if not M.fit then
    return true
  end
  if marked[buf] == nil then
    marked[buf] = needs(buf)
  end
  return marked[buf]
end

-- Whether win's gutter has the icon cells: as last fitted, or, for a window not fitted yet (drawn
-- for the first time, so measured from what it draws), as its file wants.
function M.icons(win)
  local buf = vim.api.nvim_win_get_buf(win)
  local f = fitted[win]
  if f and f.buf == buf then
    return f.icons
  end
  local icons = wants_icons(buf)
  fitted[win] = { buf = buf, icons = icons }
  return icons
end

-- The gutter's cells in win: 10, or 8 without the icon cells. A window that does not draw this
-- gutter counts 10, as before it could narrow.
function M.cells(win)
  if win and ours(win) and not M.icons(win) then
    return M.width - M.icon_cells
  end
  return M.width
end

-- Gives win the width its file wants. Its 'statuscolumn' set again (to the same value) has Neovim
-- measure the gutter anew, before the next redraw. Returns true when the width changed.
local function fit(win)
  if not ours(win) then
    return false
  end
  local buf = vim.api.nvim_win_get_buf(win)
  local icons = wants_icons(buf)
  local f = fitted[win]
  if f and f.buf == buf and f.icons == icons then
    return false
  end
  fitted[win] = { buf = buf, icons = icons }
  vim.api.nvim_set_option_value("statuscolumn", vim.wo[win].statuscolumn, { scope = "local", win = win })
  return true
end

-- After a change of width: the fillers follow, and the path row (modules/ui/breadcrumbs.lua).
local function resized()
  queue(true)
  vim.api.nvim_exec_autocmds("User", { pattern = "NimbleGutterWidth", modeline = false })
end

local stale = {} -- buf -> its marks changed, looked at after this tick
local refitting = false

-- Looks at buf's marks again after this tick (all files when buf is nil), and fits the windows
-- that show it: when diagnostics or test results change, or the setting.
function M.refresh(buf)
  stale[buf or true] = true
  if refitting then
    return
  end
  refitting = true
  vim.schedule(function()
    refitting = false
    local all, these = stale[true], stale
    stale = {}
    if all then
      marked = {}
    end
    for b in pairs(these) do
      if b ~= true then
        marked[b] = nil
      end
    end
    local changed = false
    for _, win in ipairs(vim.api.nvim_list_wins()) do
      if all or these[vim.api.nvim_win_get_buf(win)] then
        changed = fit(win) or changed
      end
    end
    if changed then
      resized()
    end
  end)
end

-- The core setting gutter_fit switched.
function M.set_fit(on)
  M.fit = on
  M.refresh()
end

-- A file window with the gutter, in the tab page shown.
local function wanted(win)
  if
    not (M.without_ui or #vim.api.nvim_list_uis() > 0)
    or not ours(win)
    or vim.api.nvim_win_get_tabpage(win) ~= vim.api.nvim_get_current_tabpage()
  then
    return false
  end
  return vim.bo[vim.api.nvim_win_get_buf(win)].buftype == ""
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
    width = math.min(M.cells(win), vim.fn.getwininfo(win)[1].textoff),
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

-- The rows a filler of a gutter width cells wide shows, as many as the screen has.
local function filler_buf(width)
  local buf = bufs[width]
  if buf and vim.api.nvim_buf_is_valid(buf) and vim.api.nvim_buf_line_count(buf) >= vim.o.lines then
    return buf
  end
  buf = buf and vim.api.nvim_buf_is_valid(buf) and buf or vim.api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = "hide"
  local lines = {}
  local row = (" "):rep(width - 2) .. "▕ "
  for i = 1, vim.o.lines do
    lines[i] = row
  end
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  -- The last cell, after the rule, in the editor's colour.
  vim.api.nvim_buf_clear_namespace(buf, gap_ns, 0, -1)
  for i = 0, #lines - 1 do
    vim.api.nvim_buf_set_extmark(buf, gap_ns, i, #row - 1, { end_col = #row, hl_group = "NimbleGutterGap" })
  end
  bufs[width] = buf
  return buf
end

local function place(win, force)
  local want = config(win)
  if not want then
    close(win)
    return
  end
  local filler = fillers[win]
  local rows = filler_buf(want.width)
  if valid(filler) then
    if force or not same(vim.api.nvim_win_get_config(filler), want) then
      vim.api.nvim_win_set_config(filler, want)
    end
    if vim.api.nvim_win_get_buf(filler) ~= rows then
      vim.api.nvim_win_set_buf(filler, rows)
    end
  else
    filler = vim.api.nvim_open_win(rows, false, vim.tbl_extend("force", want, {
      style = "minimal",
      border = "none",
      focusable = false,
      mouse = false,
      zindex = M.zindex,
      noautocmd = true,
    }))
    fillers[win] = filler
  end
  -- The rule's colour on the shade, the blanks on the shade (the last one in its own colour).
  local hl = M.hl("NimbleGutterEdge")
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
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if wanted(win) and not pcall(place, win, force) then
      close(win)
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

function M.setup()
  colours()
  prime()
  M.fit = require("nimblevim.config.options").get("gutter_fit")
  -- Marks come and go with diagnostics (shown on leaving Insert mode, when they wait for it) and
  -- test results (ui/tests.lua calls refresh()).
  vim.api.nvim_create_autocmd({ "DiagnosticChanged", "InsertLeave" }, {
    group = group,
    callback = function(args)
      M.refresh(args.buf)
    end,
  })
  -- Another file in a window: its width before it is drawn.
  vim.api.nvim_create_autocmd("BufWinEnter", {
    group = group,
    callback = function()
      if fit(vim.api.nvim_get_current_win()) then
        resized()
      end
    end,
  })
  vim.api.nvim_create_autocmd("WinClosed", {
    group = group,
    callback = function(args)
      fitted[tonumber(args.match)] = nil
    end,
  })
  vim.api.nvim_create_autocmd("BufWipeout", {
    group = group,
    callback = function(args)
      marked[args.buf] = nil
    end,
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
      if queued then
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
