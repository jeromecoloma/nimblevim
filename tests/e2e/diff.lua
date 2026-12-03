-- The diff viewer as the IconDiff drawing shows it: the file panel in the sidebar look with its
-- heading, folder, file and git state icons, a label with its icon over each side, every changed
-- line removed on the left and added on the right, the hatched filler, the rule between the sides
-- and the key row. diff.json starts with git.diffview on.
local t = require("e2e.helper")
local p = require("nimblevim.theme.palette")
local icons = require("nimblevim.ui.icons")
local function chunk(name)
  return icons.chunk(name)
end

vim.o.swapfile = false
vim.o.columns, vim.o.lines = 150, 42
t.check("lazy.nvim has nothing left to install", t.wait_lazy(300000))

local dir = vim.fs.joinpath(vim.fn.stdpath("cache"), "diff")
vim.fn.delete(dir, "rf")
vim.fn.mkdir(dir .. "/app/Services", "p")
dir = vim.uv.fs_realpath(dir)
local function git(...)
  return vim.system({ "git", "-c", "user.name=t", "-c", "user.email=t@t", ... }, { cwd = dir }):wait()
end
local before = {}
for i = 1, 30 do
  before[i] = ("line %d"):format(i)
end
before[26] = "foreach ($lines as $line) $total += $line;"
before[28] = "// Quantities are not counted yet."
vim.fn.writefile(before, dir .. "/app/Services/Cart.php")
vim.fn.writefile({ "{}" }, dir .. "/composer.json")
vim.fn.writefile({ "a" }, dir .. "/app/Services/ShoppingCartServiceProvider.php")
git("init", "-q", "-b", "main")
git("add", ".")
git("commit", "-q", "-m", "start")
local after = vim.deepcopy(before)
table.remove(after, 28)
after[26] = "foreach ($lines as $line) {"
table.insert(after, 27, "    $total += $line;")
table.insert(after, 28, "}")
vim.fn.writefile(after, dir .. "/app/Services/Cart.php")
vim.fn.writefile({ "{", "}" }, dir .. "/composer.json")
vim.fn.writefile({ "b" }, dir .. "/app/Services/ShoppingCartServiceProvider.php")
vim.cmd.cd(dir)
t.edit(dir .. "/app/Services/Cart.php")

vim.cmd("DiffviewOpen")
local panel, sides
t.check(
  "the diff viewer opens with its panel and two sides",
  t.wait(10000, function()
    sides = {}
    for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
      local ft = vim.bo[vim.api.nvim_win_get_buf(win)].filetype
      if ft == "DiffviewFiles" then
        panel = win
      elseif vim.wo[win].diff then
        sides[#sides + 1] = win
      end
    end
    return panel and #sides == 2 and vim.wo[sides[1]].winbar ~= "" and vim.wo[sides[2]].winbar ~= ""
  end)
)
table.sort(sides, function(a, b)
  return vim.api.nvim_win_get_position(a)[2] < vim.api.nvim_win_get_position(b)[2]
end)
local left, right = sides[1], sides[2]
-- Let the panel's decoration and the sides' marks run.
t.wait(500, function()
  return false
end)

-- The panel: 40 cells with its separator, deep, the sidebar padding and selected row.
t.check("the panel is 39 cells and its separator", vim.api.nvim_win_get_width(panel) == 39)
t.check(
  "the left side starts at column 40, 54 wide, its rule at 94",
  vim.api.nvim_win_get_position(left)[2] == 40 and vim.api.nvim_win_get_width(left) == 54,
  vim.inspect({ vim.api.nvim_win_get_position(left), vim.api.nvim_win_get_width(left) })
)
t.check("the right side starts at column 95", vim.api.nvim_win_get_position(right)[2] == 95)
t.check("the panel has the list look", vim.wo[panel].winhighlight:find("Normal:NimbleList", 1, true) ~= nil)
t.check("a blank row above the first title", vim.wo[panel].winbar == " ")
local pbuf = vim.api.nvim_win_get_buf(panel)
local plines = vim.api.nvim_buf_get_lines(pbuf, 0, -1, false)
local text = table.concat(plines, "\n")
local OPEN = chunk("chevron.open")[1]
t.check(
  "diffview's own icons stay off: its fold signs are the chevrons",
  not text:gsub(vim.pesc(OPEN), ""):find("[\238\239\240]"),
  text
)
t.check("folders end without a slash", text:find(OPEN .. "app/Services\n", 1, true) ~= nil, text)

local list = require("nimblevim.ui.plugin_list")
local function marks(row)
  return vim.tbl_map(function(m)
    return m[4]
  end, vim.api.nvim_buf_get_extmarks(pbuf, list.ns, { row, 0 }, { row, -1 }, { details = true }))
end
local function right_text(row)
  for _, d in ipairs(marks(row)) do
    if d.virt_text_pos == "right_align" then
      return table.concat(vim.tbl_map(function(c)
        return c[1]
      end, d.virt_text))
    end
  end
end
local function concealed(row)
  local out = {}
  for _, d in ipairs(marks(row)) do
    if d.conceal then
      out[#out + 1] = d
    end
  end
  return out
end
local function row_of(pattern)
  for i, l in ipairs(plines) do
    if l:find(pattern) then
      return i - 1
    end
  end
end

local function inline(row)
  for _, d in ipairs(marks(row)) do
    if d.virt_text_pos == "inline" then
      return d.virt_text
    end
  end
end

local changes = row_of("^Changes %(")
t.check("Changes is the first line", changes == 0, text)
t.check(
  "with its muted heading icon",
  vim.deep_equal(inline(changes), { { chunk("git.modified")[1], "NimbleIconMuted" } }),
  vim.inspect(inline(changes))
)
t.check("with its count on the right", right_text(changes) == "3 files  ", right_text(changes))
t.check("and its (2) hidden", #concealed(changes) == 1)
local staged = row_of("^Staged changes %(")
t.check("Staged shows when empty", staged ~= nil, text)
t.check(
  "as a heading: its muted icon, the title bright",
  vim.deep_equal(inline(staged), { { chunk("git.staged")[1], "NimbleIconMuted" }, { "Staged", "NimbleListTitle" } }),
  vim.inspect(inline(staged))
)
t.check("with none on the right", right_text(staged) == "none  ", staged and right_text(staged))
local folder = row_of(OPEN .. "app/Services$")
t.check(
  "an open folder: the chevron muted, the folder bright",
  vim.deep_equal(inline(folder), { chunk("folder.open") })
    and vim.iter(marks(folder)):any(function(d)
      return d.hl_group == "NimbleIconMuted"
    end),
  vim.inspect(marks(folder))
)
local cart = row_of("Cart%.php")
local modified = icons.get("git.modified")
t.check(
  "a file has +added -removed and its git state's icon on the right, no letter",
  right_text(cart) == "+3 -2  " .. modified.glyph .. "  ",
  right_text(cart)
)
t.check(
  "the state's icon in its colour",
  vim.iter(marks(cart)):any(function(d)
    return d.virt_text_pos == "right_align"
      and vim.deep_equal(d.virt_text[#d.virt_text - 1], { modified.glyph, "NimbleIconAmber" })
  end),
  vim.inspect(marks(cart))
)
t.check(
  "the file's type icon before its name",
  vim.deep_equal(inline(cart), { chunk("file.php") }),
  vim.inspect(inline(cart))
)
t.check(
  "and a json file's",
  vim.deep_equal(inline(row_of("composer%.json")), { chunk("file.json") }),
  vim.inspect(inline(row_of("composer%.json")))
)
t.check("and no status column on the left", #concealed(cart) == 2, vim.inspect(marks(cart)))
local long = row_of("ShoppingCartServiceProvider%.php")
local cut = vim.iter(concealed(long)):find(function(d)
  return d.conceal == "…"
end)
local start = cut and vim.iter(vim.api.nvim_buf_get_extmarks(pbuf, list.ns, { long, 0 }, { long, -1 }, { details = true }))
  :find(function(m)
    return m[4].conceal == "…"
  end)[3]
-- 3 cells of padding, the icon and its space, the name up to the "…", 2 cells, "+1 -1  M" and
-- 2 cells: 39.
t.check(
  "a name too long for the panel ends in … two cells before its counts",
  cut
    and 3 + 2 + vim.fn.strdisplaywidth(plines[long + 1]:sub(3, start)) + 1 + 2 + vim.fn.strdisplaywidth(
        right_text(long)
      )
      == 39,
  vim.inspect({ plines[long + 1], start, right_text(long) })
)
t.check("names its folder", t.hex("DiffviewFolderName") == p.func)
t.check("modified in the number colour", t.hex("DiffviewStatusModified") == p.number)

-- The selected row's band runs on over the panel's separator, right up to the left side, as drawn.
local edge = require("nimblevim.ui.band_edge")
local function edge_cell()
  vim.cmd.redraw()
  local cell = edge.cell(panel)
  if not cell then
    return nil
  end
  local hl = vim.wo[cell].winhighlight:match("^Normal:([^,]+)")
  return { pos = vim.api.nvim_win_get_position(cell), bg = t.hex(hl, "bg") }
end
local function cursor_row()
  return vim.fn.screenpos(panel, vim.api.nvim_win_get_cursor(panel)[1], 1).row - 1
end
t.check(
  "the selected row's band runs over the separator",
  t.wait(2000, function()
    local c = edge_cell()
    return c ~= nil and c.pos[1] == cursor_row() and c.pos[2] == 39 and c.bg == p.selection
  end),
  vim.inspect({ edge_cell(), cursor_row() })
)
vim.api.nvim_win_set_cursor(panel, { cart + 1, 0 })
t.check(
  "and follows it",
  t.wait(2000, function()
    local c = edge_cell()
    return c ~= nil and c.pos[1] == cursor_row() and c.pos[2] == 39
  end),
  vim.inspect({ edge_cell(), cursor_row() })
)

-- The sides.
local lbar, rbar = t.winbar(left), t.winbar(right)
t.check(
  "the left side is labelled with the branch and its muted icon",
  lbar.text == (" "):rep(10) .. chunk("git.branch")[1] .. "main"
    and lbar.at(10) == "NimbleIconMuted"
    and lbar.at(12) == "NimbleDiffLabel",
  lbar.text
)
t.check(
  "the right side is the working copy, with the amber modified icon",
  rbar.text == (" "):rep(10) .. modified.glyph .. " working copy"
    and rbar.at(10) == "NimbleIconAmber"
    and rbar.at(12) == "NimbleDiffLabel",
  rbar.text
)
t.check("labels in the text colour", t.hex("NimbleDiffLabel") == p.fg)
t.check("absolute numbers only", vim.wo[left].number and not vim.wo[left].relativenumber)
local g = t.gutter(26, left)
t.check("in the 10-cell gutter, no marks", g.text == "    26    ", g.text)
t.check("no current line", not vim.wo[left].cursorline and not vim.wo[right].cursorline)
do
  local from = vim.api.nvim_get_current_win()
  vim.api.nvim_set_current_win(right)
  t.check(
    "in the side with focus, the current line marks its number only: no underline over a change",
    t.wait(1000, function()
      return vim.wo[right].cursorline
    end)
      and vim.wo[right].cursorlineopt == "number"
      and vim.wo[left].cursorlineopt == "number",
    vim.inspect({ vim.wo[right].cursorline, vim.wo[right].cursorlineopt })
  )
  local at = vim.api.nvim_win_get_cursor(right)
  vim.api.nvim_win_set_cursor(right, { 27, 0 })
  local here, other = t.gutter(27, right), t.gutter(25, right)
  t.check(
    "the cursor line's number is the leaf one, on a changed line's background too",
    here.at(5) == "NimbleDiffGutterHere"
      and t.hex("NimbleDiffGutterHere") == p.leaf
      and t.hex("NimbleDiffGutterHere", "bg") == p.bg_deep
      and vim.api.nvim_get_hl(0, { name = "NimbleDiffGutterHere", link = false }).bold
      and other.at(5) == "LineNr",
    tostring(here.at(5)) .. " " .. tostring(other.at(5))
  )
  vim.api.nvim_win_set_cursor(right, { 25, 0 })
  t.check("and the editor's own on an unchanged line", t.gutter(25, right).at(5) == "CursorLineNr")
  vim.api.nvim_win_set_cursor(right, at)
  vim.api.nvim_set_current_win(from)
end
t.check(
  "every change is removed on the left",
  vim.wo[left].winhighlight:find("DiffChange:NimbleDiffRemovedLine", 1, true)
    and vim.wo[left].winhighlight:find("DiffAdd:NimbleDiffRemovedLine", 1, true),
  vim.wo[left].winhighlight
)
t.check(
  "and added on the right",
  vim.wo[right].winhighlight:find("DiffChange:DiffviewDiffAdd,", 1, true)
    and vim.wo[right].winhighlight:find("DiffText:DiffviewDiffAdd,", 1, true),
  vim.wo[right].winhighlight
)
t.check(
  "both on the deep background",
  t.hex("NimbleDiffRemovedLine", "bg") == p.bg_deep and t.hex("DiffviewDiffAdd", "bg") == p.bg_deep
)
t.check("filler hatched", vim.wo[left].fillchars:find("diff:╱", 1, true) ~= nil, vim.wo[left].fillchars)
t.check(
  "in the rule colour on the editor colour",
  t.hex("DiffviewDiffDeleteDim") == p.rule and t.hex("DiffviewDiffDeleteDim", "bg") == p.bg
)
t.check("a rule after the left side", vim.wo[left].fillchars:find("vert:│", 1, true) ~= nil)
t.check("in the rule colour", t.hex("DiffviewWinSeparator") == p.rule and t.hex("DiffviewWinSeparator", "bg") == p.bg)
local removed = t.text_cell(left, 26, 0)
t.check(
  "removed text is red on the deep background, not syntax coloured",
  removed.fg == p.error and removed.bg == p.bg_deep,
  vim.inspect(removed)
)
t.check("lines that did not change keep their colours", t.text_cell(left, 25, 0).fg ~= p.error)
local added = t.text_cell(right, 27, 4)
t.check(
  "added text is green on the deep background",
  added.char == "$" and added.fg == p.leaf and added.bg == p.bg_deep,
  vim.inspect(added)
)
t.check("unchanged lines on the right keep their colours", t.text_cell(right, 25, 0).fg ~= p.leaf)
local changed, plain = t.gutter(27, right), t.gutter(25, right)
t.check(
  "the gutter of a changed line is on its background, the rest on the editor's",
  changed.text == "    27    "
    and changed.at(5) == "NimbleDiffGutter"
    and t.hex("NimbleDiffGutter", "bg") == p.bg_deep
    and t.hex("NimbleDiffGutter") == p.gutter
    and plain.at(5) == "LineNr",
  changed.text .. " " .. tostring(changed.at(5)) .. " " .. tostring(plain.at(5))
)
local view = vim.api.nvim_win_call(left, vim.fn.winsaveview)
t.check("a file that fits shows from its first line", view.topline == 1, vim.inspect(view))
t.check("under a blank row", view.topfill >= 1, vim.inspect(view))
local rview = vim.api.nvim_win_call(right, vim.fn.winsaveview)
t.check("on both sides", rview.topline == 1 and rview.topfill >= 1, vim.inspect(rview))

-- Scrolled away and back, the sides stay level.
vim.api.nvim_set_current_win(right)
vim.cmd('exe "norm! 3\\<C-e>"')
vim.cmd('exe "norm! 5\\<C-y>"')
vim.api.nvim_exec_autocmds("WinScrolled", {})
local function shown(win)
  return vim.api.nvim_win_call(win, function()
    local v = vim.fn.winsaveview()
    return { v.topline, v.topfill - vim.fn.diff_filler(1) }
  end)
end
t.check("back at the top both show the blank row", vim.deep_equal(shown(left), shown(right)), vim.inspect({ shown(left), shown(right) }))

-- The key row while the panel has focus.
local sidebar = require("nimblevim.ui.sidebar")
vim.api.nvim_set_current_win(panel)
t.check(
  "the key row shows in the panel",
  t.wait(1000, function()
    return sidebar.current() == "diffview"
  end),
  sidebar.current()
)
local row = sidebar.text() or ""
t.check(
  "with the panel keys",
  row:find("^   Diff viewer    enter show diff    tab next file    %- stage or unstage    X restore")
    and row:find("g%? all keys   $"),
  row
)
vim.api.nvim_set_current_win(right)
t.check(
  "and goes in a side",
  t.wait(1000, function()
    return sidebar.current() ~= "diffview"
  end)
)
vim.cmd("DiffviewClose")
