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
  end
  return out
end

local function has_group(buf, pattern)
  return vim.iter(hl_groups(buf)):any(function(g)
    return g:lower():find(pattern) ~= nil
  end)
end

local function alpha_buf()
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    local buf = vim.api.nvim_win_get_buf(win)
    if vim.bo[buf].filetype == "alpha" then
      return buf
    end
  end
end

local function alpha_lines()
  local buf = alpha_buf()
  return buf and vim.api.nvim_buf_get_lines(buf, 0, -1, false)
end

-- The start screen at a screen size: its text, its window's height and the highlight group of each
-- line's first mark.
local function alpha_at(columns, lines)
  vim.o.columns, vim.o.lines = columns, lines
  vim.cmd("AlphaRedraw")
  local buf = alpha_buf()
  local groups = {}
  for _, m in ipairs(vim.api.nvim_buf_get_extmarks(buf, -1, 0, -1, { details = true })) do
    groups[tostring(m[2] + 1)] = groups[tostring(m[2] + 1)] or m[4].hl_group
  end
  local height = vim.api.nvim_win_get_height(vim.fn.bufwinid(buf))
  return { text = table.concat(alpha_lines(), "\n"), height = height, groups = groups }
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
  local alpha = alpha_lines()
  local sizes, leaf = vim.NIL, vim.NIL
  if alpha then
    local hl = vim.api.nvim_get_hl(0, { name = "NimbleDashboardLeaf", link = false })
    leaf = hl.fg and ("#%06x"):format(hl.fg) or vim.NIL
    sizes = {
      full = alpha_at(160, 45),
      short = alpha_at(100, 30),
      standard = alpha_at(80, 24),
      tiny = alpha_at(80, 16),
      narrow = alpha_at(50, 45),
    }
  end
  vim.fn.writefile({
    vim.json.encode({
      alpha = alpha and table.concat(alpha, "\n") or vim.NIL,
      sizes = sizes,
      leaf = leaf,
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
  ["ui.dashboard"] = "alpha-nvim",
  ["ui.breadcrumbs"] = "dropbar.nvim",
  ["ui.scrollbar"] = "nvim-scrollbar",
  ["ui.colorizer"] = "nvim-colorizer.lua",
  ["ui.rainbow"] = "rainbow-delimiters.nvim",
  ["ui.illuminate"] = "vim-illuminate",
}
for _, id in ipairs(LOOK) do
  t.check(id .. " is off at start", not modules.running(id) and Config.plugins[PLUGINS[id]] == nil)
end
t.check("no start screen while ui.dashboard is off", alpha_lines() == nil)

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
  topbar():find("probe.lua", 1, true) and not topbar():find("NORMAL", 1, true),
  topbar()
)
on("ui.statusline")
t.check(
  "the top bar shows the mode and the file",
  t.wait(3000, function()
    local s = topbar()
    return s:find("NORMAL", 1, true) and s:find("probe.lua", 1, true)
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
t.check(":Alpha exists", vim.fn.exists(":Alpha") == 2)
t.check("no start screen mid-session", alpha_lines() == nil and vim.api.nvim_get_current_buf() == buf)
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
  plain.alpha ~= vim.NIL and plain.alpha:find("Quit", 1, true),
  vim.inspect(plain)
)
t.check(
  "with the finder's buttons",
  plain.alpha:find("Find files", 1, true) and plain.alpha:find("Recent files", 1, true),
  plain.alpha
)
t.check("no status line at the bottom", plain.laststatus == 0, vim.inspect(plain))

-- The leaf: two sizes of block characters a terminal font has, the biggest that fits drawn.
local art = require("nimblevim.theme.leaf")
local full, small = vim.split(art.full, "\n"), vim.split(art.small, "\n")
local function widest(lines)
  return vim.iter(lines):fold(0, function(n, l)
    return math.max(n, vim.fn.strdisplaywidth(l))
  end)
end
t.check("the full leaf is 18 to 22 rows", #full >= 18 and #full <= 22, #full)
t.check("the small leaf is 6 to 8 rows", #small >= 6 and #small <= 8, #small)
t.check("no leaf is wider than 60 columns", widest(full) <= 60 and widest(small) <= 60)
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
t.check("160x45 shows the full leaf", shows("full", full), plain.sizes.full.text)
t.check("100x30 shows the small leaf", shows("short", small) and not shows("short", full), plain.sizes.short.text)
t.check("50 columns wide shows the small leaf", shows("narrow", small), plain.sizes.narrow.text)
t.check("80x24 shows the small leaf", shows("standard", small), plain.sizes.standard.text)
t.check("16 rows show only the name", not shows("tiny", small) and name_line("tiny") ~= nil, plain.sizes.tiny.text)
for _, size in ipairs({ "full", "short", "standard", "narrow" }) do
  local s = plain.sizes[size]
  t.check(
    size .. ": the name, the buttons and the footer fit in the window",
    name_line(size) and s.text:find("Quit", 1, true) and (line_of(size, "plugins in") or math.huge) <= s.height,
    s.text
  )
end
local row = line_of("full", vim.trim(full[math.ceil(#full / 2)]))
t.check(
  "the leaf and the name have their own colours",
  plain.sizes.full.groups[tostring(row)] == "NimbleDashboardLeaf"
    and plain.sizes.full.groups[tostring(name_line("full"))] == "NimbleDashboardName",
  vim.inspect(plain.sizes.full.groups)
)
t.check(
  "under Nimble the leaf is leaf green",
  plain.colors == "nimble" and plain.leaf == require("nimblevim.theme.palette").leaf,
  plain.colors .. " " .. tostring(plain.leaf)
)

local opened = start({ "probe.lua" })
t.check("with a file there is no start screen", opened.alpha == vim.NIL, vim.inspect(opened))
t.check(
  "the top bar shows the mode and the file from startup",
  opened.bar:find("NORMAL", 1, true) and opened.bar:find("probe.lua", 1, true),
  vim.inspect(opened)
)
t.check("the winbar shows breadcrumbs from startup", opened.winbar:find("probe.lua", 1, true), opened.winbar)
t.check("#ff0000 gets a colour from startup", opened.colour, vim.inspect(opened))
t.check("brackets get rainbow colours from startup", opened.rainbow, vim.inspect(opened))
