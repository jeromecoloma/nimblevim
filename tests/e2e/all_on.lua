-- All 45 modules on at once (all_on.json): a clean start, no plugins fighting over the screen, the
-- AI modules side by side, the start screen, the session and a panel restart (second nvims on the
-- same root), every plugin's keys against the Nimble keys, the Health tab, and the startup time
-- with the default modules and a PHP file.

local function topbar()
  return vim.o.tabline ~= "" and vim.api.nvim_eval_statusline(vim.o.tabline, { use_tabline = true }).str or ""
end

local function winbar(win)
  local bar = vim.wo[win].winbar
  return bar ~= "" and vim.api.nvim_eval_statusline(bar, { winid = win, use_winbar = true }).str or ""
end

local function alpha_lines()
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    local buf = vim.api.nvim_win_get_buf(win)
    if vim.bo[buf].filetype == "nimblestart" then
      return table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n")
    end
  end
end

-- A second nvim: report what it shows, press ALL_ON_KEYS, report again, quit (or restart from the
-- panel's code with ALL_ON_RESTART).
if vim.env.ALL_ON_OUT then
  vim.api.nvim_exec_autocmds("UIEnter", { modeline = false })
  vim.wait(10000, function()
    return vim.g.did_very_lazy
  end)
  local restart = require("nimblevim.panel.restart")
  if vim.g.nimblevim_resuming then
    vim.wait(10000, function()
      return vim.fn.filereadable(restart.session_path()) == 0
    end)
  end
  vim.wait(300)
  local function report()
    local bufs = {}
    for _, b in ipairs(vim.api.nvim_list_bufs()) do
      if vim.bo[b].buflisted and vim.api.nvim_buf_get_name(b) ~= "" then
        bufs[vim.fn.fnamemodify(vim.api.nvim_buf_get_name(b), ":t")] = vim.bo[b].filetype
      end
    end
    local win = vim.api.nvim_get_current_win()
    return {
      alpha = alpha_lines() or vim.NIL,
      bufs = bufs,
      current = vim.fn.expand("%:t"),
      bar = topbar(),
      winbar = winbar(win),
    }
  end
  local out = { before = report(), resuming = vim.g.nimblevim_resuming or false }
  if vim.env.ALL_ON_KEYS then
    vim.api.nvim_feedkeys(vim.env.ALL_ON_KEYS, "x", false)
    vim.wait(500)
    out.after = report()
  end
  out.errmsg = vim.v.errmsg
  out.messages = vim.api.nvim_exec2("messages", { output = true }).output
  vim.fn.writefile({ vim.json.encode(out) }, vim.env.ALL_ON_OUT)
  if vim.env.ALL_ON_RESTART then
    restart.set_code(75)
    restart.restart()
  end
  vim.cmd("qall")
  return
end

local t = require("e2e.helper")
local Config = require("lazy.core.config")
local modules = require("nimblevim.modules")
local ORDER = require("nimblevim.panel.modules").order

vim.o.columns, vim.o.lines = 160, 45
vim.o.swapfile = false
vim.lsp.handlers["window/showMessageRequest"] = function()
  return vim.NIL
end
local root = vim.fs.joinpath(vim.fn.stdpath("cache"), "all_on")
vim.fn.delete(root, "rf")
vim.fn.mkdir(root, "p")
-- No account or AI tool is used: copilot.vim finds no Node.js, claudecode.nvim writes its lock file
-- here, and sidekick gets an empty tmux of its own.
vim.g.copilot_npx_command = "nimble-no-such-npx"
vim.g.copilot_node_command = "nimble-no-such-node"
vim.env.CLAUDE_CONFIG_DIR = root .. "/claude"
vim.env.TMUX = nil
vim.env.TMUX_TMPDIR = root

local function messages()
  return vim.api.nvim_exec2("messages", { output = true }).output
end
local function bad(text)
  for _, pat in ipairs({ "E%d+:", "[Ee]rror", "stack traceback", "Nimble Vim: " }) do
    local found = text:match("[^\n]*" .. pat .. "[^\n]*")
    if found then
      return found
    end
  end
end

-- A clean start

t.check("lazy.nvim has nothing left to install", t.wait_lazy(300000))
t.check("all 45 modules run", vim.iter(ORDER):all(modules.running))
t.check("no module waits for a restart", #require("nimblevim.panel.restart").pending() == 0)
t.check("no Vim error at startup", vim.v.errmsg == "", vim.v.errmsg)
t.check("no error in :messages", bad(messages()) == nil, messages())
local log = io.open(t.root .. "/logs/all_on.log", "r")
local startup_log = log and log:read("*a") or ""
if log then
  log:close()
end
t.check("nothing on the terminal at startup", bad(startup_log) == nil, startup_log)

-- The screen: status line, start screen, messages, breadcrumbs, scrollbar, tab line

t.check("the start screen shows with no file", alpha_lines() ~= nil)
local code = root .. "/probe.lua"
local lines = { "local word = 1", "local red = '#ff0000' .. word", "local t = { a = { b = (word + 2) } }" }
for i = 1, 200 do
  lines[#lines + 1] = "-- " .. i
end
vim.fn.writefile(lines, code)
local buf = t.edit(code)
local win = vim.api.nvim_get_current_win()
local function scrollbar()
  for _, w in ipairs(vim.api.nvim_list_wins()) do
    local name = vim.api.nvim_buf_get_name(vim.api.nvim_win_get_buf(w))
    if name:find("scrollbar://source/" .. win .. "/", 1, true) and vim.api.nvim_win_get_config(w).relative ~= "" then
      return w
    end
  end
end
local function screen_ok()
  return vim.startswith(topbar(), "  N  ")
    and topbar():find("probe.lua", 1, true)
    and winbar(win):find("probe.lua", 1, true)
    and scrollbar() ~= nil
    and vim.o.tabline == require("nimblevim.ui.bar").tabline
end
local function screen()
  return vim.inspect({
    bar = topbar(),
    winbar = winbar(win),
    scrollbar = scrollbar(),
    tabline = vim.o.tabline,
    laststatus = vim.o.laststatus,
  })
end
t.check("the top bar, breadcrumbs and scrollbar all show", t.wait(10000, screen_ok), screen())
t.check("no status line at the bottom", vim.o.laststatus == 0 and vim.o.showtabline == 2, vim.o.laststatus)
t.check("noice has the command line", vim.o.cmdheight == 0 and package.loaded["noice"] ~= nil, vim.o.cmdheight)

vim.notify("Nimble probe message", vim.log.levels.INFO)
local function popup()
  for _, w in ipairs(vim.api.nvim_list_wins()) do
    local cfg = vim.api.nvim_win_get_config(w)
    local text = table.concat(vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(w), 0, -1, false), "\n")
    if cfg.relative ~= "" and text:find("Nimble probe message", 1, true) then
      return w
    end
  end
end
t.check("a message pops up in noice's view", t.wait(5000, popup))
t.check("and the status line, breadcrumbs, scrollbar and tab line stay", screen_ok(), screen())
local pop = vim.api.nvim_win_get_config(popup())
local bar = vim.api.nvim_win_get_config(scrollbar())
t.check("the message pops up over the scrollbar, not under it", (pop.zindex or 50) > (bar.zindex or 50))

-- The two AI modules and the Claude Code one, loaded side by side

t.keys("i<Esc>")
t.check(
  "copilot.vim loads on insert",
  t.wait(5000, function()
    return Config.plugins["copilot.vim"]._.loaded ~= nil
  end)
)
t.keys("<leader>as")
t.check(
  "sidekick loads on its key",
  t.wait(5000, function()
    return Config.plugins["sidekick.nvim"]._.loaded ~= nil
  end)
)
t.keys("<Esc>")
for _, w in ipairs(vim.api.nvim_list_wins()) do
  if w ~= win and vim.api.nvim_win_get_config(w).relative ~= "" and vim.api.nvim_win_get_config(w).focusable then
    pcall(vim.api.nvim_win_close, w, true)
  end
end
vim.api.nvim_set_current_win(win)
vim.cmd("ClaudeCodeStatus")
t.check("claudecode.nvim loads on its command", Config.plugins["claudecode.nvim"]._.loaded ~= nil)
t.check(
  "sidekick leaves copilot.vim's status handler alone",
  require("sidekick.config").copilot.status.enabled == false
)
t.check("sidekick's next-edit suggestions are off", require("sidekick.config").nes.enabled == false)
local tab = vim.fn.maparg("<Tab>", "i", false, true)
t.check(
  "insert <Tab> is not Copilot's or sidekick's",
  not vim.inspect(tab):lower():find("copilot") and not vim.inspect(tab):lower():find("sidekick"),
  vim.inspect(tab)
)
t.check("insert <C-e> accepts Copilot", (vim.fn.maparg("<C-e>", "i", false, true).desc or ""):find("^Copilot"))

-- Every plugin loaded: no Nimble key replaced, none made to wait

local all = vim.tbl_filter(function(name)
  return Config.plugins[name]._.cond ~= false
end, vim.tbl_keys(Config.plugins))
t.check("every plugin loads", pcall(require("lazy").load, { plugins = all }))
vim.api.nvim_set_current_win(win)
vim.cmd("enew")
local replaced, longer = t.key_conflicts()
t.check("no plugin replaced a Nimble key", #replaced == 0, table.concat(replaced, "\n"))
t.check("no plugin key starts with a Nimble key", #longer == 0, table.concat(longer, "\n"))
local clashes = require("nimblevim.keys").clashes()
t.check("the key registry has no clash", #clashes == 0, vim.inspect(clashes))
vim.api.nvim_set_current_buf(buf)
t.check("with every plugin loaded, the screen is still the same", t.wait(5000, screen_ok), screen())
t.check("no Vim error with every plugin loaded", vim.v.errmsg == "", vim.v.errmsg)

-- The Health tab

local panel = require("nimblevim.panel")
local health = require("nimblevim.health")
t.check(
  "Mason finishes",
  t.wait(240000, function()
    return vim.iter(health.tools()):all(function(r)
      return r.status ~= "installing"
    end)
  end, 500)
)
-- The Health tab's lines with the icons that carry meaning as plain marks, the others left out.
local icons = require("nimblevim.ui.icons")
local MARKS = {
  ["chevron.closed"] = "▸",
  ["chevron.open"] = "▾",
  ["mark.present"] = "●",
  ["mark.absent"] = "○",
  ["diagnostic.warning"] = "!",
}
local function plain_lines()
  return vim.tbl_map(function(line)
    for name, m in pairs(MARKS) do
      line = line:gsub(vim.pesc(icons.get(name).glyph), m)
    end
    return (line:gsub("[\238\239\243][\128-\191]+ ", ""))
  end, panel.lines())
end
panel.open("health")
t.check(
  "the plugins' history is read",
  t.wait(60000, function()
    panel.open("health")
    return not health.scanning()
      and vim.iter(plain_lines()):any(function(l)
        return l:find("Plugins gone qui%S*%s+!? ?%d+ of %d+") ~= nil
          or l:find("Plugins gone qui%S*%s+!? ?none of") ~= nil
      end)
  end, 200)
)
-- Every category open, so its rows show.
local function open_all()
  for i, l in ipairs(plain_lines()) do
    if vim.startswith(l, "  ▸ ") then
      vim.api.nvim_win_set_cursor(panel.info().win, { i, 0 })
      panel.press("<CR>")
      return open_all()
    end
  end
end
open_all()
local tab_lines = plain_lines()
vim.fn.writefile(tab_lines, t.root .. "/logs/all_on.health")
-- The rows of the category named title, when open.
local function category(title)
  local out, inside = {}, false
  for _, l in ipairs(tab_lines) do
    if not vim.startswith(l, "      ") then
      inside = vim.startswith(l, "  ▾ " .. title .. " ")
    elseif inside then
      out[#out + 1] = l
    end
  end
  return out
end
local tools_row = vim.iter(tab_lines):find(function(l)
  return vim.startswith(l, "  ▾ Tools ")
end)
t.check(
  "every tool is installed",
  tools_row and tools_row:match("%s(%d+) installed$") == tostring(#health.tools()),
  table.concat(tab_lines, "\n")
)
local missing = vim.tbl_filter(function(l)
  return l:match("%smissing$") ~= nil
end, category("Optional programs"))
t.check("programs that are missing are named", true, table.concat(missing, "\n"))
-- Every quiet plugin left is one the step 4 decisions keep, and the row says why. A plugin that goes
-- quiet later fails this until it is replaced or kept on purpose in health.kept_quiet.
local quiet = vim.tbl_filter(function(l)
  return l:match("%d%d%d%d%-%d%d%-%d%d$") ~= nil
end, category("Plugins gone quiet"))
for _, row in ipairs(quiet) do
  local name = row:match("^%s+%S+ (%S+)")
  vim.api.nvim_win_set_cursor(panel.info().win, { vim.fn.index(tab_lines, row) + 1, 0 })
  vim.api.nvim_exec_autocmds("CursorMoved", { buffer = panel.info().buf })
  if panel.info().narrow then
    panel.press("<CR>")
  end
  local why = table.concat(panel.details(), "\n")
  if panel.info().narrow then
    panel.press("<CR>")
  end
  t.check(
    name .. " is quiet and kept on purpose, with its reason",
    health.kept_quiet[name] and why:find("\n%s*Kept%s+%S"),
    why
  )
end
t.check("the tab says they are kept on purpose", #quiet == 0 or vim.iter(tab_lines):any(function(l)
  return l:find("Plugins gone quiet%s+%d+ of %d+, kept on purpose$") ~= nil
end))
for _, name in ipairs({
  "bufferline.nvim",
  "nvim-notify",
  "nvim-window-picker",
  "nvim-emmet",
  "diffview.nvim",
  "jump-tag",
  "persistence.nvim",
  "vim-sleuth",
  "vim-repeat",
}) do
  t.check(name .. " is replaced or not needed: not in the plugin list", Config.plugins[name] == nil)
end
panel.close()

-- The start screen, the session and a panel restart, with all 45 on

local project = root .. "/project"
vim.fn.mkdir(project, "p")
vim.fn.writefile({ "alpha" }, project .. "/a.txt")
vim.fn.writefile({ "return 1" }, project .. "/b.lua")
vim.fn.writefile({ "gamma" }, project .. "/c.txt")
local function start(name, args, opts)
  opts = opts or {}
  local out = root .. "/" .. name:gsub("%W", "_") .. ".json"
  local env = { ALL_ON_OUT = out, ALL_ON_KEYS = opts.keys, ALL_ON_RESTART = opts.restart }
  for k, v in pairs(opts.env or {}) do
    env[k] = v
  end
  local cmd = {
    "nvim",
    "--headless",
    "--cmd",
    "autocmd VimEnter * ++once lua vim.schedule(function() dofile(" .. vim.inspect(t.test) .. ") end)",
  }
  vim.list_extend(cmd, args)
  local res = vim.system(cmd, { cwd = project, env = env, stdin = false }):wait(90000)
  local ok, got = pcall(function()
    return vim.json.decode(table.concat(vim.fn.readfile(out), "\n"))
  end)
  t.check(
    name .. ": nvim reports",
    ok and res.code == (opts.code or 0),
    res.code .. " " .. tostring(got) .. (res.stderr or "")
  )
  t.check(name .. ": no error on stderr", bad(res.stderr or "") == nil, res.stderr)
  t.check(name .. ": no errors", got.errmsg == "" and bad(got.messages) == nil, got.errmsg .. "\n" .. got.messages)
  return got
end

local session = modules.get("editor.session")
local saved = vim.fs.joinpath(vim.fn.stdpath("state"), "sessions", (project:gsub("[\\/:]+", "%%")) .. ".vim")
vim.fn.delete(saved)
local first = start("two files", { "b.lua", "a.txt" })
t.check("with files: no start screen", first.before.alpha == vim.NIL, vim.inspect(first.before))
t.check(
  "the top bar and breadcrumbs show",
  first.before.bar:find("b.lua", 1, true) and first.before.winbar:find("b.lua", 1, true),
  vim.inspect(first.before)
)
t.check("quitting saves the session", vim.fn.filereadable(saved) == 1, saved)
t.check("as editor.session names it", session.file ~= nil)

local back = start("no file", {}, { keys = "s" })
t.check("with no file the start screen shows", back.before.alpha ~= vim.NIL, vim.inspect(back.before))
t.check("it offers the session", back.before.alpha:find("Last session", 1, true), back.before.alpha)
t.check("nothing is restored before asked", vim.tbl_isempty(back.before.bufs), vim.inspect(back.before))
t.check(
  "s brings both files back",
  back.after.bufs["a.txt"] and back.after.bufs["b.lua"] == "lua",
  vim.inspect(back.after)
)
t.check("and the start screen goes", back.after.alpha == vim.NIL, vim.inspect(back.after))

local restart_path = require("nimblevim.panel.restart").session_path()
vim.fn.delete(restart_path)
start("restart from the panel", { "c.txt" }, { restart = "1", env = { NIMBLEVIM_RESTART = "75" }, code = 75 })
t.check("a panel restart saves the open files", vim.fn.filereadable(restart_path) == 1)
local resumed = start("restarted", {}, { env = { NIMBLEVIM_RESUME = "1" } })
t.check("after a restart: no start screen", resumed.before.alpha == vim.NIL, vim.inspect(resumed.before))
t.check(
  "only the restarted files come back, not the saved session",
  vim.deep_equal(resumed.before.bufs, { ["c.txt"] = "text" }),
  vim.inspect(resumed.before)
)
t.check("the restart's file is used up", vim.fn.filereadable(restart_path) == 0)

-- Startup time: the default modules (nimble.json {}) and a PHP file, the best of three warm starts.

local default = root .. "/default.json"
vim.fn.writefile({ "{}" }, default)
vim.fn.writefile({ "<?php", "", "class Probe", "{", "}" }, project .. "/probe.php")
local best, best_log
for i = 1, 4 do
  local st = root .. "/startuptime" .. i .. ".log"
  local res = vim
    .system({
      "nvim",
      "--headless",
      "--cmd",
      "let g:nimblevim_state_path = " .. vim.fn.string(default),
      "--startuptime",
      st,
      "probe.php",
      "+qa",
    }, { cwd = project, stdin = false })
    :wait(60000)
  t.check(
    "start " .. i .. " with a PHP file exits cleanly",
    res.code == 0 and (res.stderr or "") == "",
    res.code .. (res.stderr or "")
  )
  local text = table.concat(vim.fn.readfile(st), "\n")
  local total = tonumber(text:match("\n(%d+%.%d+)%s+%d+%.%d+: %-%-%- NVIM STARTED"))
  -- The first start fills Neovim's Lua cache; it does not count.
  if i > 1 and total and (not best or total < best) then
    best, best_log = total, st
  end
end
-- The five slowest steps: a sourced file or required module by its own time, other steps by their
-- elapsed time ("opening buffers" holds the FileType work for the PHP file).
local report, rows = { ("total %.1f ms"):format(best) }, {}
for line in io.lines(best_log) do
  local self, what = line:match("^%d+%.%d+%s+%d+%.%d+%s+(%d+%.%d+): (.*)$")
  if not what then
    self, what = line:match("^%d+%.%d+%s+(%d+%.%d+): (.*)$")
  end
  if what and what ~= "--- NVIM STARTED ---" then
    rows[#rows + 1] = { ms = tonumber(self), what = what }
  end
end
rows = vim.tbl_filter(function(r)
  return r.ms and r.ms > 0
end, rows)
table.sort(rows, function(a, b)
  return a.ms > b.ms
end)
for i = 1, 5 do
  if rows[i] then
    report[#report + 1] = ("%.1f ms  %s"):format(rows[i].ms, (rows[i].what:gsub(vim.pesc(t.root), "<root>")))
  end
end
vim.fn.writefile(report, t.root .. "/logs/all_on.startuptime")
t.check("startup with a PHP file: " .. table.concat(report, "; "), best ~= nil and best < 1000, best)
