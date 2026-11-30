-- Run with: make test
-- Starts three fresh Neovim sessions on lazy.nvim, in temp XDG folders, sharing one nimble.json:
-- switch a module on live, start again with it on, switch it off and start once more.
local root = vim.fn.getcwd()
local session = arg[1]

local function check(name, ok, detail)
  if not ok then
    io.stderr:write("FAIL " .. name .. (detail and (": " .. tostring(detail)) or "") .. "\n")
    os.exit(1)
  end
  io.stdout:write("ok   " .. name .. "\n")
end

if not session then
  local lazy = vim.env.LAZY_PATH or (vim.env.HOME .. "/.local/share/nimble/lazy/lazy.nvim")
  if vim.fn.isdirectory(lazy) == 0 then
    io.stdout:write("skip live: lazy.nvim not found\n")
    os.exit(0)
  end
  local dir = vim.fn.tempname()
  local function run(cmd, name)
    local out = vim.system(cmd, { text = true }):wait()
    if out.code ~= 0 then
      vim.fn.delete(dir, "rf")
      check(name, false, out.stderr)
    end
  end
  vim.fn.mkdir(dir, "p")
  run({ "cp", "-R", lazy, dir .. "/lazy.nvim" }, "copy lazy.nvim to the temp folder")

  -- Git repos the demo modules install from, so the install path runs offline. demo.offline's repo
  -- is moved into place mid-session, as if the network came back.
  local function repo(path, name)
    vim.fn.mkdir(path .. "/plugin", "p")
    vim.fn.mkdir(path .. "/lua", "p")
    vim.fn.writefile({ ('require("nimblevim_%s")'):format(name) }, ("%s/plugin/nimblevim_%s.lua"):format(path, name))
    local var = ("vim.g.nimblevim_%s_loaded"):format(name)
    vim.fn.writefile(
      { ("%s = (%s or 0) + 1"):format(var, var), "return {}" },
      ("%s/lua/nimblevim_%s.lua"):format(path, name)
    )
    local git = { "git", "-C", path, "-c", "user.name=nimblevim", "-c", "user.email=nimblevim@localhost" }
    for _, args in ipairs({
      { "init", "-q" },
      { "add", "." },
      { "-c", "commit.gpgsign=false", "commit", "-q", "-m", name },
    }) do
      run(vim.list_extend(vim.deepcopy(git), args), "git " .. args[#args > 2 and 3 or 1] .. " " .. name)
    end
  end
  repo(dir .. "/repos/gitplug", "gitplug")
  repo(dir .. "/repos/offline-later", "offline")

  local user = dir .. "/config/nimble/lua/user"
  vim.fn.mkdir(user, "p")
  -- Nimble Vim's own modules start off, so nothing is cloned from the network.
  local off = {}
  for _, path in ipairs(vim.fn.glob(root .. "/lua/nimblevim/modules/*/*.lua", true, true)) do
    off[vim.fn.fnamemodify(path, ":h:t") .. "." .. vim.fn.fnamemodify(path, ":t:r")] = false
  end
  vim.fn.writefile({ vim.json.encode({ modules = off }) }, dir .. "/config/nimble/nimble.json")
  vim.fn.writefile({
    'return { { "n", "<leader>zu", "<cmd>let g:nimblevim_user_zu = 1<cr>", desc = "User zu" } }',
  }, user .. "/keys.lua")

  local env = {
    NVIM_APPNAME = "nimble",
    LAZY_PATH = dir .. "/lazy.nvim",
    NIMBLEVIM_LIVE_REPOS = dir .. "/repos",
    XDG_CONFIG_HOME = dir .. "/config",
    XDG_DATA_HOME = dir .. "/data",
    XDG_STATE_HOME = dir .. "/state",
    XDG_CACHE_HOME = dir .. "/cache",
  }
  for _, name in ipairs({ "first", "second", "third" }) do
    local cmd = { vim.v.progpath, "--headless", "--clean", "-l", root .. "/tests/live.lua", name }
    local out = vim.system(cmd, { env = env, text = true }):wait()
    -- Only the checks: lazy.nvim prints its install log to stdout when headless.
    for line in out.stdout:gmatch("[^\n]+") do
      if vim.startswith(line, "ok   ") then
        io.stdout:write(line .. "\n")
      end
    end
    if out.code ~= 0 then
      io.stderr:write(out.stdout .. out.stderr)
      vim.fn.delete(dir, "rf")
      check("live " .. name .. " session exits cleanly", false, "exit code " .. out.code)
    end
  end
  vim.fn.delete(dir, "rf")
  return
end

local xdg = vim.env.XDG_CONFIG_HOME
check(session .. ": config is a temp folder", xdg and vim.startswith(vim.fn.stdpath("config"), xdg), xdg)

local notes = {}
vim.notify = function(msg)
  notes[#notes + 1] = msg
end
local function noted(text)
  return vim.iter(notes):any(function(msg)
    return msg:find(text, 1, true) ~= nil
  end)
end

vim.opt.rtp:prepend(vim.env.LAZY_PATH)
vim.g.mapleader = " "
-- The real colour scheme would be cloned from the network.
package.loaded["nimblevim.theme"] = {
  spec = function()
    return {}
  end,
}
require("lazy").setup({
  spec = {
    { dir = root, name = "nimblevim", lazy = false, priority = 10000, opts = {}, import = "nimblevim.plugins" },
  },
  change_detection = { enabled = false },
  rocks = { enabled = false },
  performance = { rtp = { paths = { root .. "/tests/fixtures/live" } } },
})

local Config = require("lazy.core.config")
local modules = require("nimblevim.modules")
local state = require("nimblevim.state")

-- nimble.json without the stored switch-offs of Nimble Vim's own modules.
local function on_disk()
  local f = io.open(state.path(), "r")
  local text = f and f:read("*a") or ""
  if f then
    f:close()
  end
  local data = vim.trim(text) == "" and {} or vim.json.decode(text)
  for id, value in pairs(data.modules or {}) do
    if not vim.startswith(id, "demo.") and value == false then
      data.modules[id] = nil
    end
  end
  if data.modules and vim.tbl_isempty(data.modules) then
    data.modules = nil
  end
  return text, data
end
local function demo_key()
  return vim.fn.maparg(" zl", "n", false, true).desc
end
local function user_key()
  return vim.fn.maparg(" zu", "n", false, true).desc
end

check(session .. ": nimble.json is in the temp folder", vim.startswith(state.path(), xdg), state.path())
check(session .. ": Nimble Vim is set up", vim.fn.maparg(",v", "n") == "yyp", vim.inspect(notes))

if session == "first" then
  check("demo plugin is not known to lazy at start", Config.plugins["nimblevim-live"] == nil)
  check("demo plugin is not loaded at start", vim.g.nimblevim_live_loaded == nil)
  check("demo key is not mapped at start", demo_key() == nil)
  check("demo module is off at start", not modules.is_on("demo.live"))
  check("user key is set at start", user_key() == "User zu", user_key())

  local r = modules.enable("demo.live")
  check("enable() reports ok and live", r.ok and r.live, vim.inspect(r) .. vim.inspect(notes))
  local text, data = on_disk()
  check("nimble.json has the module on", (data.modules or {})["demo.live"] == true, text)
  check("nimble.json does not store what it needs", (data.modules or {})["demo.helper"] == nil, text)
  local plugin = Config.plugins["nimblevim-live"]
  check("lazy knows the demo plugin", plugin ~= nil and plugin.nimblevim_module == "demo.live")
  check("lazy has loaded the demo plugin", plugin and plugin._.loaded ~= nil)
  check(
    "the plugin's side effect is visible",
    vim.g.nimblevim_live_loaded == 1 and vim.fn.exists(":NimbleLiveDemo") == 2,
    vim.g.nimblevim_live_loaded
  )
  check("demo key is mapped", demo_key() == "Run the live demo command")
  vim.api.nvim_feedkeys(" zl", "mx", false)
  check("demo key runs the plugin's command", vim.g.nimblevim_live_ran == true)
  check("the needed module's key is mapped", vim.fn.maparg(" zh", "n", false, true).desc == "Live demo helper")
  check("user key still wins after a live switch-on", user_key() == "User zu", user_key())

  local again = modules.enable("demo.live")
  local text_again = on_disk()
  check("enabling again is a no-op", again.ok and again.message:find("already on", 1, true) ~= nil, again.message)
  check("enabling again leaves nimble.json alone", text_again == text)
  check("enabling again does not load the plugin twice", vim.g.nimblevim_live_loaded == 1)
  vim.cmd("NimbleOn demo.live")
  check(":NimbleOn prints the result", noted("Nimble Vim: demo.live is already on"), vim.inspect(notes))

  local gitdir = Config.options.root .. "/nimblevim-gitplug"
  check("git demo plugin is not installed at start", vim.fn.isdirectory(gitdir) == 0, gitdir)
  r = modules.enable("demo.gitplug")
  check("switching on installs a missing plugin", r.ok and r.live, vim.inspect(r) .. vim.inspect(notes))
  check("the plugin is cloned", vim.fn.isdirectory(gitdir .. "/.git") == 1, gitdir)
  check("the installed plugin is loaded", vim.g.nimblevim_gitplug_loaded == 1, vim.g.nimblevim_gitplug_loaded)
  check("git demo off at the next start", modules.disable("demo.gitplug") == true)

  local function offline_key()
    return vim.fn.maparg(" zo", "n")
  end
  r = modules.enable("demo.offline")
  check(
    "a failed install saves the module and asks for a restart",
    r.ok and not r.live and r.message:find("restart to finish", 1, true) ~= nil and modules.is_on("demo.offline"),
    vim.inspect(r)
  )
  check("a failed install sets no keys", offline_key() == "")
  r = modules.enable("demo.offline")
  check(
    "switching on again while still offline asks for a restart again",
    r.ok and not r.live and r.message:find("restart to finish", 1, true) ~= nil,
    vim.inspect(r)
  )
  pcall(require, "nimblevim_offline")
  vim.uv.fs_rename(vim.env.NIMBLEVIM_LIVE_REPOS .. "/offline-later", vim.env.NIMBLEVIM_LIVE_REPOS .. "/offline")
  r = modules.enable("demo.offline")
  check(
    "switching on again once online finishes the switch-on",
    r.ok and r.live and r.message == "demo.offline is on",
    vim.inspect(r)
  )
  check("the late plugin is loaded", vim.g.nimblevim_offline_loaded == 1, vim.g.nimblevim_offline_loaded)
  check("the late module's key is mapped", offline_key() ~= "")
  check("offline demo off at the next start", modules.disable("demo.offline") == true)
elseif session == "second" then
  check("demo module starts on", modules.is_on("demo.live"))
  check("demo plugin loads at start", vim.g.nimblevim_live_loaded == 1)
  check("demo key is mapped at start", demo_key() == "Run the live demo command")
  check("user key wins at start", user_key() == "User zu", user_key())
  check("git demo plugin is off after the restart", Config.plugins["nimblevim-gitplug"] == nil)
  check("offline demo is off after the restart", Config.plugins["nimblevim-offline"] == nil)

  check("disable() returns true", modules.disable("demo.live") == true)
  local text, data = on_disk()
  check(
    "disable() only marks off_after_restart",
    vim.deep_equal(data, { modules = { ["demo.live"] = true }, off_after_restart = { "demo.live" } }),
    text
  )
  check("demo key stays mapped until restart", demo_key() == "Run the live demo command")
  require("lazy.core.plugin").load()
  check("a mid-session lazy re-read keeps the mark", on_disk() == text, on_disk())
  check("a mid-session lazy re-read keeps the plugin", Config.plugins["nimblevim-live"] ~= nil)
elseif session == "third" then
  local text, data = on_disk()
  check("the next start turns it off and clears the mark", vim.tbl_isempty(data), text)
  check("demo module is off", not modules.is_on("demo.live"))
  check("demo plugin is not known to lazy", Config.plugins["nimblevim-live"] == nil)
  check("demo plugin is not loaded", vim.g.nimblevim_live_loaded == nil)
  check("demo key is not mapped", demo_key() == nil)
end
