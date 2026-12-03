-- Run with: nvim --headless --clean -l tests/core_keys.lua
-- What the core editing keys do to the text, with Nimble Vim's options.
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
vim.env.XDG_STATE_HOME = tmp .. "/state"
vim.g.nimblevim_state_path = tmp .. "/nimble.json"
require("nimblevim.config.options").setup()
-- Keep the system clipboard out of it.
vim.o.clipboard = ""
vim.cmd("winsize 40 20")

local keys = require("nimblevim.keys")
keys.declare("core", require("nimblevim.keys.core"))
keys.apply("core")

local function feed(str)
  vim.api.nvim_feedkeys(vim.keycode(str), "mx", false)
end

-- The mode and the cursor's byte column right after the keys, before feed ends Insert.
local function mode_after(str)
  feed(str .. "<Cmd>let g:after = [mode(), col('.')]<CR>")
  return vim.g.after[1], vim.g.after[2]
end

local function buffer(lines, row, col)
  vim.cmd("enew!")
  vim.bo.bufhidden = "wipe"
  vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
  -- Ends the undo block, so u stops at these lines.
  vim.bo.undolevels = vim.bo.undolevels
  vim.api.nvim_win_set_cursor(0, { row or 1, col or 0 })
end

local function lines()
  return vim.api.nvim_buf_get_lines(0, 0, -1, false)
end

local function same(want)
  return vim.deep_equal(lines(), want), vim.inspect(lines())
end

local function cursor()
  return vim.api.nvim_win_get_cursor(0)
end

-- Visual < and >
buffer({ "a", "b", "c" })
feed("Vj>")
check("visual > indents", same({ "  a", "  b", "c" }))
check("visual > keeps the selection", vim.fn.mode() == "V", vim.fn.mode())
feed(">")
check("visual > again indents the same lines", same({ "    a", "    b", "c" }))
feed("<")
check("visual < unindents", same({ "  a", "  b", "c" }))
check("visual < keeps the selection", vim.fn.mode() == "V", vim.fn.mode())
feed("<Esc>")
check(
  "the kept selection is the same lines",
  vim.fn.line("'<") == 1 and vim.fn.line("'>") == 2,
  vim.fn.line("'<") .. "-" .. vim.fn.line("'>")
)

-- j and k on wrapped text
vim.o.wrap = true
local long = string.rep("x", 100)
buffer({ long, "second", "third", "fourth" })
check("the first line wraps", vim.api.nvim_win_text_height(0, { start_row = 0, end_row = 0 }).all > 1)
feed("j")
check("j moves a screen line on wrapped text", cursor()[1] == 1 and cursor()[2] > 0, vim.inspect(cursor()))
feed("k")
check("k moves back a screen line", cursor()[1] == 1 and cursor()[2] == 0, vim.inspect(cursor()))
feed("1j")
check("1j moves a real line", cursor()[1] == 2, vim.inspect(cursor()))
feed("2j")
check("2j moves two real lines", cursor()[1] == 4, vim.inspect(cursor()))
feed("3k")
check("3k moves three real lines", cursor()[1] == 1, vim.inspect(cursor()))
vim.o.wrap = false
buffer({ "one", "two", "three" })
feed("jj")
check("j without wrap goes down a line", cursor()[1] == 3, vim.inspect(cursor()))
feed("dk")
check("dk still deletes two lines", same({ "one" }))

-- Visual p
buffer({ "keep this", "one two three" }, 1, 0)
feed("yiw")
vim.api.nvim_win_set_cursor(0, { 2, 0 })
feed("viwp")
check("visual p replaces the selection", same({ "keep this", "keep two three" }))
check("the register still holds what was copied", vim.fn.getreg('"') == "keep", vim.fn.getreg('"'))
feed("wviwp")
check("visual p again pastes the same text", same({ "keep this", "keep keep three" }))
feed("$viwp")
check("visual p at the end of the line", same({ "keep this", "keep keep keep" }))
buffer({ "first", "second", "last" }, 1, 0)
feed("yy")
vim.api.nvim_win_set_cursor(0, { 3, 0 })
feed("Vp")
check("visual p over the last line", same({ "first", "second", "first" }))
check("the line register is kept", vim.fn.getreg('"') == "first\n", vim.fn.getreg('"'))

-- q:
buffer({ "x" })
vim.cmd("split")
local wins = #vim.api.nvim_tabpage_list_wins(0)
feed("q:")
check(
  "q: closes the window like :q",
  #vim.api.nvim_tabpage_list_wins(0) == wins - 1,
  #vim.api.nvim_tabpage_list_wins(0)
)
check("q: opens no command-line window", vim.fn.getcmdwintype() == "", vim.fn.getcmdwintype())
vim.cmd("silent! only")

-- Insert Ctrl-l
buffer({ "f(x)" }, 1, 2)
feed("i<C-l>y<Esc>")
check("Ctrl-l steps over the next character", same({ "f(xy)" }))
buffer({ "ab" }, 1, 1)
local mode, col = mode_after("i<C-l>")
check("Ctrl-l before the last character stays in Insert", mode == "i", mode)
check("and steps to the end of the line", col == 3, col)
buffer({ "ab" }, 1, 1)
mode, col = mode_after("a<C-l>")
check("Ctrl-l at the end of the line stays in Insert", mode == "i", mode)
check("and stays at the end", col == 3, col)
buffer({ "ab" }, 1, 1)
feed("i<C-l><C-l>z<Esc>")
check("text typed after Ctrl-l at the end goes at the end", same({ "abz" }))
buffer({ "ab" }, 1, 0)
feed("ix<C-l>y<Esc>")
check("Ctrl-l keeps the insert one change", same({ "xayb" }))
feed("u")
check("one u takes it all back", same({ "ab" }))

-- Normal Ctrl-j
buffer({ "if x then", "  call()", "end" }, 2, 4)
feed("<C-j>")
check("Ctrl-j pushes the text down, keeping its indent", same({ "if x then", "", "  call()", "end" }))
check("the cursor follows the text", cursor()[1] == 3, vim.inspect(cursor()))
check("and stays on the same character", cursor()[2] == 4, vim.inspect(cursor()))
buffer({ "text" }, 1, 2)
feed("<C-j>")
check("Ctrl-j on an unindented line", same({ "", "text" }))
vim.bo.undolevels = vim.bo.undolevels
feed("2<C-j>")
check("2 Ctrl-j pushes it down two lines", same({ "", "", "", "text" }))
check("the cursor follows it", cursor()[1] == 4 and cursor()[2] == 2, vim.inspect(cursor()))
feed("u")
check("one u takes a push back", same({ "", "text" }))
vim.bo.modifiable = false
feed("<C-j>")
check("Ctrl-j leaves a buffer that cannot change alone", same({ "", "text" }))
vim.bo.modifiable = true

-- Normal Ctrl-k
buffer({ "a", "      deep" }, 2, 8)
feed("<C-k>")
check("Ctrl-k removes one indent step", same({ "a", "    deep" }))
feed("<C-k><C-k>")
check("Ctrl-k twice more reaches no indent", same({ "a", "deep" }))
feed("<C-k>")
check("Ctrl-k at no indent joins onto the line above", same({ "adeep" }))
buffer({ "a", "   odd" }, 2, 3)
feed("<C-k>")
check("Ctrl-k on an odd indent lands on the indent step", same({ "a", "  odd" }))
