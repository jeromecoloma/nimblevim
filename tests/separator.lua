-- Run with: make test
-- The column between windows (lua/nimblevim/ui/separator.lua) under nvim --clean: a thin line in
-- the frame line colour on the editor colour between two files (as drawn in Split), the editor
-- colour left of a sidebar that marks its rows in its first column (the outline and the test
-- sidebar, as drawn in Outline and Tests), the bar colour elsewhere.
local root = vim.fn.getcwd()
vim.opt.rtp:prepend(root)

local function check(name, ok, detail)
  if not ok then
    io.stderr:write("FAIL " .. name .. (detail and (": " .. tostring(detail)) or "") .. "\n")
    os.exit(1)
  end
  io.stdout:write("ok   " .. name .. "\n")
end

vim.cmd.colorscheme("nimble")
local function bg(name)
  return ("#%06x"):format(vim.api.nvim_get_hl(0, { name = name, link = false }).bg)
end
check("the open edge is in the editor colour", bg("NimbleOpenEdge") == bg("Normal"), bg("NimbleOpenEdge"))
check("other separators are in the bar colour", bg("WinSeparator") == "#141b27", bg("WinSeparator"))
local fg = ("#%06x"):format(vim.api.nvim_get_hl(0, { name = "NimbleSplitEdge", link = false }).fg)
check(
  "the line between two files is the frame line on the editor colour",
  fg == "#55627a" and bg("NimbleSplitEdge") == bg("Normal"),
  fg
)

local separator = require("nimblevim.ui.separator")
separator.setup()
vim.o.lines, vim.o.columns = 42, 150
local file = vim.api.nvim_get_current_win()
vim.wo[file].winhighlight = "Normal:Normal"
local function settle()
  vim.wait(200, function()
    return false
  end)
end
local function open_edge(win)
  return vim.wo[win].winhighlight:find(separator.entry, 1, true) ~= nil
end
local function line(win)
  return vim.wo[win].winhighlight:find(separator.split_entry, 1, true) ~= nil
    and vim.wo[win].fillchars:find("vert:" .. separator.line, 1, true) ~= nil
end
local function blank(win)
  return not line(win) and vim.wo[win].fillchars:find("vert: ", 1, true) ~= nil
end
vim.go.fillchars = "vert: "

local other = vim.api.nvim_open_win(0, false, { split = "right", win = -1 })
settle()
check("between two files, the line", line(file) and not open_edge(file), vim.wo[file].winhighlight)
check("only in the column of the left one", not line(other), vim.wo[other].winhighlight)
local list_buf = vim.api.nvim_create_buf(false, true)
vim.api.nvim_win_set_buf(other, list_buf)
settle()
check("beside a list, no line", blank(file) and vim.wo[file].winhighlight == "Normal:Normal", vim.wo[file].fillchars)
vim.api.nvim_win_set_buf(other, vim.api.nvim_win_get_buf(file))
settle()
check("a file again, the line again", line(file))
vim.wo[file].diff, vim.wo[other].diff = true, true
settle()
check("not between two diff panes: the diff viewer draws its own", not line(file) and not line(other))
vim.wo[file].diff, vim.wo[other].diff = false, false
vim.api.nvim_win_close(other, true)
settle()
check(
  "closing the split takes the line away",
  blank(file) and vim.wo[file].winhighlight == "Normal:Normal",
  vim.wo[file].fillchars
)

local side_buf = vim.api.nvim_create_buf(false, true)
local side = vim.api.nvim_open_win(side_buf, false, { split = "right", win = -1, width = 40 })
vim.w[side].nimble_open_edge = true
settle()
check("left of the sidebar, the editor colour", open_edge(file), vim.wo[file].winhighlight)
check("the window's own highlights stay", vim.wo[file].winhighlight:find("Normal:Normal", 1, true) == 1)
check("not on the sidebar", not open_edge(side), vim.wo[side].winhighlight)

local below = vim.api.nvim_open_win(0, false, { split = "below", win = file })
settle()
check("a split under the file is next to the sidebar too", open_edge(file) and open_edge(below))
vim.api.nvim_win_close(below, true)

local split = vim.api.nvim_open_win(0, false, { split = "right", win = file })
settle()
check("in a split of files, only the one beside the sidebar", not open_edge(file) and open_edge(split))
check("and the line between the two files", line(file) and not line(split))
vim.api.nvim_win_close(split, true)
settle()
check("closing the split gives it back", open_edge(file), vim.wo[file].winhighlight)

vim.api.nvim_win_close(side, true)
settle()
check("closing the sidebar takes it away", not open_edge(file), vim.wo[file].winhighlight)
check("and keeps the rest", vim.wo[file].winhighlight == "Normal:Normal", vim.wo[file].winhighlight)

vim.cmd("qa!")
