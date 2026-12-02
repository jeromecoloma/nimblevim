-- The AI sidebar as the AiSidebar drawing frames it, for sidekick's terminal and Claude Code's:
-- 64 cells on the right with the separator, the deep background, the title row with the tool on
-- its right, 3 cells of padding and the key row. cat stands in for the AI tools, so no account is
-- used. ai_sidebar.json starts with ai.sidekick and ai.claudecode on.
local t = require("e2e.helper")
local p = require("nimblevim.theme.palette")

vim.o.swapfile = false
vim.o.columns, vim.o.lines = 150, 42
local dir = vim.fs.joinpath(vim.fn.stdpath("cache"), "ai_sidebar")
vim.fn.delete(dir, "rf")
vim.fn.mkdir(dir, "p")
vim.env.TMUX = nil
vim.env.TMUX_TMPDIR = dir
vim.env.CLAUDE_CONFIG_DIR = dir .. "/claude"

t.check("lazy.nvim has nothing left to install", t.wait_lazy(300000))
local side = require("nimblevim.ui.termside")
local sidebar = require("nimblevim.ui.sidebar")

vim.fn.writefile({ "local x = 1" }, dir .. "/sample.lua")
local file = t.edit(dir .. "/sample.lua")
local code = vim.api.nvim_get_current_win()

local function header_text(win)
  local parts = side.parts(win) or {}
  if not parts.header then
    return nil
  end
  local buf = vim.api.nvim_win_get_buf(parts.header)
  local mark = vim.api.nvim_buf_get_extmarks(buf, -1, 0, -1, { details = true, type = "virt_text" })[1]
  return vim.api.nvim_buf_get_lines(buf, 0, -1, false), mark and mark[4].virt_text[1][1]
end

local function frame(name, win, tool)
  t.check(name .. " is a split on the right", vim.api.nvim_win_get_config(win).relative == "")
  t.check(
    name .. " is 63 cells after the separator at column 86",
    vim.api.nvim_win_get_position(win)[2] == 87 and vim.api.nvim_win_get_width(win) == 63,
    vim.inspect({ vim.api.nvim_win_get_position(win), vim.api.nvim_win_get_width(win) })
  )
  local lines, meta = header_text(win)
  local ai = require("nimblevim.ui.icons").get("ui.ai")
  t.check(name .. " has the title row", vim.deep_equal(lines, { "", ai.glyph .. " AI assistant" }), vim.inspect(lines))
  local icon, title = t.cell(2, 89), t.cell(2, 91)
  t.check(
    name .. "'s title: the muted icon 3 cells in, the title after it",
    icon.char == ai.glyph and icon.fg == t.hex("NimbleIconMuted") and title.char == "A" and title.bold,
    vim.inspect({ icon, title })
  )
  t.check(name .. " names the tool on its right", meta == tool, meta)
  t.check(name .. " starts under it", vim.api.nvim_win_get_position(win)[1] == 4, vim.api.nvim_win_get_position(win)[1])
  t.check(name .. " has 2 cells of padding", vim.wo[win].foldcolumn == "2", vim.wo[win].foldcolumn)
  t.check(
    name .. " is on the deep background",
    vim.wo[win].winhighlight:find("Normal:NimbleList", 1, true) ~= nil,
    vim.wo[win].winhighlight
  )
  t.check(
    name .. " shows the key row",
    t.wait(1000, function()
      return (sidebar.text() or ""):find("^   AI assistant    ") ~= nil
    end),
    sidebar.text()
  )
end

-- sidekick, with cat as the tool.
local sk = require("sidekick.config")
sk.cli.mux.enabled = false
sk.cli.tools.fake = { cmd = { "cat" } }

-- Its tool list (space as) has no glyphs: sidekick marks each tool's state with Nerd Font icons.
local function tool_row(state)
  return table.concat(vim.tbl_map(function(part)
    return part[1]
  end, require("sidekick.cli.ui.select").format(state)))
end
local installed = tool_row({ tool = { name = "fake" }, installed = true })
t.check("the tool list shows an installed tool by its name alone", installed == "fake", installed)
local missing = tool_row({ tool = { name = "nope" }, installed = false })
t.check("and a missing one in words", missing == "nope  not installed", missing)

require("sidekick.cli").toggle({ name = "fake", focus = false })
local function sidekick_win()
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if vim.bo[vim.api.nvim_win_get_buf(win)].filetype == "sidekick_terminal" then
      return win
    end
  end
end
t.check("sidekick opens its terminal", t.wait(5000, sidekick_win))
local win = sidekick_win()
frame("sidekick's terminal", win, "fake")
t.check("the deep background is NimbleList", t.hex("NimbleList", "bg") == p.bg_deep)
local row = sidebar.text() or ""
t.check(
  "the key row lists the space a keys",
  row:find("AI assistant    space aa hide    space af send the file    space av send the selection    space ap pick a prompt", 1, true)
    and row:find("space as pick a tool   $"),
  row
)
-- sidekick puts its window options back on each focus change: the padding stays.
vim.api.nvim_set_current_win(win)
vim.cmd.stopinsert()
vim.api.nvim_set_current_win(code)
t.wait(300, function()
  return false
end)
t.check("the padding stays after a focus change", vim.wo[win].foldcolumn == "2", vim.wo[win].foldcolumn)
local parts = side.parts(win)
require("sidekick.cli").hide({ name = "fake" })
t.check(
  "hiding it takes its rows away",
  t.wait(2000, function()
    return not vim.api.nvim_win_is_valid(parts.header) and not vim.api.nvim_win_is_valid(parts.footer)
  end)
)
t.check(
  "and the key row",
  t.wait(1000, function()
    return sidebar.current() ~= "ai"
  end),
  sidebar.current()
)
require("sidekick.cli").close({ name = "fake" })
vim.api.nvim_set_current_buf(file)

-- Claude Code's own terminal, with cat as the program.
vim.cmd("ClaudeCodeStatus")
require("claudecode.terminal").setup(nil, "cat", {})
vim.cmd("ClaudeCode")
local function claude_win()
  for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if vim.bo[vim.api.nvim_win_get_buf(w)].filetype == "claudecode" then
      return w
    end
  end
end
t.check("Claude Code opens its terminal", t.wait(5000, claude_win))
win = claude_win()
frame("Claude Code's terminal", win, "claude")
t.check("its key row is its own", (sidebar.text() or ""):find(":ClaudeCode hide", 1, true) ~= nil, sidebar.text())
vim.cmd("ClaudeCodeStop")
