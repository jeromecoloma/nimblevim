local t = require("e2e.helper")

local ok, pending = t.wait_lazy()
t.check("lazy.nvim has nothing left to install", ok, pending)

local dir = vim.fn.stdpath("cache") .. "/git-signs"
vim.fn.delete(dir, "rf")
vim.fn.mkdir(dir, "p")
local function git(...)
  local cmd = { "git", "-C", dir, "-c", "user.name=Nimble Test", "-c", "user.email=nimble@localhost" }
  local out = vim.system(vim.list_extend(cmd, { ... }), { text = true }):wait()
  t.check("git " .. table.concat({ ... }, " "), out.code == 0, out.stderr)
end
local file = dir .. "/sample.txt"
vim.fn.writefile({ "one", "two", "three", "four", "five", "six" }, file)
git("init", "-q")
git("add", ".")
git("-c", "commit.gpgsign=false", "commit", "-q", "-m", "first")
vim.fn.writefile({ "one", "two", "three", "FOUR", "five", "six" }, file)

local buf = t.edit(file)
t.check(
  "gitsigns attaches",
  t.wait(10000, function()
    return vim.b[buf].gitsigns_status_dict ~= nil and #require("gitsigns").get_hunks(buf) == 1
  end),
  vim.inspect(vim.b[buf].gitsigns_status_dict)
)

local function signs()
  local out = {}
  for _, mark in ipairs(vim.api.nvim_buf_get_extmarks(buf, -1, 0, -1, { details = true, type = "sign" })) do
    if mark[4].sign_text then
      out[#out + 1] = { row = mark[2] + 1, text = vim.trim(mark[4].sign_text) }
    end
  end
  return out
end
t.check(
  "a change marker sits on the changed line",
  t.wait(5000, function()
    local s = signs()
    return #s == 1 and s[1].row == 4 and s[1].text == "▎"
  end),
  vim.inspect(signs())
)
vim.api.nvim_win_set_cursor(0, { 1, 0 })
local gutter = t.gutter(4)
-- No problem in the file: the gutter without its icon cells (ui/gutter.lua), 8 cells.
t.check("the gutter draws it after the number", gutter.text == "   3 ▎▕ ", ("%q"):format(gutter.text))
-- Off the band, on the gutter's shade.
t.check("in the change colour", gutter.at(5) == require("nimblevim.ui.gutter").hl("GitSignsChange"), gutter.at(5))
t.check("its colour kept", t.hex(gutter.at(5)) == t.hex("GitSignsChange"), t.hex(gutter.at(5)))

vim.api.nvim_win_set_cursor(0, { 1, 0 })
t.keys("]h")
t.check(
  "]h moves to the change",
  t.wait(5000, function()
    return vim.api.nvim_win_get_cursor(0)[1] == 4
  end),
  vim.api.nvim_win_get_cursor(0)[1]
)
vim.api.nvim_win_set_cursor(0, { 6, 0 })
t.keys("[h")
t.check(
  "[h moves back to the change",
  t.wait(5000, function()
    return vim.api.nvim_win_get_cursor(0)[1] == 4
  end),
  vim.api.nvim_win_get_cursor(0)[1]
)

local main = vim.api.nvim_get_current_win()
local function float_text()
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    -- Not a one-cell join on a frame's border (ui/frame.lua).
    if vim.api.nvim_win_get_config(win).relative ~= "" and vim.api.nvim_win_get_width(win) > 1 then
      return table.concat(vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(win), 0, -1, false), "\n")
    end
  end
end
local function close_floats()
  vim.api.nvim_set_current_win(main)
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    if vim.api.nvim_win_get_config(win).relative ~= "" then
      vim.api.nvim_win_close(win, true)
    end
  end
end

-- The change preview: Nimble's own window under the line, "Change n of m" and the lines it covers,
-- the removed and added lines on their tints, and the keys under a rule. ]h and [h move it along.
local function preview()
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    local b = vim.api.nvim_win_get_buf(win)
    if vim.api.nvim_win_get_config(win).relative ~= "" and vim.bo[b].filetype == "nimbleframe" then
      return win, vim.api.nvim_buf_get_lines(b, 0, -1, false)
    end
  end
end
local function preview_text()
  local _, lines = preview()
  return lines and table.concat(lines, "\n")
end
local function line_hl(win, row)
  local b = vim.api.nvim_win_get_buf(win)
  for _, m in ipairs(vim.api.nvim_buf_get_extmarks(b, -1, { row, 0 }, { row, -1 }, { details = true })) do
    if m[4].hl_eol and m[4].hl_group then
      return m[4].hl_group
    end
  end
end

vim.api.nvim_win_set_cursor(0, { 4, 0 })
t.keys("gp")
t.check(
  "gp previews the change",
  t.wait(5000, function()
    local text = preview_text()
    return text and text:find("- four", 1, true) and text:find("+ FOUR", 1, true)
  end),
  float_text()
)
local pwin, plines = preview()
local diff_icon = require("nimblevim.ui.icons").get("git.diff")
t.check(
  "the preview's header: the diff icon, the change and its lines",
  vim.startswith(plines[1], "  " .. diff_icon.glyph .. " Change 1 of 1")
    and plines[1]:match("Change 1 of 1%s+line 4$") ~= nil,
  plines[1]
)
local icon_cell = t.cell(vim.api.nvim_win_get_position(pwin)[1] + 1, vim.api.nvim_win_get_position(pwin)[2] + 3)
t.check(
  "the icon in the muted colour",
  icon_cell.char == diff_icon.glyph and icon_cell.fg == t.hex("NimbleIconMuted"),
  vim.inspect(icon_cell)
)
t.check("then a blank row and the lines", plines[2] == "" and plines[3] == "  - four" and plines[4] == "  + FOUR")
t.check("the removed line in the removed colour", line_hl(pwin, 2) == "NimbleHunkDelete", line_hl(pwin, 2))
t.check("the added line in the added colour", line_hl(pwin, 3) == "NimbleHunkAdd", line_hl(pwin, 3))
t.check(
  "the colours are the drawn ones, text only",
  t.hex("NimbleHunkDelete") == "#ff7a85"
    and t.hex("NimbleHunkAdd") == "#8fd694"
    and t.hex("NimbleHunkDelete", "bg") == nil
    and t.hex("NimbleHunkAdd", "bg") == nil
)
t.check(
  "a blank row, then a rule and the keys at the bottom",
  plines[5] == ""
    and plines[6]:gsub("─", "") == ""
    and plines[7]:match("^  %]h next change    %[h previous%s+gb blame this line  $"),
  plines[7]
)
local pcfg = vim.api.nvim_win_get_config(pwin)
local crow = vim.fn.screenpos(main, 4, 1)
t.check("the preview opens under the line", pcfg.row == crow.row, vim.inspect({ pcfg.row, crow.row }))
t.check("its signs line up with the code", pcfg.col + 1 + 2 == crow.col - 1, vim.inspect({ pcfg.col, crow.col }))
t.check("and focus stays in the file", vim.api.nvim_get_current_win() == main)
t.keys("gp")
t.check("gp again goes into it", vim.api.nvim_get_current_win() == pwin)
t.keys("<Esc>")
t.check(
  "Esc closes it",
  t.wait(2000, function()
    return preview() == nil
  end)
)
vim.api.nvim_set_current_win(main)

vim.api.nvim_buf_set_lines(buf, 5, 6, false, { "SIX" })
t.check(
  "a second change",
  t.wait(10000, function()
    return #require("gitsigns").get_hunks(buf) == 2
  end)
)
vim.api.nvim_win_set_cursor(0, { 4, 0 })
t.keys("gp")
t.check(
  "the preview counts both changes",
  t.wait(5000, function()
    return (preview_text() or ""):find("Change 1 of 2", 1, true)
  end),
  preview_text()
)
t.keys("]h")
t.check(
  "]h with the preview open moves it to the next change",
  t.wait(5000, function()
    local text = preview_text() or ""
    return vim.api.nvim_win_get_cursor(main)[1] == 6
      and text:find("Change 2 of 2", 1, true)
      and text:find("+ SIX", 1, true)
  end),
  preview_text()
)
t.keys("gp")
t.keys("[h")
t.check(
  "[h from inside it moves it back",
  t.wait(5000, function()
    return vim.api.nvim_win_get_cursor(main)[1] == 4 and (preview_text() or ""):find("Change 1 of 2", 1, true)
  end),
  preview_text()
)
t.check("and focus is back in the file", vim.api.nvim_get_current_win() == main)
t.keys("j")
-- CursorMoved does not come by itself in a headless test.
vim.api.nvim_exec_autocmds("CursorMoved", { buffer = buf })
t.check(
  "moving the cursor closes it",
  t.wait(2000, function()
    return preview() == nil
  end)
)
t.keys("]h")
t.check(
  "]h without the preview opens none",
  t.wait(5000, function()
    return vim.api.nvim_win_get_cursor(main)[1] == 6
  end) and preview() == nil
)
vim.api.nvim_buf_set_lines(buf, 5, 6, false, { "six" })
close_floats()

-- Who changed the cursor's line, after it behind the commit icon, in muted italics, while the
-- change preview is open.
local function blame()
  for _, m in ipairs(vim.api.nvim_buf_get_extmarks(buf, -1, 0, -1, { details = true })) do
    local vt = m[4].virt_text
    if vt and m[4].virt_text_pos == "eol" and vt[1][2] == "GitSignsCurrentLineBlame" then
      return m[2] + 1, table.concat(vim.tbl_map(function(c)
        return c[1]
      end, vt)), vt
    end
  end
end
vim.api.nvim_win_set_cursor(0, { 4, 0 })
vim.api.nvim_exec_autocmds("CursorMoved", { buffer = buf })
t.check(
  "no blame after the line by itself",
  not t.wait(1500, function()
    return blame() ~= nil
  end),
  vim.inspect({ blame() })
)
t.keys("gp")
t.check(
  "with the preview open, an uncommitted line says so",
  t.wait(5000, function()
    local row, text = blame()
    return preview() ~= nil
      and row == 4
      and text == "    " .. require("nimblevim.ui.icons").get("git.commit").glyph .. " you, not committed yet"
  end),
  vim.inspect({ blame() })
)
local _, _, chunks = blame()
t.check(
  "the commit icon muted, upright, the text in the blame colour",
  chunks and chunks[2][2] == "NimbleIconMuted" and chunks[3][2] == "GitSignsCurrentLineBlame"
    and not vim.api.nvim_get_hl(0, { name = "NimbleIconMuted", link = false }).italic,
  vim.inspect(chunks)
)
t.check(
  "in muted italics",
  t.hex("GitSignsCurrentLineBlame") == "#8c99ae"
    and vim.api.nvim_get_hl(0, { name = "GitSignsCurrentLineBlame", link = false }).italic
)
t.keys("<Esc>")
t.check(
  "closing the preview takes it away",
  t.wait(3000, function()
    return preview() == nil and blame() == nil
  end),
  vim.inspect({ blame() })
)
vim.api.nvim_win_set_cursor(0, { 2, 0 })
vim.api.nvim_exec_autocmds("CursorMoved", { buffer = buf })
t.check(
  "a committed line names who and when",
  t.wait(5000, function()
    return vim.b[buf].gitsigns_blame_line_dict ~= nil
      and vim.b[buf].gitsigns_blame_line:find("^    Nimble Test, .+ %- first$") ~= nil
  end),
  vim.b[buf].gitsigns_blame_line
)
t.check("and gitsigns draws nothing", blame() == nil, vim.inspect({ blame() }))

-- gb: a window over the editor under the line, its text lined up with the line's: the commit icon,
-- the author and the time in the header, then the commit and its subject.
vim.api.nvim_win_set_cursor(0, { 2, 0 })
t.keys("gb")
t.check(
  "gb shows who wrote the line",
  t.wait(5000, function()
    local text = float_text()
    return text and text:find("Nimble Test", 1, true) and text:find("first", 1, true)
  end),
  float_text()
)
local bwin = preview()
local blines = bwin and vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(bwin), 0, -1, false) or {}
local head = vim.system({ "git", "-C", dir, "rev-parse", "--short=8", "HEAD" }, { text = true }):wait().stdout
t.check("in a window with a border", bwin ~= nil, float_text())
if bwin then
  local commit = require("nimblevim.ui.icons").get("git.commit").glyph
  t.check(
    "a square border on the window fill",
    t.border(t.outer(bwin), t.hex("NimbleFrameBorder"), t.hex("NimbleFrame", "bg")),
    vim.wo[bwin].winhighlight
  )
  t.check(
    "the header: the commit icon, the author, the time",
    blines[1]:match("^  " .. vim.pesc(commit) .. " Nimble Test%s+%d%d%d%d%-%d%d%-%d%d %d%d:%d%d$") ~= nil,
    blines[1]
  )
  t.check(
    "then a blank row, the commit and its subject",
    blines[2] == "" and blines[3] == "  " .. vim.trim(head) .. "  first",
    vim.inspect(blines)
  )
  local bcfg, crow = vim.api.nvim_win_get_config(bwin), vim.fn.screenpos(main, 2, 1)
  t.check("under the line", bcfg.row == crow.row, vim.inspect({ bcfg.row, crow.row }))
  t.check("its text lined up with the line's", bcfg.col + 1 + 2 == crow.col - 1, vim.inspect({ bcfg.col, crow.col }))
  t.keys("<Esc>")
  t.check(
    "Esc closes it",
    t.wait(2000, function()
      return preview() == nil
    end)
  )
end
close_floats()

-- A line that became three is one change, as in the Git drawing: not split by 'diffopt' linematch.
local loop = dir .. "/loop.php"
vim.fn.writefile({ "<?php", "foreach ($lines as $line) $total += $line->price;", "return $total;" }, loop)
git("add", ".")
git("-c", "commit.gpgsign=false", "commit", "-q", "-m", "loop")
vim.fn.writefile({
  "<?php",
  "foreach ($lines as $line) {",
  "    $total += $line->price;",
  "}",
  "return $total;",
}, loop)
local lbuf = t.edit(loop)
local hunks
t.check(
  "a line that became three is one change",
  t.wait(10000, function()
    hunks = vim.b[lbuf].gitsigns_status_dict and require("gitsigns").get_hunks(lbuf)
    return hunks and #hunks == 1 and hunks[1].removed.count == 1 and hunks[1].added.count == 3
  end),
  vim.inspect(hunks)
)
