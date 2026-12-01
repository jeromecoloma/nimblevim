-- Run with: make test
-- Terminals on the right in the sidebar look (lua/nimblevim/ui/termside.lua), under nvim --clean:
-- the width, the title row above and the blank row below, the window options, focus passing on
-- from those rows, the rows going with the terminal, and :q in the last file window.
local root = vim.fn.getcwd()
vim.opt.rtp:prepend(root)

local function check(name, ok, detail)
  if not ok then
    io.stderr:write("FAIL " .. name .. (detail and (": " .. tostring(detail)) or "") .. "\n")
    os.exit(1)
  end
  io.stdout:write("ok   " .. name .. "\n")
end

local side = require("nimblevim.ui.termside")
vim.o.laststatus = 0
vim.o.cmdheight = 0
-- The screen stays 80x24 under nvim -l.
local cols = vim.o.columns

check("74 cells drawn at 150 columns is a 73 cell window", side.width(74, 150) == 73)
check("64 is 63", side.width(64, 150) == 63)
check("half the screen at 100 columns", side.width(74, 100) == 48, side.width(74, 100))

local code = vim.api.nvim_get_current_win()
local buf = vim.api.nvim_create_buf(false, true)
local win = vim.api.nvim_open_win(buf, false, { split = "right", win = -1, width = 40 })
vim.api.nvim_win_call(win, function()
  vim.fn.jobstart({ "cat" }, { term = true })
end)
side.dress(win, {
  title = "Python REPL",
  meta = function()
    return "python3"
  end,
  panel = 74,
})

check("the window takes the drawn share", vim.api.nvim_win_get_width(win) == side.width(74), vim.api.nvim_win_get_width(win))
check(
  "the file keeps the rest",
  vim.api.nvim_win_get_width(code) == cols - side.width(74) - 1,
  vim.api.nvim_win_get_width(code)
)
local parts = side.parts(win)
check("a title row above and a blank row below", parts and parts.header and parts.footer)
local hbuf = vim.api.nvim_win_get_buf(parts.header)
check(
  "the title row: blank, then the title",
  vim.deep_equal(vim.api.nvim_buf_get_lines(hbuf, 0, -1, false), { "", "Python REPL" })
)
local meta = vim.api.nvim_buf_get_extmarks(hbuf, -1, 0, -1, { details = true, type = "virt_text" })[1]
check("the meta at the right edge", meta and meta[4].virt_text_pos == "right_align")
check("ending 3 cells in", meta and meta[4].virt_text[1][1] == "python3" and meta[4].virt_text[2][1] == "   ")
check("the title is bright and bold", #vim.api.nvim_buf_get_extmarks(hbuf, -1, { 1, 0 }, { 1, -1 }, {}) == 2)
check(
  "the terminal starts on the 4th row: blank, title, band",
  vim.api.nvim_win_get_position(win)[1] == 3,
  vim.api.nvim_win_get_position(win)[1]
)
check(
  "and ends over the blank last row",
  vim.api.nvim_win_get_position(parts.footer)[1] + 1
    == vim.api.nvim_win_get_position(code)[1] + vim.api.nvim_win_get_height(code),
  vim.api.nvim_win_get_position(parts.footer)[1]
)
check("2 cells of padding", vim.wo[win].foldcolumn == "2")
check("no numbers or signs", not vim.wo[win].number and vim.wo[win].signcolumn == "no")
check("deep", vim.wo[win].winhighlight:find("Normal:NimbleList", 1, true) ~= nil)
check("the rows too", vim.wo[parts.header].winhighlight == side.winhighlight)
check("which are not focusable", vim.api.nvim_win_get_config(parts.header).focusable == false)

-- Neovim's own TermOpen handler sets the fold column to 0: the padding comes back.
local buf2 = vim.api.nvim_create_buf(false, true)
vim.api.nvim_win_set_buf(win, buf2)
vim.api.nvim_win_call(win, function()
  vim.fn.jobstart({ "cat" }, { term = true })
end)
check("a new terminal in the window keeps the padding", vim.wo[win].foldcolumn == "2", vim.wo[win].foldcolumn)

-- Focus passes on from the rows.
vim.api.nvim_set_current_win(code)
vim.api.nvim_set_current_win(parts.header)
check("entering the title row from the file lands in the terminal", vim.api.nvim_get_current_win() == win)
vim.api.nvim_set_current_win(parts.footer)
check("from the terminal into the last row, focus goes round", vim.api.nvim_get_current_win() == code)
vim.api.nvim_set_current_win(win)
vim.cmd.wincmd("w")
check("Ctrl-w w from the terminal does not stop on a row", vim.api.nvim_get_current_win() == code)
vim.api.nvim_set_current_win(code)

side.refresh(win)
check("a refresh keeps the title", vim.api.nvim_buf_get_lines(hbuf, 1, 2, false)[1] == "Python REPL")

-- The rows go with the terminal.
vim.api.nvim_win_close(win, true)
check("closing the terminal closes its rows", not vim.api.nvim_win_is_valid(parts.header))
check("both", not vim.api.nvim_win_is_valid(parts.footer))
check("the file has the screen back", vim.api.nvim_win_get_width(code) == vim.o.columns)
check("nothing left dressed", #side.windows() == 0)

-- :q in the last file window takes the terminal column away first.
win = vim.api.nvim_open_win(buf2, false, { split = "right", win = -1 })
side.dress(win, { title = "AI assistant", meta = "claude", panel = 64 })
check("dressed at 64", vim.api.nvim_win_get_width(win) == side.width(64))
vim.api.nvim_exec_autocmds("QuitPre", {})
check("QuitPre in the last file window closes the terminal", not vim.api.nvim_win_is_valid(win))
check("and its rows", #vim.api.nvim_tabpage_list_wins(0) == 1)

-- Not when another file window is open.
vim.cmd.vsplit()
win = vim.api.nvim_open_win(buf2, false, { split = "right", win = -1 })
side.dress(win, { title = "AI assistant", panel = 64 })
vim.api.nvim_exec_autocmds("QuitPre", {})
check("with another file window open, :q leaves it", vim.api.nvim_win_is_valid(win))
local hb = vim.api.nvim_win_get_buf(side.parts(win).header)
check("no meta, no right text", #vim.api.nvim_buf_get_extmarks(hb, -1, 0, -1, { type = "virt_text" }) == 0)

io.stdout:write("PASS termside\n")
vim.cmd("qa!")
