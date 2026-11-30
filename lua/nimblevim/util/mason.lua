-- Installs, in the background, the Mason packages that on modules list in their tools field.
local M = {}

local asked = {} -- asked for and not finished yet
M.failed = {} -- tool name -> why Mason could not install it, this session

local function notify(msg, level)
  vim.schedule(function()
    vim.notify("Nimble Vim: " .. msg, level or vim.log.levels.INFO)
  end)
end

function M.wanted()
  local out, seen = {}, {}
  for _, mod in ipairs(require("nimblevim.modules").enabled()) do
    for _, name in ipairs(mod.tools or {}) do
      if not seen[name] then
        seen[name] = true
        out[#out + 1] = name
      end
    end
  end
  return out
end

local function done(name)
  return function(ok, err)
    asked[name] = nil
    M.failed[name] = not ok and tostring(err) or nil
    if not ok then
      return notify(("Mason could not install %s: %s"):format(name, tostring(err)), vim.log.levels.WARN)
    end
    notify("installed " .. name)
    vim.schedule(function()
      if package.loaded["nimblevim.util.lsp"] then
        require("nimblevim.util.lsp").reattach()
      end
    end)
  end
end

---@param names string[] Mason package names
function M.install(names)
  local registry = require("mason-registry")
  local todo = vim.tbl_filter(function(name)
    return not asked[name] and not registry.is_installed(name)
  end, names)
  if #todo == 0 then
    return
  end
  for _, name in ipairs(todo) do
    asked[name] = true
  end
  registry.refresh(vim.schedule_wrap(function()
    local started = {}
    for _, name in ipairs(todo) do
      local ok, pkg = pcall(registry.get_package, name)
      if not ok then
        notify(("Mason has no package %q"):format(name), vim.log.levels.WARN)
      elseif not pkg:is_installed() and not pkg:is_installing() then
        pkg:install({}, done(name))
        started[#started + 1] = name
      end
    end
    if #started > 0 then
      notify("installing " .. table.concat(started, ", "))
    end
  end))
end

-- Called once Mason is set up: installs what is missing now, and again whenever lazy.nvim
-- re-reads the spec, as it does when a module is switched on live.
function M.start()
  M.install(M.wanted())
  vim.api.nvim_create_autocmd("User", {
    group = vim.api.nvim_create_augroup("nimblevim.mason", { clear = true }),
    pattern = "LazyPlugins",
    callback = function()
      M.install(M.wanted())
    end,
  })
end

return M
