-- Run with: make test
-- The buffer switcher (lua/nimblevim/util/buffers.lua): where it opens over the editor window and
-- how its rows line up, under nvim --clean.
local root = vim.fn.getcwd()
vim.opt.rtp:prepend(root)

local function check(name, ok, detail)
  if not ok then
    io.stderr:write("FAIL " .. name .. (detail and (": " .. tostring(detail)) or "") .. "\n")
    os.exit(1)
  end
  io.stdout:write("ok   " .. name .. "\n")
end

local buffers = require("nimblevim.util.buffers")
local icons = require("nimblevim.ui.icons")
vim.cmd.colorscheme("nimble")
vim.o.columns, vim.o.lines = 200, 40

local dir = vim.fn.tempname()
for _, path in ipairs({ "app/Services/CartService.php", "routes/web.php", "www/index.html" }) do
  vim.fn.mkdir(vim.fs.dirname(dir .. "/" .. path), "p")
  vim.fn.writefile({ "" }, dir .. "/" .. path)
end
vim.cmd.cd(dir)
vim.cmd.edit("app/Services/CartService.php")
vim.cmd.edit("routes/web.php")
vim.cmd.edit("www/index.html")
vim.cmd.buffer(vim.fn.bufnr("routes/web.php"))

-- The frame's outer rectangle (border included) and the window's, in editor cells.
local function placed(win)
  local f = buffers.switcher_frame()
  local top, left = unpack(vim.api.nvim_win_get_position(f.win))
  local info = vim.fn.getwininfo(win)[1]
  return {
    top = top,
    left = left,
    right = left + vim.api.nvim_win_get_width(f.win) + 2,
    bottom = top + vim.api.nvim_win_get_height(f.win) + 2,
    win_left = info.wincol - 1,
    win_right = info.wincol - 1 + info.width,
    win_bottom = info.winrow - 1 + info.winbar + info.height,
  }
end

local win = vim.api.nvim_get_current_win()
buffers.show()
local at = placed(win)
check(
  "at the window's right, " .. buffers.switcher.right .. " cells in",
  at.right + buffers.switcher.right == at.win_right,
  vim.inspect(at)
)
check("the window's last row free under it", at.bottom == at.win_bottom - 1, vim.inspect(at))

local lines = vim.api.nvim_buf_get_lines(buffers.switcher_frame().buf, 0, -1, false)
local function col(line, s)
  return vim.api.nvim_strwidth(line:sub(1, line:find(s, 1, true) - 1))
end
check(
  "the folders line up",
  col(lines[1], "app/") == col(lines[2], "routes") and col(lines[2], "routes") == col(lines[3], "www"),
  vim.inspect(lines)
)
-- The text's last cell, from the left border: lines start with the pad.
local function inner()
  return vim.api.nvim_win_get_width(buffers.switcher_frame().win) - require("nimblevim.ui.frame").pad
end
local widest = math.max(unpack(vim.tbl_map(vim.api.nvim_strwidth, lines)))
check("nothing saved: the widest row ends pad cells from the border", widest == inner(), vim.inspect(lines))

vim.bo[vim.fn.bufnr("www/index.html")].modified = true
buffers.show()
lines = vim.api.nvim_buf_get_lines(buffers.switcher_frame().buf, 0, -1, false)
local dot = icons.get("mark.modified").glyph
check(
  "a file not saved: its dot at the end of the text, two cells after the widest folder",
  vim.endswith(lines[3], dot)
    and vim.api.nvim_strwidth(lines[3]) == inner()
    and vim.api.nvim_strwidth(lines[1]) == inner() - 3,
  vim.inspect(lines)
)
vim.bo[vim.fn.bufnr("www/index.html")].modified = false

-- In a split, over the current window, not the screen.
vim.cmd("rightbelow vsplit")
vim.cmd.wincmd("h")
win = vim.api.nvim_get_current_win()
buffers.show()
at = placed(win)
check(
  "in a split: at the current window's right",
  at.right + buffers.switcher.right == at.win_right and at.left >= at.win_left and at.win_right < vim.o.columns,
  vim.inspect(at)
)

-- A window too narrow for it and its margin: it keeps to the window's left edge.
vim.cmd("vertical resize 30")
buffers.show()
at = placed(win)
check("a narrow window: at its left edge", at.left == at.win_left, vim.inspect(at))
buffers.hide()
