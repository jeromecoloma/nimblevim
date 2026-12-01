-- The diff viewer as the Diff drawing shows it: the file panel in the sidebar look, a label over
-- each side, every changed line removed on the left and added on the right, the hatched filler,
-- the rule between the sides and the key row. diff.json starts with git.diffview on.
local t = require("e2e.helper")
local p = require("nimblevim.theme.palette")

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

-- The panel: 36 cells with its separator, deep, the sidebar padding and selected row.
t.check("the panel is 35 cells and its separator", vim.api.nvim_win_get_width(panel) == 35)
t.check(
  "the left side starts at column 36, 56 wide, its rule at 92",
  vim.api.nvim_win_get_position(left)[2] == 36 and vim.api.nvim_win_get_width(left) == 56,
  vim.inspect({ vim.api.nvim_win_get_position(left), vim.api.nvim_win_get_width(left) })
)
t.check("the right side starts at column 93", vim.api.nvim_win_get_position(right)[2] == 93)
t.check("the panel has the list look", vim.wo[panel].winhighlight:find("Normal:NimbleList", 1, true) ~= nil)
t.check("a blank row above the first title", vim.wo[panel].winbar == " ")
local pbuf = vim.api.nvim_win_get_buf(panel)
local plines = vim.api.nvim_buf_get_lines(pbuf, 0, -1, false)
local text = table.concat(plines, "\n")
t.check("no icons in the panel", not text:find("[\238\239\240]"), text)
t.check("folders end without a slash", text:find("▾ app/Services\n", 1, true) ~= nil, text)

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

local changes = row_of("^Changes %(")
t.check("Changes is the first line", changes == 0, text)
t.check("with its count on the right", right_text(changes) == "3 files  ", right_text(changes))
t.check("and its (2) hidden", #concealed(changes) == 1)
local staged = row_of("^Staged changes %(")
t.check("Staged shows when empty", staged ~= nil, text)
t.check("with none on the right", right_text(staged) == "none  ", staged and right_text(staged))
local cart = row_of("Cart%.php")
t.check("a file has +added -removed and its status on the right", right_text(cart) == "+3  -2  M  ", right_text(cart))
t.check("and no status column on the left", #concealed(cart) == 2, vim.inspect(marks(cart)))
local long = row_of("ShoppingCartServiceProvider%.php")
local cut = vim.iter(concealed(long)):find(function(d)
  return d.conceal == "…"
end)
local start = cut and vim.iter(vim.api.nvim_buf_get_extmarks(pbuf, list.ns, { long, 0 }, { long, -1 }, { details = true }))
  :find(function(m)
    return m[4].conceal == "…"
  end)[3]
-- 3 cells of padding, then the name up to the "…", 2 cells, "+1  -1  M" and 2 cells: 35.
t.check(
  "a name too long for the panel ends in … two cells before its counts",
  cut and 3 + vim.fn.strdisplaywidth(plines[long + 1]:sub(3, start)) + 1 + 2 + #right_text(long) == 35,
  vim.inspect({ plines[long + 1], start, right_text(long) })
)
t.check("names its folder", t.hex("DiffviewFolderName") == p.func)
t.check("modified in the number colour", t.hex("DiffviewStatusModified") == p.number)

-- The sides.
t.check("the left side is labelled with the branch", t.winbar(left).text == (" "):rep(10) .. "main", t.winbar(left).text)
t.check("the right side is the working copy", t.winbar(right).text == (" "):rep(10) .. "working copy")
t.check("absolute numbers only", vim.wo[left].number and not vim.wo[left].relativenumber)
local g = t.gutter(26, left)
t.check("in the 10-cell gutter, no marks", g.text == "    26    ", g.text)
t.check("no current line", not vim.wo[left].cursorline and not vim.wo[right].cursorline)
t.check(
  "every change is removed on the left",
  vim.wo[left].winhighlight:find("DiffChange:DiffviewDiffAddAsDelete", 1, true)
    and vim.wo[left].winhighlight:find("DiffAdd:DiffviewDiffAddAsDelete", 1, true),
  vim.wo[left].winhighlight
)
t.check(
  "and added on the right",
  vim.wo[right].winhighlight:find("DiffChange:DiffviewDiffAdd,", 1, true)
    and vim.wo[right].winhighlight:find("DiffText:DiffviewDiffAdd,", 1, true),
  vim.wo[right].winhighlight
)
t.check("removed tint", t.hex("DiffviewDiffAddAsDelete", "bg") == p.delete_bg)
t.check("added tint", t.hex("DiffviewDiffAdd", "bg") == p.add_bg)
t.check("filler hatched", vim.wo[left].fillchars:find("diff:╱", 1, true) ~= nil, vim.wo[left].fillchars)
t.check("in the band colour", t.hex("DiffviewDiffDeleteDim") == p.band)
t.check("a rule after the left side", vim.wo[left].fillchars:find("vert:│", 1, true) ~= nil)
t.check("in the rule colour", t.hex("DiffviewWinSeparator") == p.rule and t.hex("DiffviewWinSeparator", "bg") == p.bg)
local removed = t.text_cell(left, 26, 0)
t.check("removed text is red, not syntax coloured", removed.fg == p.error, vim.inspect(removed))
t.check("lines that did not change keep their colours", t.text_cell(left, 25, 0).fg ~= p.error)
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
