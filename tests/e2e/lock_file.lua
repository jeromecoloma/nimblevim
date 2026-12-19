-- A plain start with the default modules leaves the starter's lazy-lock.json as it is. lazy.nvim
-- rewrites the file after every install round; it must keep the pins of plugins it did not install:
-- those of modules that are off (neotest), of plugins this machine has no use for (flutter-tools
-- without Flutter), and, on a fresh install, of the plugins left for the next round.
local t = require("e2e.helper")

t.check("lazy.nvim has nothing left to install", t.wait_lazy(300000))

local starter = vim.env.NIMBLEVIM_STARTER
t.check("run.sh names the starter", starter and vim.fn.filereadable(starter .. "/lazy-lock.json") == 1, starter)
local original = table.concat(vim.fn.readfile(starter .. "/lazy-lock.json", "b"), "\n")
local pins = vim.json.decode(original)

local function read(path)
  return vim.fn.filereadable(path) == 1 and table.concat(vim.fn.readfile(path, "b"), "\n") or nil
end

-- Lines of a that b lacks, and of b that a lacks.
local function diff(a, b)
  local out = {}
  local la, lb = vim.split(a or "", "\n"), vim.split(b or "", "\n")
  local sa, sb = {}, {}
  for _, l in ipairs(la) do
    sa[l] = true
  end
  for _, l in ipairs(lb) do
    sb[l] = true
  end
  for _, l in ipairs(la) do
    if not sb[l] then
      out[#out + 1] = "- " .. l
    end
  end
  for _, l in ipairs(lb) do
    if not sa[l] then
      out[#out + 1] = "+ " .. l
    end
  end
  return table.concat(out, "\n")
end

-- In this session (Nimble Vim from this checkout): a lock write keeps the pins of every plugin
-- lazy.nvim does not manage and have installed.
local Config = require("lazy.core.config")
local Lock = require("lazy.manage.lock")
local path = Config.options.lockfile
local before = read(path)
vim.fn.writefile(vim.split(original, "\n"), path, "b")
Lock._loaded = false
Lock.update()
local now = vim.json.decode(read(path))
local lost = {}
for name, pin in pairs(pins) do
  local p = Config.plugins[name]
  if not (p and p._.installed and not p._.is_local) and not vim.deep_equal(now[name], pin) then
    lost[#lost + 1] = name
  end
end
table.sort(lost)
t.check("pins of plugins not installed stay", #lost == 0, table.concat(lost, ", "))
t.check("tools.test is off and neotest keeps its pin", not Config.plugins.neotest and now.neotest ~= nil)
t.check("Nimble Vim keeps its pin", vim.deep_equal(now.nimblevim, pins.nimblevim), vim.inspect(now.nimblevim))
vim.fn.writefile(vim.split(before or original, "\n"), path, "b")
Lock._loaded = false

-- A fresh install from GitHub, as a user's first start: Nimble Vim on its pinned commit, then its
-- plugins. Its own root; lazy.nvim copied from this one, so only the plugins are downloaded.
local fresh = vim.fs.joinpath(t.root, "lk")
vim.fn.delete(fresh, "rf")
local config = fresh .. "/config/nimble"
vim.fn.mkdir(config, "p")
vim.fn.mkdir(fresh .. "/data/nimble/lazy", "p")
local function sh(cmd)
  local res = vim.system(cmd, { text = true }):wait()
  return res.code == 0, (res.stderr or "") .. (res.stdout or "")
end
t.check("starter copied", sh({ "cp", "-R", starter .. "/.", config }))
vim.fn.delete(config .. "/.git", "rf")
vim.fn.writefile({ "{}" }, config .. "/nimble.json")
t.check("lazy.nvim copied", sh({ "cp", "-R", Config.me, fresh .. "/data/nimble/lazy/lazy.nvim" }))

local env = {
  XDG_CONFIG_HOME = fresh .. "/config",
  XDG_DATA_HOME = fresh .. "/data",
  XDG_STATE_HOME = fresh .. "/state",
  XDG_CACHE_HOME = fresh .. "/cache",
  NVIM_APPNAME = "nimble",
  NIMBLEVIM_DEV = "",
}
local function start()
  return vim.system({ "nvim", "--headless", "+qa!" }, { env = env, stdin = false, text = true }):wait(240000)
end

local res = start()
t.check("first start exits", res.code == 0, res.code)
local lock = read(config .. "/lazy-lock.json")
t.check("first start installs Nimble Vim", vim.fn.isdirectory(fresh .. "/data/nimble/lazy/nimblevim") == 1, res.stderr)
t.check("first start leaves lazy-lock.json as the starter's", lock == original, diff(original, lock))

local head = {}
for name, pin in pairs(pins) do
  local dir = fresh .. "/data/nimble/lazy/" .. name
  if vim.fn.isdirectory(dir) == 1 then
    local _, out = sh({ "git", "-C", dir, "rev-parse", "HEAD" })
    if vim.trim(out) ~= pin.commit then
      head[#head + 1] = name
    end
  end
end
table.sort(head)
t.check("every installed plugin is on its pinned commit", #head == 0, table.concat(head, ", "))

res = start()
t.check("second start exits", res.code == 0, res.code)
lock = read(config .. "/lazy-lock.json")
t.check("second start leaves lazy-lock.json as the starter's", lock == original, diff(original, lock))
