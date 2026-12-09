-- The look modules: each switches on mid-session with :NimbleOn and shows, then a fresh start
-- (a second nvim on the same root) shows them from startup. look.json starts them off, and git.signs
-- and ui.messages off, so the status line parts that read them must cope.

-- What a screen shows, read by the test and by the second nvim alike.
local function topbar()
  return vim.o.tabline ~= "" and vim.api.nvim_eval_statusline(vim.o.tabline, { use_tabline = true }).str or ""
end

local function winbar()
  local win = vim.api.nvim_get_current_win()
  local bar = vim.wo[win].winbar
  return bar ~= "" and vim.api.nvim_eval_statusline(bar, { winid = win, use_winbar = true }).str or ""
end

local function hl_groups(buf)
  local out = {}
  for _, m in ipairs(vim.api.nvim_buf_get_extmarks(buf, -1, 0, -1, { details = true })) do
    if m[4].hl_group then
      out[#out + 1] = m[4].hl_group
    end
    for _, chunk in ipairs(m[4].virt_text or {}) do
      if type(chunk[2]) == "string" then
        out[#out + 1] = chunk[2]
      end
    end
  end
  return out
end

local function has_group(buf, pattern)
  return vim.iter(hl_groups(buf)):any(function(g)
    return g:lower():find(pattern) ~= nil
  end)
end

local function start_buf()
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    local buf = vim.api.nvim_win_get_buf(win)
    if vim.bo[buf].filetype == "nimblestart" then
      return buf
    end
  end
end

local function start_lines()
  local buf = start_buf()
  return buf and vim.api.nvim_buf_get_lines(buf, 0, -1, false)
end

-- The start screen at a screen size: its text, its window's height and the highlight group of each
-- line's first mark.
local function start_at(columns, lines)
  vim.o.columns, vim.o.lines = columns, lines
  local buf = start_buf()
  require("nimblevim.modules").get("ui.dashboard").render(buf)
  local groups = {}
  for _, m in ipairs(vim.api.nvim_buf_get_extmarks(buf, -1, 0, -1, { details = true })) do
    groups[tostring(m[2] + 1)] = groups[tostring(m[2] + 1)] or m[4].hl_group
  end
  local height = vim.api.nvim_win_get_height(vim.fn.bufwinid(buf))
  return { text = table.concat(start_lines(), "\n"), height = height, groups = groups }
end

-- The second nvim: report what it shows and quit.
if vim.env.LOOK_PROBE_OUT then
  vim.api.nvim_exec_autocmds("UIEnter", { modeline = false })
  vim.wait(10000, function()
    return vim.g.did_very_lazy
  end)
  local buf = vim.api.nvim_get_current_buf()
  local file = vim.api.nvim_buf_get_name(buf) ~= ""
  if file then
    vim.wait(5000, function()
      return topbar():find("probe.lua", 1, true)
        and winbar():find("probe.lua", 1, true)
        and has_group(buf, "ff0000")
        and has_group(buf, "^rainbow")
    end)
  end
  local shown = start_lines()
  local sizes, leaf, top = vim.NIL, vim.NIL, vim.NIL
  if shown then
    local hl = vim.api.nvim_get_hl(0, { name = "NimbleStartLeaf", link = false })
    leaf = hl.fg and ("#%06x"):format(hl.fg) or vim.NIL
    vim.wait(200)
    top = {
      showtabline = vim.o.showtabline,
      cursor = vim.o.guicursor:find("NimbleStartCursor", 1, true) ~= nil,
      number = vim.wo.number,
    }
    sizes = {
      full = start_at(150, 42),
      short = start_at(100, 30),
      tiny = start_at(80, 16),
      narrow = start_at(50, 45),
    }
    vim.cmd("enew")
    vim.wait(200)
    top.after = vim.o.showtabline
    top.cursor_after = vim.o.guicursor:find("NimbleStartCursor", 1, true) ~= nil
  end
  vim.fn.writefile({
    vim.json.encode({
      start = shown and table.concat(shown, "\n") or vim.NIL,
      sizes = sizes,
      leaf = leaf,
      top = top,
      colors = vim.g.colors_name,
      bar = topbar(),
      winbar = winbar(),
      colour = file and has_group(buf, "ff0000"),
      rainbow = file and has_group(buf, "^rainbow"),
      laststatus = vim.o.laststatus,
    }),
  }, vim.env.LOOK_PROBE_OUT)
  vim.cmd("qall!")
  return
end

local t = require("e2e.helper")
local Config = require("lazy.core.config")
local modules = require("nimblevim.modules")

vim.o.swapfile = false
local messages = {}
local notify = vim.notify
vim.notify = function(msg, ...)
  messages[#messages + 1] = msg
  return notify(msg, ...)
end

t.check("lazy.nvim has nothing left to install", t.wait_lazy(300000))

local LOOK = {
  "ui.statusline",
  "ui.dashboard",
  "ui.breadcrumbs",
  "ui.scrollbar",
  "ui.colorizer",
  "ui.rainbow",
  "ui.illuminate",
}
local PLUGINS = {
  ["ui.dashboard"] = "nimblevim-start",
  ["ui.breadcrumbs"] = "dropbar.nvim",
  ["ui.scrollbar"] = "nvim-scrollbar",
  ["ui.colorizer"] = "nvim-colorizer.lua",
  ["ui.rainbow"] = "rainbow-delimiters.nvim",
  ["ui.illuminate"] = "vim-illuminate",
}
for _, id in ipairs(LOOK) do
  t.check(id .. " is off at start", not modules.running(id) and Config.plugins[PLUGINS[id]] == nil)
end
t.check("no start screen while ui.dashboard is off", start_lines() == nil)

local dir = vim.fs.joinpath(vim.fn.stdpath("cache"), "look")
vim.fn.delete(dir, "rf")
vim.fn.mkdir(dir, "p")
local code = dir .. "/probe.lua"
local lines = {
  "local word = 1",
  "local red = '#ff0000' .. word",
  "local t = { a = { b = (word + 2) } }",
  "return word + #red",
}
for i = 1, 200 do
  lines[#lines + 1] = "-- " .. i
end
vim.fn.writefile(lines, code)
local buf = t.edit(code)
local win = vim.api.nvim_get_current_win()
t.check("probe.lua is lua", vim.bo.filetype == "lua", vim.bo.filetype)
t.check(
  "no colour, rainbow or bar before",
  not has_group(buf, "ff0000") and not has_group(buf, "^rainbow") and winbar() == ""
)

local function on(id)
  vim.cmd("NimbleOn " .. id)
  t.check(
    ":NimbleOn " .. id .. " finishes live",
    vim.list_contains(messages, "Nimble Vim: " .. id .. " is on"),
    vim.inspect(messages)
  )
  if PLUGINS[id] then
    t.check(PLUGINS[id] .. " is loaded", (Config.plugins[PLUGINS[id]] or { _ = {} })._.loaded ~= nil)
  end
end

t.check(
  "with ui.statusline off the top bar shows the files and no mode",
  topbar():find("probe.lua", 1, true) and not vim.startswith(topbar(), "  N  "),
  topbar()
)
on("ui.statusline")
t.check(
  "the top bar shows the mode and the file",
  t.wait(3000, function()
    local s = topbar()
    return vim.startswith(s, "  N  ") and s:find("probe.lua", 1, true)
  end),
  topbar()
)
t.check("no plugin draws a status line", vim.o.laststatus == 0 and vim.go.statusline == " ", vim.go.statusline)

on("ui.breadcrumbs")
t.check(
  "the winbar shows breadcrumbs",
  t.wait(3000, function()
    return winbar():find("probe.lua", 1, true)
  end),
  winbar()
)

on("ui.colorizer")
t.check(
  "#ff0000 gets a colour",
  t.wait(3000, function()
    return has_group(buf, "ff0000")
  end),
  vim.inspect(hl_groups(buf))
)
local swatch = vim.iter(vim.api.nvim_buf_get_extmarks(buf, -1, 0, -1, { details = true })):find(function(m)
  local chunk = (m[4].virt_text or {})[1]
  return chunk and type(chunk[2]) == "string" and chunk[2]:lower():find("ff0000") ~= nil
end)
local chunk = swatch and swatch[4].virt_text[1] or {}
local swatch_fg = chunk[2] and vim.api.nvim_get_hl(0, { name = chunk[2], link = false }).fg
local palette = require("nimblevim.theme.palette")
t.check(
  "a swatch in its colour just before the value, the text left as it is",
  swatch
    and swatch[2] == 1
    and swatch[3] == lines[2]:find("#", 1, true) - 1
    and swatch[4].virt_text_pos == "inline"
    and vim.startswith(chunk[1], require("nimblevim.ui.icons").get("markdown.swatch").glyph)
    and swatch_fg == 0xff0000
    and not vim.iter(vim.api.nvim_buf_get_extmarks(buf, -1, 0, -1, { details = true })):any(function(m)
      return (m[4].hl_group or ""):lower():find("ff0000") ~= nil
    end),
  vim.inspect(swatch)
)
local notes = dir .. "/notes.md"
vim.fn.writefile({ "Red is #ff0000." }, notes)
local md = t.edit(notes)
local md_swatch
t.wait(3000, function()
  md_swatch = vim.iter(vim.api.nvim_buf_get_extmarks(md, -1, 0, -1, { details = true })):find(function(m)
    local chunk = (m[4].virt_text or {})[1]
    return chunk and type(chunk[2]) == "string" and chunk[2]:lower():find("ff0000") ~= nil
  end)
  return md_swatch
end)
t.check(
  "in Markdown too, a swatch before the value and no background behind it",
  md_swatch
    and md_swatch[4].virt_text_pos == "inline"
    and not vim.iter(vim.api.nvim_buf_get_extmarks(md, -1, 0, -1, { details = true })):any(function(m)
      return (m[4].hl_group or ""):lower():find("ff0000") ~= nil
    end),
  md_swatch and vim.inspect(md_swatch)
)
vim.api.nvim_win_set_buf(win, buf)

on("ui.rainbow")
t.check(
  "brackets get rainbow colours",
  t.wait(3000, function()
    return has_group(buf, "^rainbowdelimiter")
  end),
  vim.inspect(hl_groups(buf))
)

on("ui.scrollbar")
local function scrollbar_float()
  for _, w in ipairs(vim.api.nvim_list_wins()) do
    local name = vim.api.nvim_buf_get_name(vim.api.nvim_win_get_buf(w))
    if name:find("scrollbar://source/" .. win .. "/", 1, true) and vim.api.nvim_win_get_config(w).relative ~= "" then
      return w
    end
  end
end
t.check(
  "the window gets a scrollbar",
  t.wait(3000, function()
    vim.api.nvim_exec_autocmds("WinScrolled", { pattern = tostring(win), modeline = false })
    return scrollbar_float()
  end)
)
-- As drawn: no track, so the column keeps the background of the window under it (no strip of the
-- bar colour beside the code), the thumb on the selection colour, a search match in the number
-- colour, and diagnostics in their own colours, not the faded tint of their text.
local function bar_hl(name, key)
  local value = vim.api.nvim_get_hl(0, { name = name, link = false })[key]
  return value and ("#%06x"):format(value)
end
local bar_win = scrollbar_float()
t.check(
  "no track: the cells without a thumb or a mark show the window below",
  vim.wo[bar_win].winblend > 0
    and vim.api.nvim_get_hl(0, { name = "ScrollbarBase", link = false }).blend == 100
    and vim.api.nvim_get_hl(0, { name = "ScrollbarBase", link = false }).bg == nil,
  vim.inspect(vim.api.nvim_get_hl(0, { name = "ScrollbarBase", link = false }))
)
t.check(
  "the thumb is the selection colour, not mixed with the window below",
  bar_hl("ScrollbarThumb", "bg") == palette.selection
    and (vim.api.nvim_get_hl(0, { name = "ScrollbarThumb", link = false }).blend or 0) == 0,
  vim.inspect(vim.api.nvim_get_hl(0, { name = "ScrollbarThumb", link = false }))
)
t.check(
  "a match is in the number colour",
  bar_hl("ScrollbarSearch", "fg") == palette.number,
  bar_hl("ScrollbarSearch", "fg")
)
t.check(
  "an error is in the error colour",
  bar_hl("ScrollbarError", "fg") == palette.error,
  bar_hl("ScrollbarError", "fg")
)

-- A mark sits on the background of its row: on the current line, the band, not the editor colour
-- behind its glyph. Read from the scrollbar's own grid (the grid other than the editor's that holds
-- the scrollbar's rows), and the current line put on the row a mark is drawn on, whichever line
-- the scrollbar gave it.
local function bar_rows(bw)
  local rows = {}
  for _, m in ipairs(vim.api.nvim_buf_get_extmarks(vim.api.nvim_win_get_buf(bw), -1, 0, -1, { details = true })) do
    if m[4].virt_text and m[4].virt_text_pos == "overlay" then
      rows[m[2]] = table.concat(vim.tbl_map(function(c)
        return c[1]
      end, m[4].virt_text))
    end
  end
  return rows
end
local function bar_grid(bw)
  local want = bar_rows(bw)
  for g = 2, 400 do
    if
      pcall(vim.api.nvim__inspect_cell, g, 0, 0)
      and next(want)
      and vim.iter(pairs(want)):all(function(row, text)
        return vim.api.nvim__inspect_cell(g, row, 0)[1] == text
      end)
    then
      return g
    end
  end
end
local function bar_cell(row)
  vim.cmd.redraw()
  local bw = scrollbar_float()
  local g = bw and bar_grid(bw)
  local cell = g and vim.api.nvim__inspect_cell(g, row, 0)
  return cell and {
    char = cell[1],
    fg = cell[2].foreground and ("#%06x"):format(cell[2].foreground),
    bg = cell[2].background and ("#%06x"):format(cell[2].background),
  }
end
local short = dir .. "/short.lua"
local short_lines = {}
for i = 1, 15 do
  short_lines[i] = "local x" .. i .. " = " .. i
end
vim.fn.writefile(short_lines, short)
local sbuf = t.edit(short)
local marks_ns = vim.api.nvim_create_namespace("look.marks")
vim.diagnostic.set(marks_ns, sbuf, {
  { lnum = 3, col = 0, message = "one", severity = vim.diagnostic.severity.ERROR },
  { lnum = 10, col = 0, message = "two", severity = vim.diagnostic.severity.ERROR },
})
local marks = {}
t.wait(3000, function()
  vim.api.nvim_exec_autocmds("WinScrolled", { pattern = tostring(win), modeline = false })
  local bw = scrollbar_float()
  marks = {}
  for row, text in pairs(bw and bar_rows(bw) or {}) do
    if vim.trim(text) ~= "" then
      table.insert(marks, { row = row, text = text })
    end
  end
  table.sort(marks, function(a, b)
    return a.row < b.row
  end)
  return #marks == 2
end)
t.check("the scrollbar marks both errors", #marks == 2, vim.inspect(marks))
-- The line drawn on a scrollbar row.
local function line_on(row)
  vim.cmd.redraw()
  local top = vim.api.nvim_win_get_position(scrollbar_float())[1]
  for lnum = 1, #short_lines do
    if vim.fn.screenpos(win, lnum, 1).row - 1 == top + row then
      return lnum
    end
  end
end
local first, second = marks[1] or { row = -1 }, marks[2] or { row = -1 }
-- With the blank row above the first line (ui/gap.lua), as on every file with a path row.
t.check(
  "each mark is level with its line, below the blank row over the first line",
  vim.fn.winsaveview().topfill == 1 and line_on(first.row) == 4 and line_on(second.row) == 11,
  vim.inspect({ topfill = vim.fn.winsaveview().topfill, first = line_on(first.row), second = line_on(second.row) })
)
vim.api.nvim_win_set_cursor(win, { line_on(first.row) or 1, 0 })
local c = bar_cell(first.row)
t.check("an error mark on the current line is on the band", c and c.bg == palette.band, vim.inspect(c))
t.check(
  "in its own colour and glyph",
  c and c.fg == palette.error and c.char == first.text,
  vim.inspect({ c, first })
)
c = bar_cell(second.row)
t.check("one on another line is not", c and c.bg ~= palette.band and c.fg == palette.error, vim.inspect(c))
vim.api.nvim_win_set_cursor(win, { line_on(second.row) or 1, 0 })
local now, before = bar_cell(second.row), bar_cell(first.row)
t.check(
  "the band moves with the cursor, in the same redraw",
  now and before and now.bg == palette.band and before.bg ~= palette.band,
  vim.inspect({ now, before })
)
vim.diagnostic.reset(marks_ns, sbuf)
vim.api.nvim_win_set_buf(win, buf)

-- vim-illuminate asks the language server for the other places of the word, so a small server in
-- this nvim answers.
local asked = 0
local function server(dispatchers)
  local closing, id = false, 0
  local function reply(callback, result)
    vim.schedule(function()
      callback(nil, result)
    end)
  end
  return {
    request = function(method, _, callback)
      if method == "initialize" then
        reply(callback, { capabilities = { documentHighlightProvider = true } })
      elseif method == "textDocument/documentHighlight" then
        asked = asked + 1
        local out = {}
        for row = 0, 3 do
          local col = lines[row + 1]:find("word", 1, true) - 1
          out[#out + 1] =
            { range = { start = { line = row, character = col }, ["end"] = { line = row, character = col + 4 } } }
        end
        reply(callback, out)
      else
        reply(callback, vim.NIL)
      end
      id = id + 1
      return true, id
    end,
    notify = function(method)
      if method == "exit" then
        closing = true
        dispatchers.on_exit(0, 15)
      end
      return true
    end,
    is_closing = function()
      return closing
    end,
    terminate = function()
      closing = true
    end,
  }
end
local client = vim.lsp.start({ name = "look-words", cmd = server, root_dir = dir }, { bufnr = buf })
t.check("the word server attaches", client and t.wait(3000, function()
  return #vim.lsp.get_clients({ bufnr = buf, name = "look-words" }) == 1
end))

on("ui.illuminate")
local ns = vim.api.nvim_create_namespace("illuminate.highlight")
vim.api.nvim_win_set_cursor(win, { 1, 7 })
-- One move: each CursorMoved starts the 1 second delay again.
vim.api.nvim_exec_autocmds("CursorMoved", { modeline = false })
t.check(
  "the word under the cursor is highlighted elsewhere",
  t.wait(4000, function()
    local rows = {}
    for _, m in ipairs(vim.api.nvim_buf_get_extmarks(buf, ns, 0, -1, {})) do
      rows[m[2]] = true
    end
    return rows[2] and rows[3]
  end),
  "asked " .. asked
)
for _, m in ipairs({ { "n", "<M-n>" }, { "n", "<M-p>" }, { "o", "<M-i>" }, { "x", "<M-i>" } }) do
  t.check("no Alt key " .. m[1] .. " " .. m[2] .. " from vim-illuminate", vim.fn.maparg(m[2], m[1]) == "")
end

on("ui.dashboard")
t.check(":NimbleStart exists", vim.fn.exists(":NimbleStart") == 2)
t.check("no start screen mid-session", start_lines() == nil and vim.api.nvim_get_current_buf() == buf)
vim.lsp.stop_client(client, true)

-- A fresh start, with nimble.json as :NimbleOn left it.
local function start(args)
  local out = dir .. "/probe.json"
  vim.fn.delete(out)
  local cmd = {
    "nvim",
    "--headless",
    "--cmd",
    "autocmd VimEnter * ++once lua vim.schedule(function() dofile(" .. vim.inspect(t.test) .. ") end)",
  }
  vim.list_extend(cmd, args)
  local res = vim.system(cmd, { cwd = dir, env = { LOOK_PROBE_OUT = out }, stdin = false }):wait(60000)
  local ok, got = pcall(function()
    return vim.json.decode(table.concat(vim.fn.readfile(out), "\n"))
  end)
  t.check(
    "nvim " .. table.concat(args, " ") .. " reports",
    res.code == 0 and ok,
    res.code .. " " .. tostring(got) .. (res.stderr or "")
  )
  return got
end

local plain = start({})
t.check(
  "with no file the start screen shows",
  plain.start ~= vim.NIL and plain.start:find("Quit", 1, true),
  vim.inspect(plain)
)
t.check(
  "with the finder's key and the name",
  plain.start:find(" f  " .. require("nimblevim.ui.icons").get("ui.search").glyph .. " Find file", 1, true) and plain.start:find("Nimble Vim", 1, true),
  plain.start
)
t.check("this folder is no git repository", plain.start:find("look  not a git repository", 1, true), plain.start)
t.check("the version at the bottom", plain.start:find(require("nimblevim").version, 1, true), plain.start)
t.check("no status line at the bottom", plain.laststatus == 0, vim.inspect(plain))
t.check("no top bar on the start screen", plain.top.showtabline == 0, vim.inspect(plain.top))
t.check("no cursor on the start screen", plain.top.cursor and not plain.top.number, vim.inspect(plain.top))
t.check(
  "both come back once it goes",
  plain.top.after ~= 0 and not plain.top.cursor_after,
  vim.inspect(plain.top)
)

-- The leaf: two sizes of block characters a terminal font has, the biggest that fits drawn.
local art = require("nimblevim.theme.leaf")
local full, small = vim.split(art.full, "\n"), vim.split(art.small, "\n")
local function widest(lines)
  return vim.iter(lines):fold(0, function(n, l)
    return math.max(n, vim.fn.strdisplaywidth(l))
  end)
end
t.check("the full leaf is 10 rows, 40 columns at most", #full == 10 and widest(full) <= 40, #full)
t.check("the small leaf is 6 to 8 rows", #small >= 6 and #small <= 8, #small)
t.check(
  "the leaf is only block characters",
  not (art.full .. art.small):gsub("[ \n]", ""):gsub("[\226][\150][\128-\159]", ""):find("."),
  "every character must be U+2580..U+259F"
)
-- The line of a start screen that holds the text, by number.
local function line_of(size, text)
  for i, line in ipairs(vim.split(plain.sizes[size].text, "\n")) do
    if line:find(text, 1, true) then
      return i
    end
  end
end
local function shows(size, lines)
  return line_of(size, vim.trim(lines[math.ceil(#lines / 2)])) ~= nil
end
local function name_line(size)
  return line_of(size, art.name)
end
t.check("150x42 shows the full leaf", shows("full", full), plain.sizes.full.text)
t.check("50 columns wide shows the full leaf", shows("narrow", full), plain.sizes.narrow.text)
t.check("16 rows show only the name", not shows("tiny", small) and not shows("tiny", full) and name_line("tiny") ~= nil, plain.sizes.tiny.text)
for _, size in ipairs({ "full", "short", "tiny", "narrow" }) do
  local s = plain.sizes[size]
  t.check(
    size .. ": the name, the keys and the footer fit in the window",
    name_line(size) and s.text:find("Quit", 1, true) and (line_of(size, require("nimblevim").version) or math.huge) <= s.height,
    s.text
  )
end
local row = line_of("full", vim.trim(full[math.ceil(#full / 2)]))
t.check(
  "the leaf and the name have their own colours",
  plain.sizes.full.groups[tostring(row)] == "NimbleStartLeaf"
    and plain.sizes.full.groups[tostring(name_line("full"))] == "NimbleStartName",
  vim.inspect(plain.sizes.full.groups)
)
t.check(
  "under Nimble the leaf is leaf green",
  plain.colors == "nimble" and plain.leaf == require("nimblevim.theme.palette").leaf,
  plain.colors .. " " .. tostring(plain.leaf)
)

local opened = start({ "probe.lua" })
t.check("with a file there is no start screen", opened.start == vim.NIL, vim.inspect(opened))
t.check(
  "the top bar shows the mode and the file from startup",
  vim.startswith(opened.bar, "  N  ") and opened.bar:find("probe.lua", 1, true),
  vim.inspect(opened)
)
t.check("the winbar shows breadcrumbs from startup", opened.winbar:find("probe.lua", 1, true), opened.winbar)
t.check("#ff0000 gets a colour from startup", opened.colour, vim.inspect(opened))
t.check("brackets get rainbow colours from startup", opened.rainbow, vim.inspect(opened))
