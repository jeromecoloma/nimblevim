-- Health checks, shared by the panel's Health tab and :checkhealth nimblevim.
-- Each check returns rows: { id, level = "ok"|"info"|"busy"|"warn"|"error", status, name, text,
-- todo? (what to do, in the panel), advice? (what to do, in :checkhealth), by? (the module ids
-- that use it), why? (what a program is for) }.
-- Only check_updates() and install() use the network, and only when called.
local modules = require("nimblevim.modules")
local state = require("nimblevim.state")

local M = {}

local mac = vim.fn.has("mac") == 1

M.min_nvim = "0.11.0"

-- The module that sets up Mason, which installs every running module's tools.
M.installer = "editor.lsp"

-- A plugin is quiet when its last upstream commit is older than this.
M.quiet_after = 365 * 24 * 3600

-- Quiet plugins kept on purpose, and why: nothing maintained or built in does their job yet, or
-- Nimble Vim uses its own fork.
local CMP_SOURCE =
  "kept: a source of nvim-cmp, which is kept; blink.cmp, the maintained option, replaces nvim-cmp itself"
M.kept_quiet = {
  ["noice.nvim"] = "kept: on Neovim 0.11 nothing else hides the command line without Press ENTER prompts",
  ["trouble.nvim"] = "kept: no maintained fork, and the quickfix list has no grouping, preview or filters",
  ["cmp_luasnip"] = CMP_SOURCE,
  ["cmp-buffer"] = CMP_SOURCE,
  ["cmp-path"] = CMP_SOURCE,
  ["cmp-nvim-lsp-signature-help"] = CMP_SOURCE,
  ["multicursors.nvim"] = "kept: Nimble Vim's own fork of smoka7/multicursors.nvim, chosen on purpose; fixes go there",
  ["hydra.nvim"] = "kept: the menu multicursors.nvim, the chosen multi-cursor plugin, is built on",
}

-- Programs Nimble Vim runs from your PATH. by: module ids ("core" is always), only checked while one
-- of them runs. any: other names that count. optional: Nimble works without it.
M.programs = {
  { name = "git", why = "downloads and updates plugins", by = { "core" } },
  {
    name = "C compiler",
    any = { "cc", "clang", "gcc" },
    install = mac and "one with xcode-select --install" or "gcc or clang",
    why = "builds the syntax parsers",
    by = { "editor.syntax" },
  },
  { name = "make", why = "builds the finder's fast sorting", by = { "editor.finder" } },
  { name = "rg", install = "ripgrep", why = "searches text in files", by = { "editor.finder" } },
  {
    name = "fd",
    any = { "fd", "fdfind" },
    install = not mac and "fd (fd-find on Debian and Ubuntu)" or nil,
    optional = true,
    why = "lists files faster; rg is used without it",
    by = { "editor.finder" },
  },
  { name = "curl", why = "Mason downloads tools with it", by = { M.installer } },
  { name = "unzip", why = "Mason unpacks tools with it", by = { M.installer } },
  {
    name = "node",
    install = "Node.js",
    why = "runs the language servers and Copilot",
    by = { "lang.php", "lang.web", "lang.python", "lang.markdown", "lang.data", "ai.copilot" },
  },
  {
    name = "npm",
    install = "Node.js",
    why = "Mason installs language servers with it",
    by = { "lang.php", "lang.web", "lang.python", "lang.markdown", "lang.data" },
  },
  {
    name = "php",
    install = not mac and "PHP with its XML extension (php-cli and php-xml on Debian and Ubuntu)" or nil,
    why = "runs Pint, phpactor and Pest",
    by = { "lang.php", "tools.php-refactor", "tools.test" },
  },
  {
    name = "composer",
    why = "Mason installs Pint with it, and it builds phpactor",
    by = { "lang.php", "tools.php-refactor" },
  },
  {
    name = "python3",
    install = mac and "Python 3" or "Python 3 with venv (python3 and python3-venv on Debian and Ubuntu)",
    why = "Mason installs ruff with it, and it runs the REPL",
    by = { "lang.python", "tools.repl" },
  },
  {
    name = "ipython",
    install = "IPython",
    optional = true,
    why = "the REPL uses it when it is there, else python3",
    by = { "tools.repl" },
  },
  {
    name = "Flutter SDK",
    any = { "flutter", "dart" },
    install = "the Flutter SDK (or the Dart SDK)",
    optional = true,
    why = "the Dart language server and Flutter commands; without it Dart files get highlighting only",
    by = { "lang.dart" },
  },
  {
    name = "rust-analyzer",
    install = "it with rustup component add rust-analyzer",
    optional = true,
    why = "the Rust language server",
    by = { "lang.rust" },
  },
  {
    name = "rustfmt",
    install = "the Rust toolchain with rustup",
    optional = true,
    why = "formats Rust",
    by = { "lang.rust" },
  },
  {
    name = "cargo",
    install = "the Rust toolchain with rustup",
    optional = true,
    why = "rust-analyzer reads Rust projects with it, and it runs Rust tests",
    by = { "lang.rust" },
  },
  {
    name = "clippy",
    any = { "cargo-clippy" },
    install = "it with rustup component add clippy",
    optional = true,
    why = "rust-analyzer checks each save with it; without it, with cargo check",
    by = { "lang.rust" },
  },
  {
    name = "claude",
    install = "Claude Code",
    optional = true,
    why = "the AI tool Sidekick opens by default, and what Claude Code integration talks to",
    by = { "ai.sidekick", "ai.claudecode" },
  },
  {
    name = "tmux",
    optional = true,
    why = "keeps Sidekick's AI sessions running in tmux",
    by = { "ai.sidekick" },
  },
}

if not mac then
  -- Inside tmux, Neovim copies through tmux when there is nothing else.
  local any = { "wl-copy", "xclip", "xsel" }
  if vim.env.TMUX then
    any[#any + 1] = "tmux"
  end
  table.insert(M.programs, 2, {
    name = "clipboard tool",
    any = any,
    install = "wl-clipboard (Wayland) or xclip (X11)",
    optional = true,
    why = "yanks reach the system clipboard; without one they stay in Nimble Vim",
    by = { "core" },
  })
end

local listeners = {}

-- fn() runs, scheduled, whenever a background result arrives. Returns a function that stops it.
function M.listen(fn)
  listeners[fn] = true
  return function()
    listeners[fn] = nil
  end
end

local function changed()
  vim.schedule(function()
    for fn in pairs(listeners) do
      pcall(fn)
    end
  end)
end

function M.name_of(id)
  if id == "core" then
    return "Nimble Vim"
  elseif id == "user" then
    return "your keys"
  end
  local mod = modules.get(id)
  return mod and mod.name or id
end

local function names(ids)
  return table.concat(vim.tbl_map(M.name_of, ids), ", ")
end

local function running()
  local out = {}
  for _, mod in ipairs(modules.enabled()) do
    out[mod.id] = true
  end
  return out
end

local function plural(n, word)
  return ("%d %s%s"):format(n, word, n == 1 and "" or "s")
end

-- Tools ---------------------------------------------------------------------------------------

local failed = {} -- tool name -> why Mason could not install it, this session
local broken = {} -- tool name -> why it does not run, or false when it ran, this session
local watched

-- Tools Mason can install that may still not run, such as a build for a newer glibc than this
-- machine has, and the command in Mason's bin folder that shows whether they run.
M.runs = { ["tree-sitter-cli"] = { "tree-sitter", "--version" } }

-- The first line of what a command printed when it failed, or nil when it ran.
function M.cmd_error(argv)
  local ok, res = pcall(function()
    return vim.system(argv, { text = true }):wait(5000)
  end)
  if not ok then
    return tostring(res)
  elseif res.code ~= 0 then
    local text = vim.trim((res.stderr or "") .. "\n" .. (res.stdout or ""))
    return text:match("[^\n]+") or ("exit status " .. res.code)
  end
end

-- Why an installed tool does not run, or nil when it runs or there is no command to try.
function M.run_error(tool)
  local cmd = M.runs[tool]
  if not cmd then
    return nil
  end
  if broken[tool] == nil then
    local exe = vim.fs.joinpath(M.mason_dir(), "bin", cmd[1])
    if vim.fn.executable(exe) ~= 1 then
      return nil
    end
    broken[tool] = M.cmd_error({ exe, unpack(cmd, 2) }) or false
  end
  return broken[tool] or nil
end

local function registry()
  local reg = package.loaded["mason-registry"]
  if reg and watched ~= reg and type(reg.on) == "function" then
    watched = reg
    reg:on("package:install:handle", changed)
    reg:on("package:install:success", function(pkg)
      failed[pkg.name], broken[pkg.name] = nil, nil
      changed()
    end)
    reg:on("package:install:failed", function(pkg, result)
      failed[pkg.name] = tostring(result or "failed")
      changed()
    end)
  end
  return reg
end

function M.mason_dir()
  return vim.env.MASON or vim.fs.joinpath(vim.fn.stdpath("data"), "mason")
end

-- "installed", "installing", "missing" or "failed".
function M.tool_state(name)
  local reg = registry()
  if reg then
    local ok, pkg = pcall(reg.get_package, name)
    if ok and pkg and pkg:is_installing() then
      return "installing"
    end
    if reg.is_installed(name) then
      return "installed"
    end
  elseif vim.uv.fs_stat(vim.fs.joinpath(M.mason_dir(), "packages", name)) then
    return "installed"
  end
  local mason = package.loaded["nimblevim.util.mason"]
  return (failed[name] or (mason and mason.failed[name])) and "failed" or "missing"
end

-- Every running module's tools, each once, in module order.
function M.tools()
  local by, order = {}, {}
  for _, mod in ipairs(modules.enabled()) do
    for _, tool in ipairs(mod.tools or {}) do
      if not by[tool] then
        by[tool] = {}
        order[#order + 1] = tool
      end
      table.insert(by[tool], mod.id)
    end
  end
  local mason = modules.running(M.installer)
  local rows = {}
  for _, tool in ipairs(order) do
    local s = M.tool_state(tool)
    local row = {
      id = "tool:" .. tool,
      kind = "tool",
      tool = tool,
      status = s,
      name = tool,
      text = names(by[tool]),
      by = by[tool],
    }
    local why = s == "installed" and M.run_error(tool)
    if why then
      row.status, row.level = "does not run", "error"
      row.todo = "installed, but it does not run: " .. why
      row.advice = row.todo
    elseif s == "installed" then
      row.level = "ok"
    elseif s == "installing" then
      row.level = "busy"
    else
      row.level = "warn"
      if not mason then
        row.todo = "switch on " .. M.name_of(M.installer) .. " to install it"
        row.advice = row.todo
      elseif s == "failed" then
        row.installable = true
        row.todo = "install failed: i tries again, :MasonLog says why"
        row.advice = ("run :MasonInstall %s, :MasonLog says why it failed"):format(tool)
      else
        row.installable = true
        row.todo = "i installs it"
        row.advice = "run :MasonInstall " .. tool
      end
    end
    rows[#rows + 1] = row
  end
  return rows
end

-- Installs one tool through Mason, in the background. Returns false and why when it cannot.
function M.install(name)
  if not modules.running(M.installer) then
    return false, M.name_of(M.installer) .. " is off: switch it on to install tools"
  end
  failed[name], broken[name] = nil, nil
  if not package.loaded["mason-registry"] then
    pcall(function()
      require("lazy").load({ plugins = { "mason.nvim" } })
    end)
  end
  local reg = registry()
  if not reg then
    return false, "Mason could not be loaded"
  end
  -- Straight to Mason, so the panel hears back about this one tool.
  reg.refresh(vim.schedule_wrap(function()
    local ok, pkg = pcall(reg.get_package, name)
    if not ok then
      failed[name] = "Mason has no package " .. name
      return changed()
    end
    if pkg:is_installed() or pkg:is_installing() then
      return changed()
    end
    pkg:install({}, function(done)
      if done then
        vim.schedule(function()
          if package.loaded["nimblevim.util.lsp"] then
            pcall(require("nimblevim.util.lsp").reattach)
          end
        end)
      end
    end)
    changed()
  end))
  return true
end

-- Programs ------------------------------------------------------------------------------------

function M.find_program(p)
  for _, exe in ipairs(p.any or { p.name }) do
    local path = vim.fn.exepath(exe)
    if path ~= "" then
      return path
    end
  end
end

function M.programs_check()
  local run = running()
  local rows = {}
  for _, p in ipairs(M.programs) do
    local wanted = vim.tbl_filter(function(id)
      return id == "core" or run[id]
    end, p.by)
    if #wanted > 0 then
      local path = M.find_program(p)
      local row = {
        id = "program:" .. p.name,
        kind = "program",
        name = p.name,
        text = p.why .. " (" .. names(wanted) .. ")",
        why = p.why,
        by = wanted,
        path = path,
      }
      if path then
        row.status, row.level = "found", "ok"
      else
        row.status = "missing"
        row.level = p.optional and "info" or (p.name == "git" and "error" or "warn")
        row.todo = "install " .. (p.install or p.name) .. (p.optional and " (optional)" or "")
        row.advice = row.todo .. ", then restart"
      end
      rows[#rows + 1] = row
    end
  end
  return rows
end

-- Plugins -------------------------------------------------------------------------------------

local function lazy_config()
  local Config = package.loaded["lazy.core.config"]
  return Config and type(Config.plugins) == "table" and Config or nil
end

-- Plugin name -> the module ids that bring it in, from the spec fragments lazy.nvim keeps.
local function owners(Config)
  local out = {}
  local function add(name, id)
    out[name] = out[name] or {}
    if not vim.list_contains(out[name], id) then
      table.insert(out[name], id)
    end
  end
  local frags = vim.tbl_get(Config, "spec", "meta", "fragments", "fragments")
    or vim.tbl_get(Config, "spec", "fragments", "fragments")
  if type(frags) == "table" then
    for _, f in pairs(frags) do
      local cur, guard = f, 0
      while cur and guard < 100 do
        local id = type(cur.spec) == "table" and cur.spec.nimblevim_module
        if id then
          add(f.name, id)
          break
        end
        cur, guard = cur.pid and frags[cur.pid], guard + 1
      end
    end
  end
  for name, p in pairs(Config.plugins) do
    if p.nimblevim_module then
      add(name, p.nimblevim_module)
    end
  end
  out["lazy.nvim"] = out["lazy.nvim"] or { "core" }
  local ok, theme = pcall(function()
    return require("nimblevim.theme").spec()[1]
  end)
  if ok and type(theme) == "string" then
    local name = theme:match("[^/]+$")
    out[name] = out[name] or { "core" }
  end
  for _, ids in pairs(out) do
    table.sort(ids, function(a, b)
      return M.name_of(a) < M.name_of(b)
    end)
  end
  return out
end

-- Installed plugins with a git clone: { name, dir, ref, modules = { id... } }, by name.
-- nil when lazy.nvim is not loaded.
function M.plugins()
  local Config = lazy_config()
  if not Config then
    return nil
  end
  local by = owners(Config)
  local out = {}
  for name, p in pairs(Config.plugins) do
    local s = p._ or {}
    if s.installed and not s.is_local and p.dir and vim.uv.fs_stat(vim.fs.joinpath(p.dir, ".git")) then
      out[#out + 1] = {
        name = name,
        dir = p.dir,
        ref = p.branch and ("origin/" .. p.branch) or "origin/HEAD",
        modules = by[name] or {},
      }
    end
  end
  table.sort(out, function(a, b)
    return a.name:lower() < b.name:lower()
  end)
  return out
end

local dates = {} -- dir -> unix time of the last upstream commit, or false when git could not say
local scan = { total = 0, done = 0, queue = {}, active = 0 }

local function git_date(dir, ref, cb)
  local function run(r, next_ref)
    local ok, err = pcall(vim.system, { "git", "--no-pager", "log", "-1", "--format=%ct", r }, {
      cwd = dir,
      text = true,
      env = { GIT_TERMINAL_PROMPT = "0" },
    }, function(res)
      local t = res.code == 0 and tonumber(vim.trim(res.stdout or ""))
      if t or not next_ref then
        return cb(t or false)
      end
      run(next_ref)
    end)
    if not ok then
      cb(false, err)
    end
  end
  -- The remote branch, as last fetched: the clone's own HEAD may be pinned to an old commit.
  run(ref, ref ~= "HEAD" and "HEAD" or nil)
end

local LIMIT = 8

local function pump()
  while scan.active < LIMIT and #scan.queue > 0 do
    local p = table.remove(scan.queue, 1)
    scan.active = scan.active + 1
    git_date(p.dir, p.ref, function(t)
      vim.schedule(function()
        dates[p.dir] = t
        scan.active = scan.active - 1
        scan.done = scan.done + 1
        changed()
        pump()
      end)
    end)
  end
end

-- Reads each plugin's last upstream commit date from its local clone, in the background.
function M.scan(plugins)
  if M.scanning() then
    return
  end
  scan = { total = #plugins, done = 0, queue = vim.list_slice(plugins), active = 0 }
  pump()
end

function M.scanning()
  return scan.done < scan.total
end

function M.scan_progress()
  return scan.done, scan.total
end

-- For :checkhealth: the same dates, waiting for them (all git calls run at once).
function M.scan_wait(plugins, ms)
  for _, p in ipairs(plugins) do
    dates[p.dir] = nil
    git_date(p.dir, p.ref, function(t)
      dates[p.dir] = t
    end)
  end
  vim.wait(ms or 10000, function()
    for _, p in ipairs(plugins) do
      if dates[p.dir] == nil then
        return false
      end
    end
    return true
  end, 20)
end

function M.date_of(dir)
  return dates[dir]
end

-- Rows for the plugins whose last upstream commit is over a year old, oldest first.
function M.quiet(plugins, now)
  now = now or os.time()
  local list = {}
  for _, p in ipairs(plugins or {}) do
    local t = dates[p.dir]
    if t and now - t > M.quiet_after then
      list[#list + 1] = { p = p, t = t }
    end
  end
  table.sort(list, function(a, b)
    return a.t < b.t
  end)
  local rows = {}
  for _, q in ipairs(list) do
    local ids = q.p.modules
    rows[#rows + 1] = {
      id = "quiet:" .. q.p.name,
      kind = "quiet",
      plugin = q.p.name,
      level = "warn",
      status = os.date("%Y-%m-%d", q.t),
      name = q.p.name,
      text = (#ids > 0 and names(ids) or "your plugins")
        .. (M.kept_quiet[q.p.name] and ("; " .. M.kept_quiet[q.p.name]) or ""),
      kept = M.kept_quiet[q.p.name] ~= nil,
      by = ids,
      time = q.t,
    }
  end
  return rows
end

-- Updates -------------------------------------------------------------------------------------

local updates = { state = "idle" }

local function collect()
  local Config = lazy_config()
  local found, errors = {}, 0
  local ok, Plugin = pcall(require, "lazy.core.plugin")
  for name, p in pairs(Config and Config.plugins or {}) do
    if p._ and p._.updates then
      found[#found + 1] = name
    end
    if ok and Plugin.has_errors and p._ and p._.installed and Plugin.has_errors(p) then
      errors = errors + 1
    end
  end
  table.sort(found, function(a, b)
    return a:lower() < b:lower()
  end)
  updates = { state = "done", names = found, errors = errors, at = os.time() }
end

-- Asks lazy.nvim to fetch every plugin and see what is new (its own check, :Lazy check without the
-- window). Uses the network.
function M.check_updates()
  if updates.state == "running" then
    return false, "Already checking for updates"
  end
  if not lazy_config() then
    return false, "lazy.nvim is not loaded"
  end
  local ok, Manage = pcall(require, "lazy.manage")
  if not ok then
    return false, "lazy.nvim is not loaded"
  end
  updates = { state = "running" }
  local started, runner = pcall(Manage.check, { show = false, clear = false })
  if not started or type(runner) ~= "table" then
    updates = { state = "idle" }
    return false, "lazy.nvim could not check: " .. tostring(runner)
  end
  runner:wait(function()
    collect()
    changed()
  end)
  changed()
  return true
end

function M.updates_state()
  return updates
end

function M.updates()
  if not lazy_config() then
    return {
      {
        id = "updates",
        kind = "updates",
        level = "info",
        status = "unknown",
        name = "Plugin updates",
        text = "lazy.nvim is not loaded",
      },
    }
  end
  if updates.state == "idle" then
    return {
      {
        id = "updates",
        kind = "updates",
        level = "info",
        status = "not checked",
        name = "Plugin updates",
        todo = "u checks now (uses the network)",
        advice = "open the Health tab (,m then 5) and press u, or run :Lazy check",
      },
    }
  elseif updates.state == "running" then
    return {
      {
        id = "updates",
        kind = "updates",
        level = "busy",
        status = "checking",
        name = "Plugin updates",
        text = "fetching each plugin",
      },
    }
  end
  local n = #updates.names
  local rows = {
    {
      id = "updates",
      kind = "updates",
      level = n > 0 and "warn" or "ok",
      status = n > 0 and plural(n, "update") or "up to date",
      name = "Plugin updates",
      text = "checked at " .. os.date("%H:%M", updates.at),
      todo = n > 0 and "U updates all in :Lazy" or nil,
      advice = n > 0 and "run :Lazy update" or nil,
    },
  }
  if updates.errors > 0 then
    rows[#rows + 1] = {
      id = "updates:errors",
      kind = "updates",
      level = "warn",
      status = "not checked",
      name = plural(updates.errors, "plugin"),
      todo = "could not be fetched: :Lazy shows why",
      advice = "run :Lazy check to see why",
    }
  end
  for _, name in ipairs(updates.names) do
    rows[#rows + 1] =
      { id = "update:" .. name, kind = "update", plugin = name, level = "info", status = "update", name = name }
  end
  return rows
end

-- Nimble Vim itself ---------------------------------------------------------------------------

function M.version_check()
  local v = vim.version()
  local have = ("%d.%d.%d"):format(v.major, v.minor, v.patch)
  local ok = vim.version.ge(v, M.min_nvim)
  return {
    id = "nimble:nvim",
    level = ok and "ok" or "error",
    status = ok and "ok" or "too old",
    name = "Neovim " .. have,
    text = ok and ("Nimble Vim needs " .. M.min_nvim .. " or newer") or nil,
    todo = not ok and ("update Neovim to " .. M.min_nvim .. " or newer") or nil,
    advice = not ok and ("update Neovim to " .. M.min_nvim .. " or newer") or nil,
  }
end

-- The icons need a Nerd Font in the terminal. Neovim cannot see which font that is, so this is a
-- note to check by eye, not a pass or a fail: the leaf in it shows as a leaf only in a Nerd Font.
function M.font_check()
  local leaf = require("nimblevim.ui.icons").get("ui.nimble_vim").glyph
  return {
    id = "nimble:font",
    level = "info",
    status = "check it yourself",
    name = "Nerd Font",
    text = "Nimble Vim draws its icons with a Nerd Font (version 3) and has no text fallback; Neovim cannot see "
      .. "your terminal's font",
    todo = ("if %s does not show as a leaf, set a Nerd Font as your terminal's font"):format(leaf),
  }
end

-- nimble.json: whether it reads, and module ids in it that do not exist.
function M.config_check()
  local path = state.path()
  local row = { id = "nimble:json", name = "nimble.json" }
  local f = io.open(path, "r")
  local text = f and f:read("*a") or ""
  if f then
    f:close()
  end
  if vim.trim(text) == "" then
    row.level, row.status, row.text = "ok", "ok", "not written yet: every module uses its default"
    return { row }
  end
  local ok, data = pcall(vim.json.decode, text, { luanil = { object = true, array = true } })
  if not ok or type(data) ~= "table" or (vim.islist(data) and #data > 0) then
    row.level, row.status = "error", "unreadable"
    row.text = ok and "not a JSON object" or ("not valid JSON: " .. tostring(data):gsub("\n.*", ""))
    row.todo = "fix or delete it; until then every module uses its default"
    row.advice = "fix or delete " .. path .. "; until then every module uses its default"
    return { row }
  end
  row.level, row.status, row.text = "ok", "ok", "read without problems"
  local rows = { row }
  local saved = type(data.modules) == "table" and vim.tbl_keys(data.modules) or {}
  for _, id in ipairs(type(data.off_after_restart) == "table" and data.off_after_restart or {}) do
    saved[#saved + 1] = id
  end
  table.sort(saved)
  local seen = {}
  for _, id in ipairs(saved) do
    if type(id) == "string" and not seen[id] and not modules.get(id) then
      seen[id] = true
      rows[#rows + 1] = {
        id = "nimble:unknown:" .. id,
        level = "warn",
        status = "unknown",
        name = id,
        text = "nimble.json names a module that does not exist",
        todo = "remove it from nimble.json",
        advice = "remove " .. id .. " from " .. path,
      }
    end
  end
  return rows
end

-- Module files that could not be loaded, and why.
function M.skipped()
  local out = vim.deepcopy(modules.skipped())
  table.sort(out, function(a, b)
    return a.id < b.id
  end)
  return out
end

function M.modules_check()
  local skipped = M.skipped()
  if #skipped == 0 then
    return {
      {
        id = "nimble:modules",
        level = "ok",
        status = "ok",
        name = "Modules",
        text = ("all %d module files load"):format(#modules.all()),
      },
    }
  end
  local rows = {}
  for _, s in ipairs(skipped) do
    rows[#rows + 1] = {
      id = "nimble:skipped:" .. s.id,
      level = "error",
      status = "skipped",
      name = s.id,
      text = s.why,
      todo = "fix " .. s.id:gsub("%.", "/", 1) .. ".lua",
      advice = "fix " .. s.path,
    }
  end
  return rows
end

local function label(lhs)
  local ok, ui = pcall(require, "nimblevim.panel.ui")
  return ok and ui.label(lhs) or lhs
end

local function mode_word(mode)
  local ok, ui = pcall(require, "nimblevim.panel.ui")
  return ok and ui.modes({ mode }) or mode
end

-- Key clashes between Nimble's own keys, the running modules' keys and yours.
function M.keys_check()
  local keys = require("nimblevim.keys")
  local run = running()
  local owners_list, seen = {}, {}
  for _, k in ipairs(keys.list()) do
    if not seen[k.owner] and (k.owner == "core" or k.owner == "user" or run[k.owner]) then
      seen[k.owner] = true
      owners_list[#owners_list + 1] = k.owner
    end
  end
  local function key_of(owner)
    return owner == "user" and "your key" or ("the " .. M.name_of(owner) .. " key")
  end
  local rows, waits = {}, {}
  for _, c in ipairs(keys.clashes(owners_list)) do
    local a, b = c.owners[1], c.owners[2]
    local yours = a == "user" or b == "user"
    local name = ("%s (%s)"):format(label(c.lhs), mode_word(c.mode))
    local row
    if c.kind == "duplicate" then
      row = { id = "nimble:clash:" .. name .. ":" .. a .. ":" .. b, name = name, status = "clash", level = "warn" }
      if yours then
        row.level, row.status = "info", "yours"
        row.text = ("your key replaces %s"):format(key_of(a == "user" and b or a))
      else
        row.text = ("set by both %s and %s"):format(M.name_of(a), M.name_of(b))
        row.todo = "move one in lua/user/keys.lua"
      end
    else
      -- One row per waiting key and other owner, listing every longer key.
      local id = "nimble:clash:waits:" .. name .. ":" .. a .. ":" .. b
      row = waits[id]
      if row then
        table.insert(row.longer, label(c.other_lhs))
      else
        row = { id = id, name = name, status = "clash", level = "warn", a = a, b = b, longer = { label(c.other_lhs) } }
        row.todo = yours and "pick another key" or "move one in lua/user/keys.lua"
        waits[id] = row
      end
    end
    if not vim.list_contains(rows, row) then
      rows[#rows + 1] = row
    end
  end
  for _, row in pairs(waits) do
    local n = #row.longer
    row.text = ("%s waits for more keys: %s %s with it"):format(
      key_of(row.a),
      table.concat(row.longer, ", ") .. " (" .. M.name_of(row.b) .. ")",
      n == 1 and "starts" or "start"
    )
    row.text = row.text:sub(1, 1):upper() .. row.text:sub(2)
    row.a, row.b, row.longer = nil, nil, nil
  end
  for _, row in ipairs(rows) do
    row.advice = row.todo and (row.todo:find("keys.lua", 1, true) and row.todo or (row.todo .. " in lua/user/keys.lua"))
  end
  if #rows == 0 then
    rows[1] = { id = "nimble:keys", level = "ok", status = "ok", name = "Keys", text = "no two keys collide" }
  end
  return rows
end

-- Modules saved as off that still run because an on module needs them.
function M.needed_check()
  local data = state.read()
  local saved = type(data.modules) == "table" and data.modules or {}
  local rows = {}
  for _, mod in ipairs(modules.all()) do
    if saved[mod.id] == false and modules.running(mod.id) then
      local by = modules.needed_by(mod.id)
      rows[#rows + 1] = {
        id = "nimble:needed:" .. mod.id,
        level = "info",
        status = "kept on",
        name = mod.name,
        text = "saved as off, " .. (#by > 0 and ("needed by " .. names(by)) or "needed by another module"),
        todo = #by > 0 and ("switch off " .. names(by) .. " to let it go") or nil,
      }
    end
  end
  return rows
end

function M.nimble()
  local rows = { M.version_check(), M.font_check() }
  for _, check in ipairs({ M.config_check, M.modules_check, M.keys_check, M.needed_check }) do
    vim.list_extend(rows, check())
  end
  return rows
end

-- :checkhealth nimblevim ----------------------------------------------------------------------

local function report(rows, empty)
  local h = vim.health
  if #rows == 0 and empty then
    h.ok(empty)
  end
  for _, r in ipairs(rows) do
    local msg = ("%s: %s"):format(r.name, r.status)
    if r.text and r.text ~= "" then
      msg = msg .. " - " .. r.text
    end
    if r.level == "ok" then
      h.ok(msg)
    elseif r.level == "warn" then
      h.warn(msg, r.advice or r.todo)
    elseif r.level == "error" then
      h.error(msg, r.advice or r.todo)
    else
      h.info(msg .. ((r.advice or r.todo) and (" (" .. (r.advice or r.todo) .. ")") or ""))
    end
  end
end

function M.check()
  vim.health.start("Nimble Vim")
  report(M.nimble())

  vim.health.start("Tools")
  report(M.tools(), "no running module installs tools")

  vim.health.start("Programs on your PATH")
  report(M.programs_check())

  vim.health.start("Plugin updates")
  report(M.updates())

  vim.health.start("Gone quiet (no upstream commit for over a year)")
  local plugins = M.plugins()
  if not plugins then
    vim.health.info("lazy.nvim is not loaded")
    return
  end
  M.scan_wait(plugins)
  local rows = M.quiet(plugins)
  for _, r in ipairs(rows) do
    vim.health.warn(("%s: last upstream commit %s, brought in by %s"):format(r.name, r.status, r.text))
  end
  if #rows == 0 then
    vim.health.ok(("none of %d plugins"):format(#plugins))
  elseif vim.iter(rows):any(function(r)
    return not r.kept
  end) then
    vim.health.info("Due for replacement before version 1.")
  end
end

return M
