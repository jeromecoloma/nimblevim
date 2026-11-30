-- Loaded by tests/e2e/run.sh inside a real Nimble Vim. Tests use it as require("e2e.helper").
local M = {}

M.root = vim.env.NIMBLE_E2E_ROOT
M.repo = vim.env.NIMBLEVIM_DEV
M.test = vim.env.NIMBLE_E2E_TEST
M.name = M.test and vim.fn.fnamemodify(M.test, ":t:r") or "e2e"

local finished = false

local function out(line)
  local f = vim.env.NIMBLE_E2E_OUT and io.open(vim.env.NIMBLE_E2E_OUT, "a")
  if f then
    f:write(line .. "\n")
    f:close()
  else
    io.stdout:write(line .. "\n")
  end
end

function M.fail(name, detail)
  if finished then
    return
  end
  finished = true
  out("FAIL " .. name .. (detail ~= nil and (": " .. tostring(detail)) or ""))
  vim.cmd("cquit 1")
end

function M.check(name, ok, detail)
  if not ok then
    return M.fail(name, detail)
  end
  out("ok   " .. name)
end

function M.done()
  if finished then
    return
  end
  finished = true
  out("PASS " .. M.name)
  vim.cmd("qall!")
end

-- Waits up to ms for predicate() to be true, running the event loop meanwhile.
function M.wait(ms, predicate, interval)
  return vim.wait(ms, function()
    local ok, res = pcall(predicate)
    return ok and res and true or false
  end, interval or 50)
end

function M.edit(path)
  vim.cmd.edit(vim.fn.fnameescape(path))
  return vim.api.nvim_get_current_buf()
end

-- Feeds keys as typed, with mappings, and runs them now.
function M.keys(str)
  vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes(str, true, false, true), "x", false)
end

-- Plugins lazy.nvim knows of that are not installed yet, or still have a task running.
function M.lazy_pending()
  local pending = {}
  for name, plugin in pairs(require("lazy.core.config").plugins) do
    local running = vim.iter(plugin._.tasks or {}):any(function(task)
      return task:running()
    end)
    if running or not plugin._.installed then
      pending[#pending + 1] = name
    end
  end
  table.sort(pending)
  return pending
end

-- Waits until lazy.nvim has no plugin left to install or build. Returns ok, pending names.
function M.wait_lazy(ms)
  local ok = M.wait(ms or 120000, function()
    return #M.lazy_pending() == 0
  end, 100)
  return ok, table.concat(M.lazy_pending(), ", ")
end

function M.mason_installed(name)
  local ok, registry = pcall(require, "mason-registry")
  if not ok then
    return false
  end
  local found, pkg = pcall(registry.get_package, name)
  return found and pkg:is_installed() and not pkg:is_installing()
end

-- Waits until Mason has finished installing the package `name`.
function M.wait_mason(name, ms)
  return M.wait(ms or 240000, function()
    return M.mason_installed(name)
  end, 200)
end

-- At run time, after the plugins have loaded: the Nimble keys a plugin has replaced, and the plugin
-- keys that start with a Nimble key, which would make it wait. Two lists of "mode lhs: desc" lines.
function M.key_conflicts()
  local registry = require("nimblevim.keys")
  local function norm(lhs)
    return vim.keycode((lhs:gsub("<[Ll][Ee][Aa][Dd][Ee][Rr]>", vim.g.mapleader)))
  end
  local ours, replaced, longer = {}, {}, {}
  for _, k in ipairs(registry.list()) do
    if k.set then
      ours[k.mode .. norm(k.lhs)] = true
    end
  end
  for _, k in ipairs(registry.list()) do
    if k.set then
      local m = vim.fn.maparg(k.lhs, k.mode, false, true)
      if m.desc ~= k.desc then
        replaced[#replaced + 1] = ("%s %s: %s"):format(k.mode, k.lhs, m.desc or m.rhs or "unmapped")
      end
      local key = norm(k.lhs)
      for _, map in ipairs(vim.api.nvim_get_keymap(k.mode)) do
        local other = norm(map.lhs)
        if #other > #key and other:sub(1, #key) == key and not ours[k.mode .. other] then
          longer[#longer + 1] = ("%s %s: %s"):format(k.mode, map.lhs, map.desc or map.rhs or "")
        end
      end
    end
  end
  return replaced, longer
end

-- Set by run.sh before the config runs: the "+" and "*" registers stay in this nvim, so yanks in a
-- test never reach the system clipboard ('clipboard' is unnamedplus).
local held = {}
local function copy(reg)
  return function(lines, regtype)
    held[reg] = { lines, regtype }
  end
end
local function paste(reg)
  return function()
    return held[reg] or { {}, "v" }
  end
end
M.clipboard = {
  name = "e2e",
  copy = { ["+"] = copy("+"), ["*"] = copy("*") },
  paste = { ["+"] = paste("+"), ["*"] = paste("*") },
}

-- Called by run.sh at VimEnter. A real UI fires UIEnter, which is what starts lazy.nvim's
-- VeryLazy; headless has no UI, so it is fired here before the test runs.
function M.run(path)
  vim.schedule(function()
    if not vim.g.did_very_lazy then
      vim.api.nvim_exec_autocmds("UIEnter", { modeline = false })
      M.wait(10000, function()
        return vim.g.did_very_lazy
      end)
    end
    local ok, err = xpcall(dofile, debug.traceback, path)
    if not ok then
      return M.fail(M.name, "error: " .. tostring(err))
    end
    M.done()
  end)
end

return M
