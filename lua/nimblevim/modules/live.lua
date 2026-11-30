-- Adds the plugins of modules switched on mid-session to the running lazy.nvim.
-- lazy.nvim has no public call to re-read its spec and start new plugins, so this reaches into
-- lazy.core.{config,plugin,loader,cache}. Verified against lazy.nvim 306a055, the commit the
-- starter's lazy-lock.json pins and the e2e tests run on. Any error here means "saved, restart to
-- finish", never a broken session.
local M = {}

local function add(ids)
  if not package.loaded["lazy"] then
    return false, "lazy.nvim is not running"
  end
  local Config = require("lazy.core.config")
  local Loader = require("lazy.core.loader")
  local Plugin = require("lazy.core.plugin")
  if not (Config.spec and Loader.init_done) then
    return false, "lazy.nvim has not finished starting"
  end

  -- Re-imports nimblevim.plugins with loadfile, so spec() sees the new nimble.json.
  Plugin.load()
  Config.spec:report()

  local missing = {}
  for name, plugin in pairs(Config.plugins) do
    if not plugin._.installed then
      missing[#missing + 1] = name
    end
  end
  if #missing > 0 then
    require("lazy").install({ plugins = missing, wait = true, show = false, clear = false, lockfile = true })
    local Cache = require("lazy.core.cache")
    for _, name in ipairs(missing) do
      local plugin = Config.plugins[name]
      if not (plugin and plugin._.installed) then
        return false, "could not install " .. name
      end
      Cache.reset(plugin.dir)
    end
  end

  local wanted = {}
  for _, id in ipairs(ids) do
    wanted[id] = true
  end
  -- A plugin named by several modules carries the tag of the last one merged, so each fragment is looked at.
  local function is_wanted(plugin)
    if wanted[plugin.nimblevim_module] then
      return true
    end
    for _, fid in ipairs(plugin._.frags or {}) do
      local frag = Config.spec.meta.fragments:get(fid)
      if frag and wanted[frag.spec.nimblevim_module] then
        return true
      end
    end
    return false
  end
  local start = {}
  for _, plugin in pairs(Config.plugins) do
    if not plugin._.loaded and is_wanted(plugin) then
      start[#start + 1] = plugin
    end
  end
  table.sort(start, function(a, b)
    return (a.priority or 50) > (b.priority or 50)
  end)
  -- What :Lazy reload does for a plugin: set up its handlers, run init, load it now unless it is lazy.
  for _, plugin in ipairs(start) do
    Loader.reload(plugin)
    if plugin.lazy == false and plugin._.cond ~= false and not plugin._.loaded then
      return false, "could not load " .. plugin.name
    end
  end
  return true
end

---@param ids string[] modules now on, whose plugins are not in lazy.nvim yet
---@return boolean live, string? why not
function M.add(ids)
  local ok, live, why = pcall(add, ids)
  if not ok then
    return false, "lazy.nvim did not take the new plugins: " .. tostring(live)
  end
  return live, why
end

return M
