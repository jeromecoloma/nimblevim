-- The keys of the small default modules: jump, multi-cursor, outline, copy over SSH, floating
-- terminal, indent text objects, messages and the Option-key twins. Default modules, nimble.json {}.
local t = require("e2e.helper")

local ok, pending = t.wait_lazy(300000)
t.check("lazy.nvim has nothing left to install", ok, pending)
vim.o.swapfile = false
-- Intelephense asks through a prompt once it has activated a licence, and headless nvim cannot answer.
vim.lsp.handlers["window/showMessageRequest"] = function()
  return vim.NIL
end

local dir = vim.fn.stdpath("cache") .. "/extras"
vim.fn.delete(dir, "rf")
vim.fn.mkdir(dir, "p")

local function sample(name, text, row, col)
  local path = dir .. "/" .. name
  vim.fn.writefile(text, path)
  local buf = t.edit(path)
  vim.api.nvim_win_set_cursor(0, { row or 1, col or 0 })
  return buf
end
local function lines()
  return vim.api.nvim_buf_get_lines(0, 0, -1, false)
end
local function cursor()
  return vim.api.nvim_win_get_cursor(0)
end
local function windows(ft)
  return vim.tbl_filter(function(win)
    return vim.bo[vim.api.nvim_win_get_buf(win)].filetype == ft
  end, vim.api.nvim_list_wins())
end

-- editor.jump: s with flash. Some characters, then a label, or enter for the next match on.
sample("jump.txt", { "alpha beta", "gamma delta zeta" })
t.keys("szet<CR>")
t.check("s jumps forward to the characters", vim.deep_equal(cursor(), { 2, 12 }), vim.inspect(cursor()))
t.keys("sbet<CR>")
t.check("and back", vim.deep_equal(cursor(), { 1, 6 }), vim.inspect(cursor()))

-- editor.multicursor: <C-n> starts multicursors.nvim's menu on the word, n adds a cursor on the next
-- match, a change in its change mode lands at every cursor, and Esc leaves the menu.
sample("multi.txt", { "foo x", "foo y", "foo z" })
local function menu_on()
  return package.loaded["hydra"] ~= nil and require("hydra.statusline").is_active()
end
local function selections()
  -- The plugin's namespaces: the main selection's and the others'.
  local ns = vim.api.nvim_get_namespaces()
  return #vim.api.nvim_buf_get_extmarks(0, ns.multicursorsmaincursor, 0, -1, {})
    + #vim.api.nvim_buf_get_extmarks(0, ns.multicursors, 0, -1, {})
end
t.keys("<C-n>")
t.check("<C-n> starts the multi-cursor menu", menu_on())
t.check("on the word", selections() == 1, selections())
t.keys("n")
t.check("n adds a cursor on the next match", selections() == 2, selections())
-- Its keys show in a panel at the right in place of the plugin's own hint, and the last character
-- of each selection is a cursor cell, solid on the main one.
local mc = require("nimblevim.ui.multicursor")
local columns, screen_lines = vim.o.columns, vim.o.lines
vim.o.columns, vim.o.lines = 150, 42
t.check(
  "a panel lists the keys",
  t.wait(2000, function()
    vim.cmd.redraw()
    return mc.panel() and table.concat(vim.api.nvim_buf_get_lines(mc.panel().buf, 0, -1, false)):find("2 selections")
  end)
)
local panel = mc.panel()
local text = panel and vim.api.nvim_buf_get_lines(panel.buf, 0, -1, false) or {}
local icons = require("nimblevim.ui.icons")
local add_icon = icons.heading("Add selections")
t.check(
  "titled with its icon and the count, in sections with heading icons",
  text[1] and text[1]:find("^  " .. icons.get("ui.multi_cursor").glyph .. " Multi%-cursor +2 selections$")
    and add_icon
    and text[3] == "  " .. add_icon.glyph .. " Add selections"
    and text[4] == "    n       find next"
    and text[#text] == "    esc     exit",
  vim.inspect(text)
)
local outer = panel and panel.layout.outer or {}
t.check(
  "3 cells from the right edge, centred top to bottom",
  outer.width == 39 and outer.col == 150 - 39 - 3 and outer.row == math.floor((42 - outer.height) / 2),
  vim.inspect(outer)
)
t.check(
  "over the editor, not focusable and with no dim layer",
  panel and not panel.backdrop and not vim.api.nvim_win_get_config(panel.win).focusable,
  panel and vim.inspect(vim.api.nvim_win_get_config(panel.win))
)
t.check(
  "the plugin's own hint is not shown",
  not vim.iter(vim.api.nvim_list_wins()):any(function(w)
    return vim.bo[vim.api.nvim_win_get_buf(w)].filetype == "hydra_hint"
  end)
)
local cells = mc.cells(0)
table.sort(cells, function(a, b)
  return a.row < b.row
end)
t.check(
  "each selection ends in a cursor cell, the main one solid",
  #cells == 2
    and cells[1].col == 2 and cells[1].end_col == 3 and cells[1].hl == "MultiCursorCursor"
    and cells[2].row == 1 and cells[2].hl == "MultiCursorMainCursor",
  vim.inspect(cells)
)
t.keys("cbar<Esc>")
t.check("a change lands at every cursor", vim.deep_equal(lines(), { "bar x", "bar y", "foo z" }), vim.inspect(lines()))
-- Leaving the change goes back to the menu a moment later.
t.check("and goes back to the menu", t.wait(2000, menu_on))
t.keys("<Esc>")
t.check("Esc leaves the menu", not menu_on() and selections() == 0, selections())
t.check(
  "and closes the panel",
  t.wait(2000, function()
    vim.cmd.redraw()
    return mc.panel() == nil
  end)
)
vim.o.columns, vim.o.lines = columns, screen_lines
t.check(
  "and Esc clears the search highlight again",
  vim.fn.maparg("<Esc>", "n", false, true).desc == "Clear the search highlight"
)
vim.api.nvim_win_set_cursor(0, { 1, 0 })
t.keys("vll<C-n>")
t.check("<C-n> on a selection starts it too", menu_on() and selections() == 1, selections())
t.keys("<Esc>")

-- editor.outline: <leader>o in a Markdown file, whose headings it reads without a server.
sample("outline.md", { "# Title", "", "## Part one", "", "## Part two" })
t.keys("<leader>o")
t.check(
  "<leader>o opens the outline",
  t.wait(5000, function()
    return #windows("Outline") == 1
  end)
)
t.check(
  "the outline lists the headings",
  t.wait(5000, function()
    local win = windows("Outline")[1]
    return win
      and table.concat(vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(win), 0, -1, false)):find("Part two")
  end)
)
vim.cmd.wincmd("p")
t.keys("<leader>o")
t.check("<leader>o again closes it", #windows("Outline") == 0)

-- editor.remote-copy: <leader>y and <leader>yy send OSC 52 through Neovim's own module.
local sent = {}
local osc52 = require("vim.ui.clipboard.osc52")
local copy = osc52.copy
osc52.copy = function(reg)
  return function(text)
    sent[#sent + 1] = { reg = reg, text = table.concat(text, "\n") }
  end
end
sample("copy.txt", { "one two", "three", "four" })
t.keys("<leader>yiw")
t.check("<leader>y takes a motion", sent[1] and sent[1].text == "one" and sent[1].reg == "+", vim.inspect(sent))
t.keys("j<leader>yy")
t.check("<leader>yy copies the line", sent[2] and sent[2].text == "three", vim.inspect(sent))
t.keys("gg2<leader>yy")
t.check("a count copies that many lines", sent[3] and sent[3].text == "one two\nthree", vim.inspect(sent))
t.keys("jvj<leader>y")
t.check("<leader>y copies a selection", sent[4] and sent[4].text == "three\nf", vim.inspect(sent))
t.check("the unnamed register is left alone", vim.fn.getreg('"') ~= "three\nf")
osc52.copy = copy

-- editor.terminal: <leader>/ opens the floating terminal, Ctrl-/ inside hides it.
t.keys("<leader>/")
t.check(
  "<leader>/ opens the floating terminal",
  t.wait(5000, function()
    return #windows("nimbleterminal") == 1
  end)
)
local term = vim.api.nvim_get_current_buf()
t.check("it is a terminal", vim.bo[term].buftype == "terminal")
for _, lhs in ipairs({ "<C-/>", "<C-_>" }) do
  t.check(lhs .. " is mapped in the terminal", vim.fn.maparg(lhs, "t") ~= "")
end
-- Terminal mode cannot be entered from a headless test, so its rhs is typed from Normal mode.
t.keys(vim.fn.maparg("<C-_>", "t"))
t.check(
  "the Ctrl-/ rhs hides it",
  t.wait(5000, function()
    return #windows("nimbleterminal") == 0
  end)
)
t.check("the terminal is kept for next time", vim.api.nvim_buf_is_valid(term))
vim.fn.jobstop(vim.b[term].terminal_job_id)

-- ui.indent: ii and ai select an indent level, with mini.indentscope.
sample("indent.lua", { "local function f()", "  if x then", "    a()", "    b()", "  end", "end" }, 3, 4)
t.keys("yii")
t.check("ii is the indent level", vim.fn.getreg('"') == "    a()\n    b()\n", vim.inspect(vim.fn.getreg('"')))
vim.api.nvim_win_set_cursor(0, { 3, 4 })
t.keys("yai")
t.check(
  "ai adds the lines around it",
  vim.fn.getreg('"') == "  if x then\n    a()\n    b()\n  end\n",
  vim.inspect(vim.fn.getreg('"'))
)
vim.api.nvim_win_set_cursor(0, { 3, 4 })
t.keys("dii")
t.check("dii deletes the level", vim.deep_equal(lines(), { "local function f()", "  if x then", "  end", "end" }))
t.check("one guide, no indent-blankline", package.loaded["ibl"] == nil and package.loaded["mini.indentscope"] ~= nil)

-- ui.messages: noice keeps the messages and pops them up; <leader>nl, nh, na open them, <leader>nd
-- dismisses.
t.check("noice is running", require("noice.config").is_running())
local function shown(text)
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    local buf = vim.api.nvim_win_get_buf(win)
    if text and table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n"):find(text, 1, true) then
      return win
    end
  end
end
local function close_noice()
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    if vim.api.nvim_win_is_valid(win) and vim.bo[vim.api.nvim_win_get_buf(win)].filetype == "noice" then
      pcall(vim.api.nvim_win_close, win, true)
    end
  end
end
vim.notify("nimble message 1")
t.check(
  "a message shows in a popup",
  t.wait(3000, function()
    return shown("nimble message 1") ~= nil
  end)
)
local popup = shown("nimble message 1")
t.check("in noice's own view", popup and vim.bo[vim.api.nvim_win_get_buf(popup)].filetype == "noice")
t.check("nvim-notify is not used", package.loaded["notify"] == nil)
vim.api.nvim_echo({ { "nimble error 1" } }, true, { err = true })
t.check(
  "an error message pops up too",
  t.wait(3000, function()
    return shown("nimble error 1") ~= nil
  end)
)
t.keys("<leader>nd")
t.check(
  "<leader>nd dismisses it",
  t.wait(3000, function()
    return shown("nimble message 1") == nil
  end)
)
for i, lhs in ipairs({ "<leader>nl", "<leader>nh", "<leader>na" }) do
  local text = "nimble message " .. (i + 1)
  vim.notify(text)
  t.keys("<leader>nd")
  t.wait(3000, function()
    return shown(text) == nil
  end)
  t.keys(lhs)
  t.check(
    lhs .. " shows the message again",
    t.wait(3000, function()
      return shown(text) ~= nil
    end)
  )
  close_noice()
  vim.cmd.wincmd("p")
end
-- From inside the popup <leader>nl opens, the other keys leave it before noice runs: noice opens
-- its split from the current window, and the popup's own close then takes the split with it
-- ("Invalid window id"). Headless noice does not close it that way, so the test checks where noice
-- is called from.
local noice_cmd = require("noice").cmd
local from_popup = {}
require("noice").cmd = function(name)
  if vim.bo.filetype == "noice" and vim.api.nvim_win_get_config(0).relative ~= "" then
    from_popup[#from_popup + 1] = name
  end
  return noice_cmd(name)
end
for _, lhs in ipairs({ "<leader>nd", "<leader>na", "<leader>nh" }) do
  vim.notify("nimble message 5")
  t.keys("<leader>nl")
  t.check(
    "<leader>nl opens a popup and goes into it",
    t.wait(3000, function()
      return vim.bo.filetype == "noice" and vim.api.nvim_win_get_config(0).relative ~= ""
    end)
  )
  from_popup = {}
  t.keys(lhs)
  t.check(lhs .. " from the popup leaves it first", #from_popup == 0, table.concat(from_popup, ", "))
  close_noice()
end
require("noice").cmd = noice_cmd
-- The last message is in a window over the editor (NimbleFrame) and confirm prompts keep noice's
-- groups; both take the shared square border, its cells on the window's own fill. nui draws a list
-- border in a window of its own, under the text window; the confirm prompt's title is on its top
-- edge, so the corners, the sides and the cell inside them are checked.
local b = require("nimblevim.ui.frame").border
local function frame_ok(normal, border)
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    local first = vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(win), 0, 1, false)[1] or ""
    if vim.wo[win].winhighlight:find("Normal:" .. normal, 1, true) and vim.startswith(first, b[1]) then
      local r = t.outer(win)
      local r1, c1 = r.row + r.height - 1, r.col + r.width - 1
      local fg, fill = t.hex(border), t.hex(normal, "bg")
      for _, w in ipairs({
        { r.row, r.col, b[1] },
        { r.row, c1, b[3] },
        { r1, c1, b[5] },
        { r1, r.col, b[7] },
        { r.row + 1, r.col, b[8] },
        { r.row + 1, c1, b[4] },
        { r.row + 1, r.col + 1 },
      }) do
        local c = t.cell(w[1], w[2])
        if not c or c.bg ~= fill or (w[3] and (c.char ~= w[3] or c.fg ~= fg)) then
          return false, vim.inspect({ row = w[1], col = w[2], want = { w[3], fg, fill }, got = c })
        end
      end
      return true
    end
  end
  return false, "no " .. normal .. " window with a square border"
end
-- It fits on the screen whatever the text's length, the text two cells in from the border, and
-- shows the message alone: no event name ("msg_show") and no time.
local function last_message(text)
  vim.api.nvim_echo({ { text } }, true, {})
  t.keys("<leader>nl")
  t.wait(3000, function()
    return vim.bo.filetype == "noice" and vim.api.nvim_win_get_config(0).relative ~= ""
  end)
  local shown = table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), "\n")
  local inner = vim.api.nvim_win_get_position(0)
  local ok, why = frame_ok("NimbleFrame", "NimbleFrameBorder")
  local r = { row = -1, col = -1, width = 0, height = 0 }
  for _, w in ipairs(vim.api.nvim_list_wins()) do
    local first = vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(w), 0, 1, false)[1] or ""
    if vim.wo[w].winhighlight:find("Normal:NimbleFrame", 1, true) and vim.startswith(first, b[1]) then
      r = t.outer(w)
    end
  end
  close_noice()
  vim.cmd.wincmd("p")
  return r, inner, shown, ok, why
end
local columns = vim.o.columns
vim.o.columns = 120
for _, text in ipairs({ "nimble message 6", ("nimble long message "):rep(12) }) do
  local r, inner, shown, ok, why = last_message(text)
  local label = #text > 20 and "a long last message" or "the last message"
  t.check(label .. " has the square border on the window fill", ok, why)
  t.check(
    label .. " fits inside the screen",
    r.col >= 1 and r.col + r.width <= vim.o.columns - 1,
    vim.inspect({ outer = r, columns = vim.o.columns })
  )
  t.check(label .. " has its text two cells in from the border", inner[2] - r.col == 3, vim.inspect({ r, inner }))
  t.check(
    label .. " shows the message without the event name or the time",
    shown:find("nimble", 1, true) and not shown:find("msg_show", 1, true) and not shown:find("%d%d:%d%d:%d%d"),
    shown
  )
end
vim.o.columns = columns
-- Headless, confirm() does not wait for a key, so noice is handed the two events a real prompt
-- sends it: the message, then the prompt line.
require("noice.ui.msg").on_show("msg_show", "confirm", { { 0, "Save changes?\n" } }, false)
require("noice.ui.cmdline").on_show("cmdline_show", {}, 0, "", "[Y]es, (N)o, (C)ancel: ", 0, 1)
t.wait(3000, function()
  return (frame_ok("NoiceConfirm", "NoiceConfirmBorder"))
end)
t.check("the confirm prompt has the square border on its fill", frame_ok("NoiceConfirm", "NoiceConfirmBorder"))
require("noice.ui.cmdline").on_hide("cmdline_hide", 1)
-- The search count beside the line goes when H switches the highlight off, and Esc still clears a
-- later count once H has switched it back on.
local function count_shown()
  return require("nimblevim.ui.search_count").text() ~= nil
end
vim.cmd("silent! %bwipeout!")
sample("count.txt", { "tea one", "tea two", "tea three" })
t.keys("/tea<cr>")
t.check("a search shows its count", t.wait(3000, count_shown))
t.check(
  "and noice adds no count of its own",
  not vim.iter(vim.api.nvim_buf_get_extmarks(0, require("noice.config").ns, 0, -1, { details = true })):any(
    function(mark)
      return mark[4].virt_text ~= nil
    end
  )
)
t.keys("H")
t.check(
  "H takes the count away with the highlight",
  t.wait(3000, function()
    return not count_shown()
  end)
)
t.keys("n")
t.wait(3000, count_shown)
t.keys("H")
t.keys("<Esc>")
t.check(
  "Esc clears the count after H is on again",
  t.wait(3000, function()
    return not count_shown()
  end)
)

-- keys.mac-option: the Option twins run what their partners run. It maps them on a Mac or over SSH
-- (tests/clash.lua fakes both); this real start has the machine's own, so it checks the one it has.
local function set(name)
  return (vim.env[name] or "") ~= ""
end
if not (vim.fn.has("mac") == 1 or set("SSH_CONNECTION") or set("SSH_CLIENT") or set("SSH_TTY")) then
  local typed =
    vim.iter({ "Ï", "∏", "¨", "€", "¡", "™", "£", "¢", "∞", "§", "¶", "•", "ª", "º", "”", "’" })
  local mapped = typed:find(function(ch)
    return vim.fn.maparg(ch, "n") ~= "" or vim.fn.maparg(ch, "i") ~= ""
  end)
  t.check("off a Mac and SSH no Option character is mapped", mapped == nil, mapped)
  local desc = require("nimblevim.modules").get("keys.mac-option").desc
  t.check("and the module says why", desc == "Mac or SSH from a Mac only: maps nothing on this system", desc)
  return
end
vim.cmd("silent! %bwipeout!")
local one = sample("one.txt", { "1" })
local two = sample("two.txt", { "2" })
vim.cmd.redrawtabline()
t.keys("¡")
t.check("Option+1 goes to buffer 1", vim.api.nvim_get_current_buf() == one, vim.api.nvim_buf_get_name(0))
t.keys("º")
t.check("Option+0 goes to the last buffer", vim.api.nvim_get_current_buf() == two, vim.api.nvim_buf_get_name(0))
t.keys("¡i™<Esc>")
t.check("Option+2 works in Insert mode too", vim.api.nvim_get_current_buf() == two, vim.api.nvim_buf_get_name(0))
t.keys("”")
t.check("Shift+Option+[ goes to the previous buffer", vim.api.nvim_get_current_buf() == one)
t.keys("’")
t.check("Shift+Option+] goes to the next buffer", vim.api.nvim_get_current_buf() == two)
local function picker_title()
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.bo[buf].filetype == "TelescopePrompt" then
      local p = require("telescope.actions.state").get_current_picker(buf)
      return p and p.prompt_title, buf
    end
  end
end
-- The functions list reads the PHP parser, which lang.php installs; Lua's comes with lang.lua in step 4.
vim.fn.writefile({ "<?php", "", "function hello()", "{", "}" }, dir .. "/hello.php")
t.check(
  "the PHP parser is installed",
  t.wait(300000, function()
    local have = require("nvim-treesitter").get_installed("parsers")
    return vim.list_contains(have, "php") and vim.list_contains(have, "php_only")
  end, 500)
)
for _, case in ipairs({
  { "∏", "Shift+Option+P lists the buffers", "Open buffers" },
  { "¨", "Shift+Option+U lists recent files", "Recent files" },
  { "€", "Shift+Option+2 lists the functions", "Functions", "hello.php" },
  { "Ï", "Shift+Option+F searches text", "Search text in files" },
}) do
  t.edit(dir .. "/" .. (case[4] or "one.txt"))
  -- Pressed again while a server that has just attached has no symbols to give yet.
  local opened = t.wait(30000, function()
    t.keys(case[1])
    return t.wait(2000, function()
      return picker_title() == case[3]
    end)
  end, 100)
  t.check(case[2], opened, picker_title())
  t.keys("<Ignore>")
  local _, prompt = picker_title()
  require("telescope.actions").close(prompt)
end
