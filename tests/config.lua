-- Run with: nvim --headless --clean -l tests/config.lua
vim.opt.rtp:prepend(vim.fn.getcwd())

local function check(name, ok, detail)
  if not ok then
    io.stderr:write("FAIL " .. name .. (detail and (": " .. tostring(detail)) or "") .. "\n")
    os.exit(1)
  end
  io.stdout:write("ok   " .. name .. "\n")
end

local tmp = vim.fn.tempname()
vim.fn.mkdir(tmp, "p")
tmp = vim.uv.fs_realpath(tmp)
vim.env.XDG_STATE_HOME = tmp .. "/state"

local options = require("nimblevim.config.options")
local autocmds = require("nimblevim.config.autocmds")
for i = 1, 2 do
  local ok, err = pcall(options.setup)
  check("options.setup run " .. i, ok, err)
  ok, err = pcall(autocmds.setup)
  check("autocmds.setup run " .. i, ok, err)
end

local o = vim.o
check("indent is 2 spaces", o.shiftwidth == 2 and o.tabstop == 2 and o.softtabstop == 2 and o.expandtab)
check("wrap off", o.wrap == false)
check("spell off", o.spell == false)
if vim.fn.has("clipboard") == 1 then
  check("system clipboard", o.clipboard == "unnamedplus")
else
  check("no clipboard tool: yanks stay in Neovim, with no error", o.clipboard == "")
end
check("relative numbers", o.number and o.relativenumber)
do
  -- The gutter as drawn for one line: its text and the group of the number.
  local function column(lnum, win)
    local got = vim.api.nvim_eval_statusline(
      vim.wo[win or 0].statuscolumn,
      { use_statuscol_lnum = lnum, highlights = true, winid = win or 0 }
    )
    return got.str, got.highlights[1] and got.highlights[1].group
  end
  -- Off the band each group is drawn on the gutter's shade (ui/gutter.lua).
  local on = require("nimblevim.ui.gutter").hl
  local buf = vim.api.nvim_get_current_buf()
  local before = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, vim.split(("x\n"):rep(119) .. "x", "\n"))
  vim.api.nvim_win_set_cursor(0, { 5, 0 })
  local cur, cur_hl = column(5)
  local above, above_hl = column(3)
  local below, below_hl = column(104)
  -- No problem or test mark in the file: no icon cells (the gutter_fit setting, on by default).
  local gutter = require("nimblevim.ui.gutter")
  check("the gutter fits its icons by default", options.get("gutter_fit") == true and gutter.fit)
  check("8 cells: number in 4, a space, the change mark, the rule, a space", cur == "   5  ▕ ", ("%q"):format(cur))
  -- Measured when the window is drawn.
  local function textoff()
    vim.cmd.redraw()
    return vim.fn.getwininfo(vim.api.nvim_get_current_win())[1].textoff
  end
  check("the code 8 cells in", textoff() == 8, textoff())
  check("the current line shows its own number", cur:match("^%s*(%d+) ") == "5", cur)
  check(
    "lined up on the right with the others",
    #cur == #above and #cur == #below and above == "   2  ▕ ",
    ("%q"):format(above)
  )
  check("and stands out", cur_hl == "CursorLineNr", cur_hl)
  check("the current line has its band", o.cursorline)
  check("synchronized redraw is off inside tmux only", o.termsync == (vim.env.TMUX == nil), o.termsync)
  check(
    "the others count from it",
    below:match("^%s*(%d+) ") == "99" and above_hl == on("LineNrAbove") and below_hl == on("LineNrBelow"),
    below
  )
  check("no sign column: the gutter draws the change mark", o.signcolumn == "no", o.signcolumn)
  local function rule_hl(lnum)
    local got = vim.api.nvim_eval_statusline(o.statuscolumn, { use_statuscol_lnum = lnum, highlights = true, winid = 0 })
    local group
    for _, h in ipairs(got.highlights) do
      if h.start <= #"        " then
        group = h.group
      end
    end
    return group
  end
  check("the rule on the band", rule_hl(5) == "NimbleGutterEdge", rule_hl(5))
  check("and on the shade off it", rule_hl(3) == on("NimbleGutterEdge"), rule_hl(3))
  local function last_hl(lnum)
    local got = vim.api.nvim_eval_statusline(o.statuscolumn, { use_statuscol_lnum = lnum, highlights = true, winid = 0 })
    return got.highlights[#got.highlights].group
  end
  check("the cell after the rule in the editor colour", last_hl(3) == "NimbleGutterGap", last_hl(3))
  check("and on the band on the cursor line", last_hl(5) == "NimbleGutterEdge", last_hl(5))

  -- A change mark from gitsigns' sign extmarks, after the number.
  local ns = vim.api.nvim_create_namespace("gitsigns_signs_")
  vim.api.nvim_buf_set_extmark(buf, ns, 5, 0, { sign_text = "▎", sign_hl_group = "Added" })
  local marked = vim.api.nvim_eval_statusline(o.statuscolumn, { use_statuscol_lnum = 6, highlights = true, winid = 0 })
  local marked_hl
  for _, h in ipairs(marked.highlights) do
    if h.start == #"   1 " then
      marked_hl = h.group
    end
  end
  check("the change mark after the number", marked.str == "   1 ▎▕ ", ("%q"):format(marked.str))
  check("in the colour of its kind", marked_hl == on("Added"), marked_hl)

  -- A problem on a line: its icon (ui/icons.lua) in the first cell, the number in 4 after a space.
  local icons = require("nimblevim.ui.icons")
  local dns = vim.api.nvim_create_namespace("config_test")
  local sev = vim.diagnostic.severity
  vim.diagnostic.set(dns, buf, {
    { lnum = 5, col = 0, message = "w", severity = sev.WARN },
    { lnum = 6, col = 0, message = "h", severity = sev.HINT },
    { lnum = 6, col = 1, message = "e", severity = sev.ERROR },
    { lnum = 4, col = 0, message = "on the cursor's line", severity = sev.INFO },
  })
  -- A problem in the file: the 2 icon cells come back, 10 in all, measured anew after this tick.
  check(
    "a problem in the file gives the gutter its icon cells",
    vim.wait(1000, function()
      return gutter.icons(vim.api.nvim_get_current_win()) and textoff() == 10
    end),
    textoff()
  )
  local function at(res, col)
    local group
    for _, h in ipairs(res.highlights) do
      if h.start <= col then
        group = h.group
      end
    end
    return group
  end
  local warn = vim.api.nvim_eval_statusline(o.statuscolumn, { use_statuscol_lnum = 6, highlights = true, winid = 0 })
  local w = icons.diagnostic(sev.WARN)
  check("a warning's icon in the gutter", warn.str == w.glyph .. "    1 ▎▕ ", ("%q"):format(warn.str))
  check("in its status colour", at(warn, 0) == on(w.hl) and w.hl == "NimbleIconAmber", at(warn, 0))
  check("the number keeps its group", at(warn, #w.glyph + 4) == on("LineNrBelow"), at(warn, #w.glyph + 4))
  local worst = vim.api.nvim_eval_statusline(o.statuscolumn, { use_statuscol_lnum = 7, highlights = true, winid = 0 })
  local e = icons.diagnostic(sev.ERROR)
  check(
    "the worst problem of a line shows",
    vim.startswith(worst.str, e.glyph .. " ") and at(worst, 0) == on(e.hl),
    worst.str
  )
  local here = vim.api.nvim_eval_statusline(o.statuscolumn, { use_statuscol_lnum = 5, highlights = true, winid = 0 })
  local i = icons.diagnostic(sev.INFO)
  check("on the cursor's line too", here.str == i.glyph .. "    5  ▕ " and at(here, 0) == i.hl, here.str)
  local signed = vim.api.nvim_buf_get_extmarks(buf, -1, { 5, 0 }, { 5, -1 }, { details = true, type = "sign" })
  check(
    "the sign text is the icon, for anything that draws signs",
    vim.iter(signed):any(function(m)
      return m[4].sign_hl_group == "DiagnosticSignWarn" and vim.trim(m[4].sign_text) == w.glyph
    end),
    vim.inspect(signed)
  )

  -- The problem's text after the cursor's line: a blank, its icon in the status colour, then its
  -- text at 0.7 opacity; the cursor's line only.
  local line_ns = vim.diagnostic.get_namespace(dns).user_data.nimble_line_ns
  local function virt(row)
    local marks = vim.api.nvim_buf_get_extmarks(buf, line_ns, { row, 0 }, { row, -1 }, { details = true })
    return marks[1] and marks[1][4].virt_text
  end
  check(
    "the cursor's line has its problem after the code",
    vim.deep_equal(virt(4), { { " " }, { i.glyph, i.hl }, { " on the cursor's line", "DiagnosticVirtualTextInfo" } }),
    vim.inspect(virt(4))
  )
  check("other lines have none", virt(5) == nil and virt(6) == nil)
  vim.api.nvim_win_set_cursor(0, { 7, 0 })
  vim.api.nvim_exec_autocmds("CursorMoved", { buffer = buf })
  check(
    "it follows the cursor, the worst problem of the line",
    virt(4) == nil and vim.deep_equal(virt(6)[2], { e.glyph, e.hl }) and virt(6)[3][1] == " e",
    vim.inspect(virt(6))
  )
  -- A long one stops short of the window's last column (the scrollbar's), after the other text at
  -- the end of the line.
  local other = vim.api.nvim_create_namespace("config_test_other")
  vim.api.nvim_buf_set_extmark(buf, other, 6, 0, { virt_text = { { "    blame" } } })
  vim.diagnostic.set(dns, buf, { { lnum = 6, col = 0, message = ("long words "):rep(20), severity = sev.ERROR } })
  local long = virt(6) or {}
  local cells = 0
  for _, c in ipairs(long) do
    cells = cells + vim.api.nvim_strwidth(c[1])
  end
  local info = vim.fn.getwininfo(vim.api.nvim_get_current_win())[1]
  local ends = vim.fn.virtcol({ 7, "$" }) + #"    blame" + 1 + cells
  check(
    "a long problem is cut with … a cell before the window's edge",
    long[3] and vim.endswith(long[3][1], "…") and ends == info.width - info.textoff - 1,
    vim.inspect({ ends, info.width - info.textoff, long })
  )
  vim.api.nvim_buf_clear_namespace(buf, other, 0, -1)
  vim.diagnostic.enable(false, { bufnr = buf })
  check("gone when diagnostics are off", virt(6) == nil)
  vim.diagnostic.enable(true, { bufnr = buf })
  check("back when they are on", virt(6) ~= nil)
  vim.diagnostic.reset(dns, buf)
  check("gone with the problems", virt(6) == nil)
  local function narrows(win)
    return vim.wait(1000, function()
      vim.cmd.redraw()
      return vim.fn.getwininfo(win)[1].textoff == 8
    end)
  end
  local function widens(win)
    return vim.wait(1000, function()
      vim.cmd.redraw()
      return vim.fn.getwininfo(win)[1].textoff == 10
    end)
  end
  local here_win = vim.api.nvim_get_current_win()
  check("the last problem gone: the icon cells go", narrows(here_win), textoff())
  check("the number in 4 cells again", column(104):match("^ *%d+  ▕ $") and vim.fn.strdisplaywidth(column(104)) == 8, column(104))
  -- The setting off: the icon cells always, as before it.
  options.settings.gutter_fit.apply(false)
  check("gutter_fit off: 10 cells with no problem", widens(here_win), textoff())
  check("as drawn", column(104):match("^ *%d+  ▕ $") and vim.fn.strdisplaywidth(column(104)) == 10, column(104))
  options.settings.gutter_fit.apply(true)
  check("on again: 8", narrows(here_win), textoff())
  -- Each window fits its own file: a split with a file with a problem and one without.
  local other_buf = vim.api.nvim_create_buf(true, false)
  vim.api.nvim_buf_set_lines(other_buf, 0, -1, false, { "a", "b", "c" })
  vim.cmd("vsplit")
  local beside = vim.api.nvim_get_current_win()
  vim.api.nvim_win_set_buf(beside, other_buf)
  vim.diagnostic.set(dns, other_buf, { { lnum = 1, col = 0, message = "x", severity = sev.ERROR } })
  check("the file with a problem: 10", widens(beside), vim.fn.getwininfo(beside)[1].textoff)
  check("the one without: 8", narrows(here_win), vim.fn.getwininfo(here_win)[1].textoff)
  vim.api.nvim_win_set_buf(beside, buf)
  vim.cmd.redraw()
  check("another file in the window: its own width at once", vim.fn.getwininfo(beside)[1].textoff == 8)
  vim.api.nvim_win_close(beside, true)
  -- One window again: the line between the two files goes (ui/separator.lua, after this tick).
  vim.wait(1000, function()
    return not vim.w.nimble_split_line
  end)
  vim.diagnostic.reset(dns, other_buf)
  vim.api.nvim_buf_delete(other_buf, { force = true })
  vim.api.nvim_win_set_cursor(0, { 5, 0 })
  vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)

  -- Two windows: the band and the leaf number in the current one only.
  vim.cmd("vsplit")
  vim.cmd("wincmd l")
  local right = vim.api.nvim_get_current_win()
  vim.cmd("wincmd h")
  local left = vim.api.nvim_get_current_win()
  check("band in the current window", vim.wo[left].cursorline)
  check("no band in the other", not vim.wo[right].cursorline)
  local _, other_hl = column(5, right)
  check("the other window's cursor line number is plain", other_hl == on("LineNr"), other_hl)
  check("the band stays global", vim.go.cursorline)
  vim.cmd("wincmd l")
  check("the band follows the cursor", vim.wo[right].cursorline and not vim.wo[left].cursorline)
  -- A sidebar opens as a new split that shows the file for a moment, then takes it over.
  local side = vim.api.nvim_create_buf(false, true)
  vim.cmd("topleft vsplit")
  vim.api.nvim_win_set_buf(0, side)
  check(
    "a sidebar that takes over its split leaves the band in the file's window",
    vim.wo[right].cursorline and not vim.wo[left].cursorline,
    tostring(vim.wo[left].cursorline)
  )
  check("which counts as the file's window", require("nimblevim.ui.band").file_win() == right)
  local _, nc_hl = column(5, right)
  check("with the leaf number while the sidebar has focus, as drawn", nc_hl == "CursorLineNr", nc_hl)
  vim.cmd("only")
  vim.api.nvim_buf_delete(side, { force = true })

  -- A plugin's buffer that takes over a new split, as :Git does: the band stays in the file.
  local file = vim.api.nvim_get_current_win()
  vim.cmd("split")
  vim.api.nvim_win_set_buf(0, vim.api.nvim_create_buf(false, true))
  check("a plugin's buffer in a new split leaves the band in the file", vim.wo[file].cursorline)
  vim.cmd("close")

  vim.wo.relativenumber = false
  check("without relative numbers: plain line numbers", (column(104)):match("^%s*(%d+) ") == "104")
  vim.wo.number = false
  check("with numbers off the column is only signs", not (column(5)):find("%d"), (column(5)))
  vim.wo.number, vim.wo.relativenumber = true, true
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, before)
end
check("blank band between windows", vim.opt.fillchars:get().vert == " " and vim.opt.fillchars:get().horiz == " ")
check("a diff's filler hatched", vim.opt.fillchars:get().diff == "╱", vim.opt.fillchars:get().diff)
check("hidden command line", o.cmdheight == 0)
check("persistent undo", o.undofile and o.undodir == vim.fn.stdpath("state") .. "/undo//", o.undodir)
check(
  "backups outside the working dir",
  o.backup and o.backupdir == vim.fn.stdpath("state") .. "/backup//",
  o.backupdir
)
check("backup dir under the test state dir", vim.startswith(o.backupdir, tmp), o.backupdir)
check("autoread", o.autoread)
local dconfig = vim.diagnostic.config()
check(
  "diagnostic text beside the cursor's line by Nimble's own handler",
  dconfig.virtual_text == false and dconfig.nimble_line == true and vim.diagnostic.handlers.nimble_line ~= nil,
  vim.inspect(dconfig)
)
local sign = dconfig.signs.text
for _, level in ipairs({ "ERROR", "WARN", "INFO", "HINT" }) do
  local text = sign[vim.diagnostic.severity[level]]
  local want = require("nimblevim.ui.icons").diagnostic(level).glyph
  check(level .. " has its icon in the margin", text == want, text)
end
for _, name in ipairs({ ".env", ".env.local", ".env.production" }) do
  local ft = vim.filetype.match({ filename = name })
  check(name .. " detected as dotenv", ft == "dotenv", ft)
end
check(":Rfinder exists", vim.fn.exists(":Rfinder") == 2)
check("backup dir created", vim.fn.isdirectory(vim.fn.stdpath("state") .. "/backup") == 1)
check(
  "no other directories created",
  vim.deep_equal(vim.fn.readdir(vim.fn.stdpath("state")), { "backup" }),
  vim.inspect(vim.fn.readdir(vim.fn.stdpath("state")))
)

-- On Linux tempname() is under /tmp, which the default 'backupskip' leaves out.
vim.o.backupskip = ""
local file = tmp .. "/file.txt"
vim.cmd.edit(file)
vim.api.nvim_buf_set_lines(0, 0, -1, false, { "one" })
vim.cmd("silent write")
vim.api.nvim_buf_set_lines(0, 0, -1, false, { "two" })
vim.cmd("silent write")
local backups = vim.fn.glob(vim.fn.stdpath("state") .. "/backup/*", true, true)
check("a write leaves a backup", #backups == 1 and vim.fn.readfile(backups[1])[1] == "one", vim.inspect(backups))
vim.cmd("silent bwipeout")

local events =
  { "CursorHold", "CursorHoldI", "FocusGained", "BufReadPost", "CursorMoved", "TextYankPost", "VimEnter", "VimLeavePre" }
for _, event in ipairs(events) do
  local n = #vim.api.nvim_get_autocmds({ group = "nimblevim", event = event })
  check("one " .. event .. " autocmd", n == 1, n)
end
local n = #vim.api.nvim_get_autocmds({ group = "nimblevim", event = "BufEnter" })
check("two BufEnter autocmds: reload, and note the file opened", n == 2, n)
for _, ft in ipairs(autocmds.prose) do
  local n = #vim.api.nvim_get_autocmds({ group = "nimblevim", event = "FileType", pattern = ft })
  check("one FileType " .. ft .. " autocmd", n == 1, n)
end
local total = #vim.api.nvim_get_autocmds({ group = "nimblevim" })
check("no other autocmds", total == #events + 2 + #autocmds.prose, total)

local md = vim.api.nvim_create_buf(true, false)
vim.api.nvim_set_current_buf(md)
vim.bo.filetype = "markdown"
check("spell on for markdown", vim.wo.spell == true)
check(
  "common tool names are spelt right, other words still checked",
  vim.fn.spellbadword("Laravel")[1] == ""
    and vim.fn.spellbadword("Neovim")[1] == ""
    and vim.fn.spellbadword("npm")[1] == ""
    and vim.fn.spellbadword("teapott")[1] == "teapott",
  vim.inspect(vim.fn.spellbadword("Laravel"))
)
check("the user's spell file is left alone", vim.o.spellfile == "", vim.o.spellfile)
local lua = vim.api.nvim_create_buf(true, false)
vim.api.nvim_set_current_buf(lua)
vim.wo.spell = false
vim.bo.filetype = "lua"
check("spell stays off for code", vim.wo.spell == false)

vim.api.nvim_buf_set_lines(lua, 0, -1, false, { "hello world" })
vim.api.nvim_win_set_cursor(0, { 1, 8 })
vim.api.nvim_exec_autocmds("CursorMoved", { group = "nimblevim" })
vim.cmd("normal! yiw")
check("yank copied the word", vim.fn.getreg('"') == "world", vim.fn.getreg('"'))
check("cursor kept after yank", vim.api.nvim_win_get_cursor(0)[2] == 8, vim.api.nvim_win_get_cursor(0)[2])

local file = tmp .. "/sub/file.php"
vim.fn.mkdir(tmp .. "/sub", "p")
vim.fn.writefile({ "<?php" }, tmp .. "/composer.json")
vim.fn.writefile({ "a", "b", "c", "d" }, file)
vim.cmd.edit(file)
vim.api.nvim_win_set_cursor(0, { 3, 0 })
local buf = vim.api.nvim_get_current_buf()
vim.cmd.enew()
vim.cmd.bdelete(buf)
vim.cmd.edit(file)
vim.api.nvim_win_set_cursor(0, { 1, 0 })
vim.api.nvim_exec_autocmds("BufReadPost", { group = "nimblevim", buffer = vim.api.nvim_get_current_buf() })
check("reopens at the last position", vim.api.nvim_win_get_cursor(0)[1] == 3, vim.api.nvim_win_get_cursor(0)[1])

local cwd = vim.fn.getcwd()
vim.api.nvim_exec_autocmds("VimEnter", { group = "nimblevim" })
local root = vim.fn.getcwd()
vim.fn.chdir(cwd)
check("changes to the project root", root == tmp, root)

vim.fn.delete(tmp, "rf")
