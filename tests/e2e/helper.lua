-- Loaded by tests/e2e/run.sh inside a real Nimble Vim. Tests use it as require("e2e.helper").
local M = {}

M.root = vim.env.NIMBLE_E2E_ROOT
M.repo = vim.env.NIMBLEVIM_DEV
M.test = vim.env.NIMBLE_E2E_TEST
M.name = M.test and vim.fn.fnamemodify(M.test, ":t:r") or "e2e"

local finished = false

local function out(line)
  local f = vim.env.NIMBLE_E2E_OUT and io.open(vim.env.NIMBLE_E2E_OUT, "a")
  if f then
    f:write(line .. "\n")
    f:close()
  else
    io.stdout:write(line .. "\n")
  end
end

function M.fail(name, detail)
  if finished then
    return
  end
  finished = true
  out("FAIL " .. name .. (detail ~= nil and (": " .. tostring(detail)) or ""))
  vim.cmd("cquit 1")
end

function M.check(name, ok, detail)
  if not ok then
    return M.fail(name, detail)
  end
  out("ok   " .. name)
end

function M.done()
  if finished then
    return
  end
  finished = true
  out("PASS " .. M.name)
  vim.cmd("qall!")
end

-- Waits up to ms for predicate() to be true, running the event loop meanwhile.
function M.wait(ms, predicate, interval)
  return vim.wait(ms, function()
    local ok, res = pcall(predicate)
    return ok and res and true or false
  end, interval or 50)
end

function M.edit(path)
  vim.cmd.edit(vim.fn.fnameescape(path))
  return vim.api.nvim_get_current_buf()
end

-- Feeds keys as typed, with mappings, and runs them now.
function M.keys(str)
  vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes(str, true, false, true), "x", false)
end

-- Plugins lazy.nvim knows of that are not installed yet, or still have a task running.
function M.lazy_pending()
  local pending = {}
  for name, plugin in pairs(require("lazy.core.config").plugins) do
    local running = vim.iter(plugin._.tasks or {}):any(function(task)
      return task:running()
    end)
    if running or not plugin._.installed then
      pending[#pending + 1] = name
    end
  end
  table.sort(pending)
  return pending
end

-- Waits until lazy.nvim has no plugin left to install or build. Returns ok, pending names.
function M.wait_lazy(ms)
  local ok = M.wait(ms or 120000, function()
    return #M.lazy_pending() == 0
  end, 100)
  return ok, table.concat(M.lazy_pending(), ", ")
end

function M.mason_installed(name)
  local ok, registry = pcall(require, "mason-registry")
  if not ok then
    return false
  end
  local found, pkg = pcall(registry.get_package, name)
  return found and pkg:is_installed() and not pkg:is_installing()
end

-- Waits until Mason has finished installing the package `name`.
function M.wait_mason(name, ms)
  return M.wait(ms or 240000, function()
    return M.mason_installed(name)
  end, 200)
end

-- At run time, after the plugins have loaded: the Nimble keys a plugin has replaced, and the plugin
-- keys that start with a Nimble key, which would make it wait. Two lists of "mode lhs: desc" lines.
function M.key_conflicts()
  local registry = require("nimblevim.keys")
  local function norm(lhs)
    return vim.keycode((lhs:gsub("<[Ll][Ee][Aa][Dd][Ee][Rr]>", vim.g.mapleader)))
  end
  local ours, replaced, longer = {}, {}, {}
  for _, k in ipairs(registry.list()) do
    if k.set then
      ours[k.mode .. norm(k.lhs)] = true
    end
  end
  for _, k in ipairs(registry.list()) do
    if k.set then
      local m = vim.fn.maparg(k.lhs, k.mode, false, true)
      if m.desc ~= k.desc then
        replaced[#replaced + 1] = ("%s %s: %s"):format(k.mode, k.lhs, m.desc or m.rhs or "unmapped")
      end
      local key = norm(k.lhs)
      for _, map in ipairs(vim.api.nvim_get_keymap(k.mode)) do
        local other = norm(map.lhs)
        if #other > #key and other:sub(1, #key) == key and not ours[k.mode .. other] then
          longer[#longer + 1] = ("%s %s: %s"):format(k.mode, map.lhs, map.desc or map.rhs or "")
        end
      end
    end
  end
  return replaced, longer
end

-- A group's colour, "#rrggbb", links followed. attr: "fg" (default), "bg" or "sp".
function M.hex(group, attr)
  local v = vim.api.nvim_get_hl(0, { name = group, link = false })[attr or "fg"]
  return v and ("#%06x"):format(v) or nil
end

-- A status-line style string as drawn: { text, at = function(col, all) -> group }, col a 0-based cell.
local function evaluated(str, opts)
  if not str or str == "" then
    return { text = "", at = function() end }
  end
  opts.highlights = true
  local ok, res = pcall(vim.api.nvim_eval_statusline, str, opts)
  if not ok then
    return { text = "", error = res, at = function() end }
  end
  local text, hls = res.str, res.highlights or {}
  return {
    text = text,
    width = res.width,
    -- The group of the cell at col; with all, every group under it, lowest first.
    at = function(col, all)
      -- The byte of the cell: walk the characters by display width.
      local cells, byte = 0, #text
      for i, ch in ipairs(vim.fn.split(text, "\\zs")) do
        local w = vim.api.nvim_strwidth(ch)
        if cells + w > col then
          byte = vim.fn.byteidx(text, i - 1)
          break
        end
        cells = cells + w
      end
      local group, groups
      for _, h in ipairs(hls) do
        if h.start <= byte then
          group, groups = h.group, h.groups
        end
      end
      if all then
        return groups or { group }
      end
      return group
    end,
  }
end

-- The top bar (tabline) as drawn: { text, at(col) -> group }.
function M.bar()
  return evaluated(vim.o.tabline, { use_tabline = true, maxwidth = vim.o.columns })
end

-- A window's bar (winbar) as drawn, for the current window when win is nil.
function M.winbar(win)
  win = win or vim.api.nvim_get_current_win()
  return evaluated(vim.wo[win].winbar, { winid = win, use_winbar = true, maxwidth = vim.api.nvim_win_get_width(win) })
end

-- The gutter (statuscolumn) of line lnum in win as drawn: { text, at(col) -> group }.
function M.gutter(lnum, win)
  win = win or vim.api.nvim_get_current_win()
  return evaluated(vim.wo[win].statuscolumn, { winid = win, use_statuscol_lnum = lnum })
end

-- Maps a group through a window's 'winhighlight'.
local function mapped(win, group)
  for item in vim.gsplit(vim.wo[win].winhighlight, ",", { plain = true }) do
    local from, to = item:match("^(.-):(.*)$")
    if from == group then
      return to
    end
  end
  return group
end

-- The groups under a window's text, lowest first. A float takes NormalFloat, unless its
-- 'winhighlight' maps Normal and not NormalFloat: then the mapped Normal alone, as Neovim draws it.
local function base(win)
  local normal = mapped(win, "Normal")
  if vim.api.nvim_win_get_config(win).relative == "" then
    return { normal }
  end
  local float = mapped(win, "NormalFloat")
  if normal ~= "Normal" and float == "NormalFloat" then
    return { normal }
  end
  return { normal, float }
end

-- Combines groups, lowest first: a later one's fg, bg and bold win where it sets them.
local function combine(groups)
  local out = {}
  for _, g in ipairs(groups) do
    local h = vim.api.nvim_get_hl(0, { name = g, link = false })
    out.fg = h.fg or out.fg
    out.bg = h.bg or out.bg
    if h.bold ~= nil then
      out.bold = h.bold
    end
  end
  return {
    fg = out.fg and ("#%06x"):format(out.fg),
    bg = out.bg and ("#%06x"):format(out.bg),
    bold = out.bold or false,
    groups = groups,
  }
end

-- The cell at buffer line lnum (1-based), display column vcol (0-based) of win: { char, fg, bg,
-- bold, groups }. It reads the window's Normal, the cursor line, syntax, tree-sitter, semantic
-- tokens and extmark highlights (overlay virtual text included), not conceal or inline text.
function M.text_cell(win, lnum, vcol)
  local buf = vim.api.nvim_win_get_buf(win)
  local line = vim.api.nvim_buf_get_lines(buf, lnum - 1, lnum, false)[1] or ""
  local groups = base(win)
  if vim.wo[win].cursorline and vim.api.nvim_win_get_cursor(win)[1] == lnum then
    groups[#groups + 1] = mapped(win, "CursorLine")
  end
  local byte = vim.fn.virtcol2col(win, lnum, vcol + 1) - 1
  local past = byte < 0 or vim.fn.strdisplaywidth(line) <= vcol
  local char = past and " " or vim.fn.strcharpart(line:sub(byte + 1), 0, 1)
  local layers = {}
  local info = vim.inspect_pos(buf, lnum - 1, math.max(0, past and #line or byte), {
    syntax = not past,
    treesitter = not past,
    semantic_tokens = not past,
    extmarks = true,
  })
  for _, s in ipairs(info.syntax or {}) do
    layers[#layers + 1] = { 0, s.hl_group }
  end
  for _, s in ipairs(info.treesitter or {}) do
    layers[#layers + 1] = { 100, s.hl_group }
  end
  for _, s in ipairs(info.semantic_tokens or {}) do
    layers[#layers + 1] = { s.opts.priority or 125, s.opts.hl_group }
  end
  for _, m in ipairs(info.extmarks or {}) do
    local o = m.opts
    local prio = o.priority or 4096
    if o.line_hl_group then
      layers[#layers + 1] = { prio, o.line_hl_group }
    end
    if o.hl_group and not past then
      layers[#layers + 1] = { prio, o.hl_group }
    end
  end
  -- Overlay virtual text on this cell.
  for _, m in ipairs(vim.api.nvim_buf_get_extmarks(buf, -1, { lnum - 1, 0 }, { lnum - 1, -1 }, { details = true })) do
    local d = m[4]
    if d.virt_text and (d.virt_text_pos == "overlay" or d.virt_text_win_col) then
      local start = d.virt_text_win_col or vim.fn.strdisplaywidth(line:sub(1, m[3]))
      local at = start
      for _, chunk in ipairs(d.virt_text) do
        local w = vim.api.nvim_strwidth(chunk[1])
        if vcol >= at and vcol < at + w then
          char = vim.fn.strcharpart(chunk[1], vcol - at, 1)
          layers[#layers + 1] = { (d.priority or 4096) + 0.5, chunk[2] }
        end
        at = at + w
      end
    end
  end
  table.sort(layers, function(a, b)
    return a[1] < b[1]
  end)
  for _, l in ipairs(layers) do
    if type(l[2]) == "string" then
      groups[#groups + 1] = mapped(win, l[2])
    end
  end
  local out = combine(groups)
  out.char = char
  return out
end

-- The screen cell at row, col (0-based) as drawn: { char, fg, bg, bold, groups, win }. Floats are
-- looked at first, highest first; then the top bar, window bars, gutters and text of the windows.
-- Text rows are counted from the window's first line shown, under the empty row above it (filler,
-- see ui/gap.lua), without wrapping, folds or other virtual lines.
function M.cell(row, col)
  local wins = vim.api.nvim_tabpage_list_wins(0)
  local floats, plain = {}, {}
  for _, w in ipairs(wins) do
    local c = vim.api.nvim_win_get_config(w)
    if c.relative ~= "" then
      if not c.hide then
        floats[#floats + 1] = { w, c }
      end
    else
      plain[#plain + 1] = w
    end
  end
  table.sort(floats, function(a, b)
    return (a[2].zindex or 50) > (b[2].zindex or 50)
  end)
  local sizes = require("nimblevim.ui.frame").border_sizes
  for _, f in ipairs(floats) do
    local w, c = f[1], f[2]
    local pos = vim.api.nvim_win_get_position(w)
    local b = sizes(c.border and (#c.border > 0 and c.border or "none") or "none")
    local h, wd = vim.api.nvim_win_get_height(w), vim.api.nvim_win_get_width(w)
    local r, k = row - pos[1], col - pos[2]
    if r >= 0 and k >= 0 and r < h + b.top + b.bottom and k < wd + b.left + b.right then
      local tr, tc = r - b.top, k - b.left
      if tr < 0 or tc < 0 or tr >= h or tc >= wd then
        local chars = c.border or {}
        local i = tr < 0 and (tc < 0 and 1 or tc >= wd and 3 or 2)
          or tr >= h and (tc < 0 and 7 or tc >= wd and 5 or 6)
          or (tc < 0 and 8 or 4)
        local ch = chars[(i - 1) % math.max(1, #chars) + 1]
        local own = type(ch) == "table" and ch[2]
        local groups = base(w)
        groups[#groups + 1] = own or mapped(w, "FloatBorder")
        local out = combine(groups)
        out.char, out.win = type(ch) == "table" and ch[1] or ch, w
        return out
      end
      local info = vim.fn.getwininfo(w)[1]
      local out = M.text_cell(w, info.topline + tr, tc + info.leftcol)
      out.win = w
      return out
    end
  end
  if row == 0 and vim.o.showtabline > 0 and vim.o.tabline ~= "" then
    local bar = M.bar()
    local g = bar.at(col)
    local out = combine({ "TabLineFill", g })
    out.char = vim.fn.strcharpart(bar.text, col, 1)
    return out
  end
  for _, w in ipairs(plain) do
    local info = vim.fn.getwininfo(w)[1]
    local top, left = info.winrow - 1, info.wincol - 1
    if row >= top and row < top + info.winbar + info.height and col >= left and col < left + info.width then
      local r, k = row - top, col - left
      if r < info.winbar then
        local bar = M.winbar(w)
        local out = combine({ "WinBar", bar.at(k) })
        out.char, out.win = vim.fn.strcharpart(bar.text, k, 1), w
        return out
      end
      local fill = vim.api.nvim_win_call(w, vim.fn.winsaveview).topfill
      if r < info.winbar + fill then
        local out = combine({ mapped(w, "Normal") })
        out.char, out.win = " ", w
        return out
      end
      local lnum = info.topline + r - info.winbar - fill
      if k < info.textoff then
        local g = M.gutter(lnum, w)
        -- A group in the gutter goes over the line number's own (LineNr, CursorLineNr), as drawn.
        local out = combine({ mapped(w, "Normal"), unpack(g.at(k, true) or {}) })
        out.char, out.win = vim.fn.strcharpart(g.text, k, 1), w
        return out
      end
      local out = M.text_cell(w, lnum, k - info.textoff + info.leftcol)
      out.win = w
      return out
    end
  end
end

-- The border on the outer cells of rect { row, col, width, height } (0-based screen cells) as
-- ui/frame.lua draws it: the square glyphs (rows in joins end a rule: ├ and ┤, or ├ alone for an
-- entry { row = r }; columns in tees take a divider: ┬ and ┴), the line in fg and every cell's
-- background the window's fill, so nothing of another colour shows between the line and the fill.
-- Returns ok and, when not, the first cell that differs.
function M.border(rect, fg, fill, joins, tees)
  local b = require("nimblevim.ui.frame").border
  local r0, c0 = rect.row, rect.col
  local r1, c1 = r0 + rect.height - 1, c0 + rect.width - 1
  local want = {}
  for col = c0, c1 do
    local tee = tees and vim.list_contains(tees, col)
    want[#want + 1] = { r0, col, col == c0 and b[1] or col == c1 and b[3] or tee and "┬" or b[2] }
    want[#want + 1] = { r1, col, col == c0 and b[7] or col == c1 and b[5] or tee and "┴" or b[6] }
  end
  local left = {}
  for _, j in ipairs(joins or {}) do
    if type(j) == "table" then
      left[j.row] = true
    end
  end
  for row = r0 + 1, r1 - 1 do
    local join = joins and vim.list_contains(joins, row)
    want[#want + 1] = { row, c0, (join or left[row]) and "├" or b[8] }
    want[#want + 1] = { row, c1, join and "┤" or b[4] }
  end
  for _, w in ipairs(want) do
    local c = M.cell(w[1], w[2])
    if not c or c.char ~= w[3] or c.bg ~= fill or c.fg ~= fg then
      return false, vim.inspect({ row = w[1], col = w[2], want = { w[3], fg, fill }, got = c })
    end
  end
  return true
end

-- The outer cells of a float, border included.
function M.outer(win)
  local pos = vim.api.nvim_win_get_position(win)
  local b = require("nimblevim.ui.frame").border_sizes(vim.api.nvim_win_get_config(win).border or "none")
  return {
    row = pos[1],
    col = pos[2],
    width = vim.api.nvim_win_get_width(win) + b.left + b.right,
    height = vim.api.nvim_win_get_height(win) + b.top + b.bottom,
  }
end

-- Set by run.sh before the config runs: the "+" and "*" registers stay in this nvim, so yanks in a
-- test never reach the system clipboard ('clipboard' is unnamedplus).
local held = {}
local function copy(reg)
  return function(lines, regtype)
    held[reg] = { lines, regtype }
  end
end
local function paste(reg)
  return function()
    return held[reg] or { {}, "v" }
  end
end
M.clipboard = {
  name = "e2e",
  copy = { ["+"] = copy("+"), ["*"] = copy("*") },
  paste = { ["+"] = paste("+"), ["*"] = paste("*") },
}

-- Called by run.sh at VimEnter. A real UI fires UIEnter, which is what starts lazy.nvim's
-- VeryLazy; headless has no UI, so it is fired here before the test runs.
function M.run(path)
  vim.schedule(function()
    if not vim.g.did_very_lazy then
      vim.api.nvim_exec_autocmds("UIEnter", { modeline = false })
      M.wait(10000, function()
        return vim.g.did_very_lazy
      end)
    end
    local ok, err = xpcall(dofile, debug.traceback, path)
    if not ok then
      return M.fail(M.name, "error: " .. tostring(err))
    end
    M.done()
  end)
end

return M
