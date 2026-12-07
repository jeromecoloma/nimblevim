local t = require("e2e.helper")

local ok, pending = t.wait_lazy()
t.check("lazy.nvim has nothing left to install", ok, pending)
t.check("noice is running", t.wait(5000, function()
  return require("noice.config").is_running()
end))
vim.o.columns, vim.o.lines = 150, 42

local cmdline = require("nimblevim.ui.cmdline")

-- Types keys and stays in the command line, running each step once its ready() holds; a step
-- checks what it sees and returns the keys to type next. Ctrl-c after the last step or a timeout
-- (Esc fed as keys would run the command).
local function typing(keys, steps)
  local i, since, failed, busy = 1, vim.uv.now(), nil, false
  local function feed(s)
    vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes(s, true, false, true), "m", false)
  end
  local timer = assert(vim.uv.new_timer())
  timer:start(
    100,
    50,
    vim.schedule_wrap(function()
      local step = steps[i]
      if not step or busy then
        return
      end
      busy = true
      local ok_ready, ready = pcall(step.ready)
      if ok_ready and ready then
        i, since = i + 1, vim.uv.now()
        local ok_run, err = pcall(function()
          feed((step.run and step.run() or "") .. (steps[i] and "" or "<C-c>"))
        end)
        if not ok_run then
          failed, i = step.name .. ": " .. tostring(err), #steps + 1
          feed("<C-c>")
        end
      elseif vim.uv.now() - since > 10000 then
        failed, i = step.name .. ": timed out", #steps + 1
        feed("<C-c>")
      end
      busy = false
    end)
  )
  vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes(keys, true, false, true), "mx!", false)
  timer:stop()
  timer:close()
  t.check("command line steps ran", failed == nil, failed)
end

local function row_text()
  local pos = require("noice.ui.cmdline").position
  return pos and vim.api.nvim_buf_get_lines(pos.buf, 0, 1, false)[1], pos and pos.buf
end

local function selected(buf)
  for _, m in ipairs(vim.api.nvim_buf_get_extmarks(buf, require("nimblevim.ui.mark").ns, 0, -1, { details = true })) do
    if m[4].hl_group == "NimbleSelect" then
      return m[2]
    end
  end
end

-- A headless Neovim sends noice no command line or list events (they come with a screen
-- update), so the test types into the real command line and hands noice the events a screen would.
local function show(firstc, text)
  require("noice.ui.cmdline").on_show("cmdline_show", { { 0, text } }, #text, firstc, "", 0, 1)
end
local ITEMS = {
  "tools.diagnostics-list",
  "tools.markdown-render",
  "tools.php-refactor",
  "tools.repl",
  "tools.tag-jump",
  "tools.test",
}
local function menu(selected, col)
  local items = vim.tbl_map(function(word)
    return { word, "", "", "" }
  end, ITEMS)
  require("noice.ui.popupmenu").on_show("popupmenu_show", items, selected, 0, col or #"NimbleOn ", -1)
end

-- A float's screen cell; nui puts a window inside its border's window.
local function screen_pos(win)
  local c = vim.api.nvim_win_get_config(win)
  if c.relative == "win" then
    local row, col = screen_pos(c.win)
    return row + c.row, col + c.col
  end
  return c.row, c.col
end
local function screen_row(win)
  return (screen_pos(win))
end

-- The command line's box: the text window inside the border window noice draws around it; its
-- border's lines, the icon before the command, and where it all sits.
local function box()
  local pos = require("noice.ui.cmdline").position
  if not (pos and pos.win and vim.api.nvim_win_is_valid(pos.win)) then
    return
  end
  local c = vim.api.nvim_win_get_config(pos.win)
  if c.relative ~= "win" then
    return
  end
  local frame = c.win
  local fc = vim.api.nvim_win_get_config(frame)
  local icon
  for _, m in ipairs(vim.api.nvim_buf_get_extmarks(pos.buf, -1, 0, -1, { details = true })) do
    icon = icon or (m[4].virt_text and m[4].virt_text[1])
  end
  local hl = vim.wo[pos.win].winhighlight
  return {
    text = vim.trim(vim.api.nvim_buf_get_lines(pos.buf, 0, 1, false)[1] or ""),
    border = vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(frame), 0, -1, false),
    row = fc.row,
    col = fc.col,
    width = fc.width,
    inner = c.width,
    icon = icon,
    border_hl = hl:match("FloatBorder:([%w_]+)"),
    title_hl = hl:match("FloatTitle:([%w_]+)"),
    -- The command's first cell.
    start = pos.screenpos.col,
  }
end
local function title(b)
  return b and b.border[1] and b.border[1]:gsub("─", ""):match("^╭ (.-) ╮$")
end

-- Any window over the editor on the bottom row.
local function bottom_row_covered()
  for _, w in ipairs(vim.api.nvim_list_wins()) do
    local c = vim.api.nvim_win_get_config(w)
    if c.relative == "editor" then
      local h = c.height + (c.border and 2 or 0)
      if c.row + h > vim.o.lines - 1 then
        return true
      end
    end
  end
  return false
end

local palette = require("nimblevim.theme.palette")
local icons = require("nimblevim.ui.icons")

-- The command line in a box near the top, centred: a rounded border with "Cmdline" in it, the
-- chevron, then the command without its colon; its completion list under the box, the items lined
-- up with the word, the selected row marked, a blank row, and "tab next    enter run" under a rule
-- joined to the border.
local seen = {}
typing(":NimbleOn ", {
  {
    name = "the command line shows",
    ready = function()
      if vim.fn.mode() ~= "c" then
        return false
      end
      show(":", "NimbleOn ")
      return (row_text() or ""):find("NimbleOn", 1, true) and box()
    end,
    run = function()
      seen.box = box()
      seen.bottom = bottom_row_covered()
      menu(0)
    end,
  },
  {
    name = "the completion list shows with an item selected",
    ready = function()
      local win, buf = cmdline.popupmenu_win()
      return win and selected(buf) == 0
    end,
    run = function()
      local win, buf = cmdline.popupmenu_win()
      seen.config = vim.api.nvim_win_get_config(win)
      seen.lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
      seen.hl = vim.wo[win].winhighlight
      seen.joins = {}
      for _, w in ipairs(vim.api.nvim_list_wins()) do
        local c = vim.api.nvim_win_get_config(w)
        if c.relative ~= "" and c.width == 1 and c.height == 1 then
          seen.joins[#seen.joins + 1] = { c.row, c.col, vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(w), 0, 1, false)[1] }
        end
      end
      require("noice.ui.popupmenu").on_select("popupmenu_select", 1)
    end,
  },
  {
    name = "Tab moves the selection",
    ready = function()
      local _, buf = cmdline.popupmenu_win()
      return selected(buf) == 1
    end,
    run = function()
      require("noice.ui.popupmenu").on_hide()
      require("noice.ui.cmdline").on_hide("cmdline_hide", 1)
    end,
  },
})
local b = seen.box
t.check("the box's border is level with the message box's", b.row == 2, b.row)
t.check("centred", b.col == math.floor((vim.o.columns - b.width) / 2), vim.inspect({ b.col, b.width }))
t.check("60 cells inside, then the padding and border", b.inner == 60 and b.width == 64, vim.inspect({ b.inner, b.width }))
t.check("a rounded border with Cmdline in it", title(b) == "Cmdline" and b.border[3]:gsub("─", "") == "╰╯", vim.inspect(b.border))
t.check("the command without its colon", b.text == "NimbleOn", b.text)
local chevron = icons.get("chevron.closed")
t.check("after the chevron", b.icon and b.icon[1] == chevron.glyph, vim.inspect(b.icon))
t.check(
  "the border, title and chevron in the key colour",
  t.hex(b.border_hl) == palette.type and t.hex(b.title_hl) == palette.type and t.hex(b.icon[2]) == palette.type,
  vim.inspect({ t.hex(b.border_hl), t.hex(b.title_hl), t.hex(b.icon[2]) })
)
t.check("on the editor's background", t.hex("NoiceCmdlinePopup", "bg") == palette.bg, t.hex("NoiceCmdlinePopup", "bg"))
t.check("and nothing on the bottom row", vim.o.cmdheight == 0 and not seen.bottom)
local lines, config = seen.lines, seen.config
local n = #lines - 3
t.check("the items, two cells in", lines[1] == "  tools.diagnostics-list" and lines[n] == "  tools.test", lines[1])
t.check("a blank row, then a rule", lines[n + 1] == "" and lines[n + 2]:gsub("─", "") == "", lines[n + 2])
t.check("and the keys", lines[n + 3]:match("^  tab next    enter run%s*$") ~= nil, lines[n + 3])
local rule = config.row + 1 + n + 1
table.sort(seen.joins, function(x, y)
  return x[2] < y[2]
end)
t.check(
  "the rule joins the border",
  vim.deep_equal(seen.joins, { { rule, config.col, "├" }, { rule, config.col + config.width + 1, "┤" } }),
  vim.inspect(seen.joins)
)
t.check("the items line up with the word being completed", config.col + 1 + 2 == b.start + #"NimbleOn ", config.col)
t.check("the list sits just under the box", config.row == b.row + 3, config.row)
t.check("as wide as drawn", config.width == 2 + #"tools.diagnostics-list" + 4, config.width)
t.check(
  "in the frame colours",
  seen.hl:find("Normal:NimbleFrame", 1, true) and seen.hl:find("FloatBorder:NimbleFrameBorder", 1, true),
  seen.hl
)
t.check(
  "the list closes with the command line",
  t.wait(2000, function()
    return cmdline.popupmenu_win() == nil
  end)
)
t.check("and its joins with it", #vim.tbl_filter(function(w)
  local c = vim.api.nvim_win_get_config(w)
  return c.relative ~= "" and c.width == 1 and c.height == 1
end, vim.api.nvim_list_wins()) == 0)

-- The box leaves out "lua " (its title says Lua): the list still lines up with the word.
typing(":lua vim.api.", {
  {
    name = "a Lua line shows with its list",
    ready = function()
      if vim.fn.mode() ~= "c" then
        return false
      end
      show(":", "lua vim.api.")
      local bx = box()
      return bx and bx.text == "vim.api."
    end,
    run = function()
      seen.lua = box()
      menu(0, #"lua vim.api.")
    end,
  },
  {
    name = "its list shows",
    ready = function()
      return cmdline.popupmenu_win()
    end,
    run = function()
      seen.lua_list = vim.api.nvim_win_get_config((cmdline.popupmenu_win()))
      require("noice.ui.popupmenu").on_hide()
      require("noice.ui.cmdline").on_hide("cmdline_hide", 1)
    end,
  },
})
t.check(
  "after a left-out word, the items still line up with the word",
  seen.lua_list and seen.lua_list.col + 1 + 2 == seen.lua.start + #"vim.api.",
  seen.lua_list and vim.inspect({ seen.lua_list.col, seen.lua.start })
)

-- Each kind of command line: its title in the border and its icon, the command after it; a search
-- in the colour of search matches. show() hands noice a line as typed; input() has a prompt.
local KINDS = {
  { "a search", "/", "tea", "Search", "ui.search", "tea", palette.number },
  { "a search up", "?", "tea", "Search up", "ui.search", "tea", palette.number },
  { "Lua", ":", "lua print(1)", "Lua", "file.lua", "print(1)" },
  { "help", ":", "help noice", "Help", "ui.help", "noice" },
  { "a filter", ":", "!ls -la", "Filter", "ui.terminal", "ls -la" },
  { "an expression", "=", "1 + 2", "Expression", "chevron.closed", "1 + 2" },
  { "an input() prompt", "", "lineTotal", "New name", "chevron.closed", "lineTotal", nil, "New name: " },
}
local got = {}
local steps = {}
for i, k in ipairs(KINDS) do
  steps[i] = {
    name = k[1] .. " shows",
    ready = function()
      if vim.fn.mode() ~= "c" then
        return false
      end
      require("noice.ui.cmdline").on_show("cmdline_show", { { 0, k[3] } }, #k[3], k[2], k[8] or "", 0, 1)
      local bx = box()
      return bx and title(bx) == k[4] and bx.text == k[6]
    end,
    run = function()
      got[i] = box()
      require("noice.ui.cmdline").on_hide("cmdline_hide", 1)
    end,
  }
end
typing(":", steps)
for i, k in ipairs(KINDS) do
  local bx, icon = got[i], icons.get(k[5])
  local colour = k[7] or palette.type
  t.check(
    k[1] .. " shows " .. k[4] .. " in the border, its icon, and " .. k[6],
    bx and title(bx) == k[4] and bx.text == k[6] and bx.icon and bx.icon[1] == icon.glyph,
    bx and vim.inspect({ bx.border[1], bx.text, bx.icon })
  )
  t.check(
    "its border, title and icon in " .. colour,
    bx and t.hex(bx.border_hl) == colour and t.hex(bx.title_hl) == colour and t.hex(bx.icon[2]) == colour,
    bx and vim.inspect({ t.hex(bx.border_hl), t.hex(bx.title_hl), t.hex(bx.icon[2]) })
  )
end

-- A long command widens the box up to two cells inside each screen edge.
local long = "echo '" .. string.rep("tea ", 60) .. "'"
typing(":", {
  {
    name = "a long command shows",
    ready = function()
      if vim.fn.mode() ~= "c" then
        return false
      end
      show(":", long)
      local bx = box()
      return bx and bx.width > 64
    end,
    run = function()
      seen.long = box()
      require("noice.ui.cmdline").on_hide("cmdline_hide", 1)
    end,
  },
})
t.check(
  "a long command widens the box to two cells inside each edge",
  seen.long and seen.long.col == 2 and seen.long.width == vim.o.columns - 4,
  seen.long and vim.inspect({ seen.long.col, seen.long.width })
)

-- The message box at the top right: a bold title row, after Nimble Vim's leaf, over the message,
-- which starts with its kind's icon.
local leaf, info = icons.get("ui.nimble_vim"), icons.diagnostic("info")
local function box(text)
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    local b = vim.api.nvim_win_get_buf(win)
    local l = vim.api.nvim_buf_get_lines(b, 0, -1, false)
    if vim.api.nvim_win_get_config(win).relative ~= "" and vim.tbl_contains(l, text) then
      return win, l, b
    end
  end
end
-- The group on row's text from byte col.
local function hl_at(b, row, col)
  for _, m in ipairs(vim.api.nvim_buf_get_extmarks(b, -1, { row, 0 }, { row, -1 }, { details = true })) do
    if m[3] == col and m[4].hl_group then
      return m[4].hl_group
    end
  end
end
local function title_hl(b)
  local line = vim.api.nvim_buf_get_lines(b, 0, 1, false)[1]
  return hl_at(b, 0, vim.startswith(line, leaf.glyph) and #leaf.glyph + 1 or 0)
end
vim.notify("Nimble Vim: tools.test is on")
t.check("a message shows in the box", t.wait(3000, function()
  return box(info.glyph .. " tools.test is on") ~= nil
end))
local win, l, b = box(info.glyph .. " tools.test is on")
t.check(
  "under a title row",
  l[1] == leaf.glyph .. " Nimble Vim" and l[2] == info.glyph .. " tools.test is on",
  vim.inspect(l)
)
t.check("in bold", title_hl(b) == "NimbleFrameTitle", title_hl(b))
t.check("the leaf in leaf green, the info icon in blue", hl_at(b, 0, 0) == leaf.hl and hl_at(b, 1, 0) == info.hl)
local c = vim.api.nvim_win_get_config(win)
local brow, bcol = screen_pos(win)
t.check("its border under the path row, the title under it", brow == 3, brow)
t.check("its border two cells from the right edge", bcol + c.width + 1 + 1 + 2 == vim.o.columns, bcol)
t.check("as wide as drawn", c.width + 2 * 1 + 2 == 36, c.width)
t.check("in the frame colours", vim.wo[win].winhighlight:find("Normal:NimbleFrame", 1, true), vim.wo[win].winhighlight)
require("noice").cmd("dismiss")
vim.api.nvim_echo({ { "nimble boom" } }, true, { err = true })
local err = icons.diagnostic("error")
t.check("an error shows under an Error title, after the error icon", t.wait(3000, function()
  local _, el, eb = box(err.glyph .. " nimble boom")
  return el and el[1] == "Error" and title_hl(eb) == "NimbleFrameError" and hl_at(eb, 1, 0) == err.hl
end))
require("noice").cmd("dismiss")
vim.notify("a plain note")
t.check("a message with no title has no title row", t.wait(3000, function()
  local _, pl = box(info.glyph .. " a plain note")
  return pl and pl[1] == info.glyph .. " a plain note"
end))
local level = require("noice.config").options.format.level.icons
t.check(
  "the last message and the history show the kit's status icons",
  level.error == err.glyph and level.warn == icons.diagnostic("warn").glyph and level.info == info.glyph,
  vim.inspect(level)
)

-- Language server progress is plain text: no spinner and no tick glyph.
local progress = require("noice.config").options.lsp.progress
local function shown(kind)
  local m = require("noice.message")("lsp", "progress")
  m.opts.progress = { client = "intelephense", title = "Indexing", message = "files", percentage = 40, kind = kind }
  return require("noice.text.format").format(m, kind == "end" and progress.format_done or progress.format):content()
end
local running, done = shown("report"), shown("end")
t.check("progress is plain text", not (running .. done):find("[\128-\255]"), running .. " / " .. done)
t.check("and says when it is done", vim.trim(done) == "Indexing intelephense done", done)
