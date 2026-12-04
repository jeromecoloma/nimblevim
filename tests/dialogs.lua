-- Run with: make test
-- The small windows and the floating terminal under nvim --clean: vim.ui.input (Rename) and
-- vim.ui.select (Code actions) in a frame, and util/terminal.lua keeping its shell while hidden.
local root = vim.fn.getcwd()
vim.opt.rtp:prepend(root)

local function check(name, ok, detail)
  if not ok then
    io.stderr:write("FAIL " .. name .. (detail and (": " .. tostring(detail)) or "") .. "\n")
    os.exit(1)
  end
  io.stdout:write("ok   " .. name .. "\n")
end

vim.o.columns, vim.o.lines = 150, 42
vim.o.showmode = false
vim.cmd.colorscheme("nimble")
local input = require("nimblevim.ui.input")
local pick = require("nimblevim.ui.pick")
local sidebar = require("nimblevim.ui.sidebar")
local mark = require("nimblevim.ui.mark")

local function keys(str)
  vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes(str, true, false, true), "xt", false)
end
local function floats()
  return vim.tbl_filter(function(w)
    return vim.api.nvim_win_get_config(w).relative ~= ""
  end, vim.api.nvim_list_wins())
end
local function lines(buf)
  return vim.api.nvim_buf_get_lines(buf, 0, -1, false)
end
local icons = require("nimblevim.ui.icons")
-- The title row starts with the role's icon, in its group, two cells in, and a space.
local function title_icon(buf, name)
  local role = icons.get(name)
  local line = lines(buf)[1] or ""
  local ns = vim.api.nvim_get_namespaces()["nimblevim.frame"]
  local hl
  for _, m in ipairs(vim.api.nvim_buf_get_extmarks(buf, ns, { 0, 2 }, { 0, 2 }, { details = true })) do
    hl = m[4].hl_group
  end
  return vim.startswith(line, "  " .. role.glyph .. " ") and hl == role.hl, line .. " " .. tostring(hl)
end

local mine = function() end
vim.ui.input, vim.ui.select = mine, mine
input.install()
pick.install()
check("a vim.ui.input set by someone else is kept", vim.ui.input == mine and vim.ui.select == mine)
package.loaded["vim.ui"] = nil
vim.ui = require("vim.ui")
input.install()
pick.install()
check("Neovim's own vim.ui.input and select are replaced", vim.ui.input == input.input and vim.ui.select == pick.select)

local edit = vim.api.nvim_get_current_win()
vim.api.nvim_buf_set_lines(0, 0, -1, false, { "local subtotal = 1", "", "", "", "", "", "", "return subtotal" })
vim.api.nvim_win_set_cursor(0, { 8, 7 })

-- Rename: LSP's "New Name: " prompt is the title, the name in the field, in Insert mode.
local got = "unset"
vim.ui.input({ prompt = "New Name: ", default = "subtotal" }, function(text)
  got = text
end)
local field = vim.api.nvim_get_current_win()
local fbuf = vim.api.nvim_get_current_buf()
check("the field is focused", vim.bo[fbuf].filetype == "nimbleinput" and lines(fbuf)[1] == "subtotal")
local fr
for _, w in ipairs(floats()) do
  if vim.bo[vim.api.nvim_win_get_buf(w)].filetype == "nimbleinputframe" then
    fr = w
  end
end
local fb = vim.api.nvim_win_get_buf(fr)
local text = lines(fb)
check("the title is Rename", vim.startswith(text[1], "  " .. icons.get("ui.rename").glyph .. " Rename"), text[1])
check("after the muted rename icon", title_icon(fb, "ui.rename"))
check("the key row says enter rename and esc cancel", text[6]:match("^  enter rename%s+esc cancel  $") ~= nil, text[6])
check("a rule over the key row", text[5] == string.rep("─", 44), text[5])
local fc = vim.api.nvim_win_get_config(fr)
check("46 wide, under the cursor's line", fc.width == 44 and fc.row == 8, vim.inspect(fc))
local wc = vim.api.nvim_win_get_config(field)
check("the field text sits 2 cells into the field", wc.row == fc.row + 3 and wc.col == fc.col + 5, vim.inspect(wc))
check("the field is on the deep background", vim.wo[field].winhighlight:find("Normal:NimbleField", 1, true) ~= nil)
check("a backdrop fades the editor, the rule joins the border", #floats() == 5)
local joined = {}
for _, w in ipairs(floats()) do
  local c = vim.api.nvim_win_get_config(w)
  if c.width == 1 and c.height == 1 then
    joined[#joined + 1] = vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(w), 0, -1, false)[1]
  end
end
table.sort(joined)
check("├ and ┤ over the border at the rule", vim.deep_equal(joined, { "├", "┤" }), vim.inspect(joined))
local blends = vim.tbl_map(function(w)
  return vim.wo[w].winblend
end, floats())
check(
  "the same fade as every window",
  vim.list_contains(blends, require("nimblevim.ui.frame").blend),
  vim.inspect(blends)
)
check("the border on its fill", vim.wo[fr].winhighlight:find("FloatBorder:NimbleFrameBorder,", 1, true) ~= nil, vim.wo[fr].winhighlight)
-- Typed keys run before the pending startinsert in a script: A stands in for it.
keys("A_total<CR>")
vim.wait(200, function()
  return got ~= "unset"
end)
check("enter confirms the text", got == "subtotal_total", got)
check("every window closes", #floats() == 0)
check(
  "back in the window it came from, in Normal mode",
  vim.api.nvim_get_current_win() == edit and vim.fn.mode() == "n"
)
check("with the cursor where it was", vim.deep_equal(vim.api.nvim_win_get_cursor(0), { 8, 7 }))

got = "unset"
vim.ui.input({ prompt = "Abbreviation: " }, function(text)
  got = text
end)
keys("Aul>li<Esc>")
vim.wait(200, function()
  return got ~= "unset"
end)
check("esc in Insert mode cancels at once", got == nil and #floats() == 0)

-- The file tree's prompt: a hint line, at a screen cell, keys on the bottom row, no backdrop.
got = "unset"
local h = input.open({
  title = "Add file",
  default = "app/Services/",
  hint = "End with / to add a folder",
  at = { row = 8, col = 7 },
  width = 50,
  keys = { { "<CR>", "add" }, { "<C-w>", "delete a word" }, { "<Esc>", "cancel", right = true } },
  keys_at = "bottom",
  backdrop = false,
}, function(t)
  got = t
end)
local l = h.frame.layout
check(
  "placed under the given row, the title at the given column",
  l.outer.row == 9 and l.outer.col == 4,
  vim.inspect(l.outer)
)
check("border, title, blank, field, blank, hint, blank, border", l.outer.height == 8, l.outer.height)
check("the hint is muted, under the field", lines(h.frame.buf)[5] == "  End with / to add a folder")
check("no backdrop", h.frame.backdrop == nil)
check(
  "the keys go on the bottom row, the title first",
  sidebar.current() == "input" and sidebar.text():find("Add file", 1, true)
)
check("not inside the frame", l.rule == nil)
keys("ACheckoutService.php<CR>")
vim.wait(200, function()
  return got ~= "unset"
end)
check("the default is kept and added to", got == "app/Services/CheckoutService.php", got)
check("the bottom row goes with it", sidebar.current() == nil)

-- Code actions: numbered, the first selected, digits pick at once.
local items = {
  { title = "Add PHPDoc" },
  { title = "Extract method" },
  { title = "Change visibility to protected" },
  { title = "Extract expression" },
}
local choice, index = "unset", nil
local function choose(item, i)
  choice, index = item, i
end
local opts = {
  prompt = "Code actions:",
  kind = "codeaction",
  format_item = function(a)
    return a.title
  end,
}
local guicursor = vim.o.guicursor
vim.ui.select(items, opts, choose)
check("the list hides the cursor", vim.o.guicursor:find("NimbleCursorHidden", 1, true) ~= nil)
local pwin = vim.api.nvim_get_current_win()
local pbuf = vim.api.nvim_get_current_buf()
text = lines(pbuf)
local glyph = icons.get("ui.code_action").glyph
check(
  "the title and the count",
  text[1]:match("^  " .. glyph .. " Code actions%s+4 of 4$") ~= nil
    and vim.api.nvim_strwidth(text[1]) == 48,
  text[1]
)
check("after the muted code action icon", title_icon(pbuf, "ui.code_action"))
check(
  "numbered rows from the third",
  text[3] == "  1  Add PHPDoc" and text[6] == "  4  Extract expression",
  vim.inspect(text)
)
check("a blank row over the rule", text[7] == "  " and text[8] == string.rep("─", 50))
check("enter apply, 1-4 pick, esc cancel", text[9]:match("^  enter apply    1%-4 pick%s+esc cancel  $") ~= nil, text[9])
check("52 wide, 11 rows", vim.api.nvim_win_get_width(pwin) == 50 and vim.api.nvim_win_get_height(pwin) == 9)
check("its border on its fill", vim.wo[pwin].winhighlight:find("FloatBorder:NimbleFrameBorder,", 1, true) ~= nil)
local function marked()
  local m = vim.api.nvim_buf_get_extmarks(pbuf, mark.ns, 0, -1, { details = true })
  return m[1] and m[1][2] + 1
end
check("the first row is selected", marked() == 3 and vim.api.nvim_win_get_cursor(pwin)[1] == 3)
keys("jj")
check("j moves down", marked() == 5)
keys("kkk")
check("k from the top goes round to the last", marked() == 6)
keys("2")
check("a digit picks at once", choice == items[2] and index == 2 and #floats() == 0)
check("back in the window it came from", vim.api.nvim_get_current_win() == edit)
check("and puts it back", vim.o.guicursor == guicursor)

vim.ui.select(items, opts, choose)
keys("j<CR>")
check("enter picks the selected row", index == 2)
vim.ui.select(items, opts, choose)
keys("<Esc>")
check("esc cancels", choice == nil and index == nil and #floats() == 0)
choice = "unset"
vim.ui.select({}, opts, choose)
check("nothing to pick from: cancelled at once", choice == nil and #floats() == 0)

-- Over another float (the panel): above it, with no backdrop of its own.
local panel = vim.api.nvim_open_win(vim.api.nvim_create_buf(false, true), true, {
  relative = "editor",
  row = 2,
  col = 2,
  width = 60,
  height = 20,
  zindex = 50,
})
h = pick.open({ "a", "b" }, { title = "x" }, choose)
check(
  "a dialog over a float goes above it",
  vim.api.nvim_win_get_config(h.frame.win).zindex == 52 and h.frame.backdrop == nil
)
check("and tells it so", vim.w[h.frame.win].nimble_over == panel)
check("a two-item list says 1-2", lines(h.frame.buf)[7]:find("1-2 pick", 1, true) ~= nil)
keys("q")
check("q cancels, back to the float", vim.api.nvim_get_current_win() == panel)
vim.api.nvim_win_close(panel, true)

-- With a key for each item (phpactor's letters): the keys in place of the numbers, and they pick.
vim.api.nvim_set_current_win(edit)
h = pick.open({ "copy", "inflect", "move" }, { title = "Class", keys = { "c", "i", "j" } }, choose)
text = lines(h.frame.buf)
check("each row starts with its key", text[3] == "  c  copy" and text[5] == "  j  move", vim.inspect(text))
check("a-z pick", text[8]:find("a-z pick", 1, true) ~= nil, text[8])
keys("j")
check("an item's key picks it, even j", choice == "move" and index == 3 and #floats() == 0)

-- The floating terminal: 122 x 32 at 150 x 42, the shell inside the deep box.
local term = require("nimblevim.util.terminal")
vim.api.nvim_set_current_win(edit)
term.toggle()
local tf = term.frame()
check("toggle() opens it", tf ~= nil and term.win() == vim.api.nvim_get_current_win())
l = tf.layout
check(
  "as drawn: rows 5-36, columns 14-135",
  vim.deep_equal({ l.outer.row, l.outer.col, l.outer.width, l.outer.height }, { 5, 14, 122, 32 })
)
text = lines(tf.buf)
check(
  "Terminal and 1 of 1",
  text[1]:match("^  " .. icons.get("ui.terminal").glyph .. " Terminal%s+1 of 1$")
    and vim.api.nvim_strwidth(text[1]) == 118,
  text[1]
)
check("Ctrl-/ hide", vim.trim(text[#text]) == "Ctrl-/ hide", text[#text])
local box = vim.api.nvim_buf_get_extmarks(tf.buf, -1, { 2, 0 }, { 2, -1 }, { details = true })
check("the box starts under the header's blank row", #box > 0 and box[1][4].hl_group == "NimbleTerm", vim.inspect(box))
check("a blank row between the box and the rule", text[#text - 2] == "  " and text[#text - 1]:find("^─"))
local tc = vim.api.nvim_win_get_config(term.win())
check(
  "the shell is 1 row and 3 cells into the box",
  tc.row == 9 and tc.col == 20 and tc.width == 110 and tc.height == 23,
  vim.inspect(tc)
)
local tbuf = term.buf()
check(
  "it runs a shell",
  vim.wait(5000, function()
    return vim.bo[tbuf].buftype == "terminal"
  end)
)
check("on the deep background", vim.wo[term.win()].winhighlight:find("Normal:NimbleTerm", 1, true) ~= nil)
vim.cmd.stopinsert()
term.toggle()
check("toggle() hides it", term.frame() == nil and #floats() == 0 and vim.api.nvim_get_current_win() == edit)
local job = vim.b[tbuf].terminal_job_id
check("the shell keeps running", vim.api.nvim_buf_is_valid(tbuf) and vim.fn.jobwait({ job }, 0)[1] == -1)
term.toggle()
check("toggle() shows the same shell", term.buf() == tbuf and vim.api.nvim_win_get_buf(term.win()) == tbuf)
vim.fn.jobstop(job)
check(
  "when the shell ends, it closes",
  vim.wait(5000, function()
    return term.frame() == nil and term.buf() == nil and not vim.api.nvim_buf_is_valid(tbuf)
  end)
)
vim.cmd.stopinsert()

vim.api.nvim_set_current_win(edit)
term.toggle()
tbuf = term.buf()
vim.wait(5000, function()
  return vim.bo[tbuf].buftype == "terminal"
end)
vim.cmd.stopinsert()
vim.cmd("bdelete! " .. tbuf)
check(
  "deleting the shell's buffer by hand closes the frame at once",
  term.frame() == nil and #floats() == 0 and vim.api.nvim_get_current_win() == edit,
  vim.inspect(floats())
)
term.toggle()
check("and the next toggle() starts a new shell", term.buf() ~= tbuf and term.frame() ~= nil)
vim.fn.jobstop(vim.b[term.buf()].terminal_job_id)
vim.wait(5000, function()
  return term.frame() == nil
end)
vim.cmd.stopinsert()
