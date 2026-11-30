local M = {}

local order = {}
local entries = {}

local REGISTRY_ONLY = { wait = true, builtin = true }

-- Modes that cover several others, so "v" and "x" are seen to overlap.
local COVERS = { [""] = { "n", "x", "s", "o" }, v = { "x", "s" }, ["!"] = { "i", "c" } }

local function covered(mode)
  return COVERS[mode] or { mode }
end

local function shared_mode(a, b)
  if a == b then
    return a
  end
  for _, x in ipairs(covered(a)) do
    for _, y in ipairs(covered(b)) do
      if x == y then
        return x
      end
    end
  end
end

local function normalise(lhs)
  local leader = vim.g.mapleader or " "
  lhs = lhs:gsub("<[Ll][Ee][Aa][Dd][Ee][Rr]>", function()
    return leader
  end)
  return vim.keycode(lhs)
end

local function check(key)
  if type(key) ~= "table" then
    return "not a table"
  end
  local modes = type(key[1]) == "table" and key[1] or { key[1] }
  if #modes == 0 then
    return "no mode"
  end
  for _, mode in ipairs(modes) do
    if type(mode) ~= "string" then
      return "bad mode"
    end
  end
  if type(key[2]) ~= "string" or key[2] == "" then
    return "no lhs"
  end
  if key[3] ~= nil and type(key[3]) ~= "string" and type(key[3]) ~= "function" then
    return "rhs must be a string, a function or nil"
  end
  if type(key.desc) ~= "string" or key.desc == "" then
    return "no desc"
  end
end

---@param owner string "core" or a module id
---@param keys table[] key entries
function M.declare(owner, keys)
  local list = {}
  for _, key in ipairs(keys or {}) do
    local problem = check(key)
    if problem then
      local lhs = type(key) == "table" and tostring(key[2]) or "?"
      vim.notify(("nimblevim: %s: skipped key %s: %s"):format(owner, lhs, problem), vim.log.levels.WARN)
    else
      local opts = {}
      for name, value in pairs(key) do
        if type(name) == "string" and not REGISTRY_ONLY[name] then
          opts[name] = value
        end
      end
      list[#list + 1] = {
        owner = owner,
        modes = type(key[1]) == "table" and key[1] or { key[1] },
        lhs = key[2],
        rhs = key[3],
        desc = key.desc,
        opts = opts,
        wait = key.wait == true,
        builtin = key.builtin or false,
        set = false,
      }
    end
  end
  if not entries[owner] then
    order[#order + 1] = owner
  end
  entries[owner] = list
end

---@param owner string
---@return integer count of keys set
function M.apply(owner)
  local count = 0
  for _, e in ipairs(entries[owner] or {}) do
    if e.rhs ~= nil and not e.builtin then
      local ok, err = pcall(vim.keymap.set, e.modes, e.lhs, e.rhs, e.opts)
      if ok then
        e.set = true
        count = count + 1
      else
        vim.notify(("nimblevim: %s: could not set %s: %s"):format(owner, e.lhs, err), vim.log.levels.WARN)
      end
    end
  end
  return count
end

---@param owner? string
function M.list(owner)
  local rows = {}
  for _, name in ipairs(owner and { owner } or order) do
    for _, e in ipairs(entries[name] or {}) do
      for _, mode in ipairs(e.modes) do
        rows[#rows + 1] = { owner = name, mode = mode, lhs = e.lhs, desc = e.desc, set = e.set, builtin = e.builtin }
      end
    end
  end
  return rows
end

---@param owners? string[] defaults to every declared owner but "user", whose keys override on purpose
function M.clashes(owners)
  owners = owners or vim.tbl_filter(function(name)
    return name ~= "user"
  end, order)
  local rows = {}
  for _, name in ipairs(owners) do
    for _, e in ipairs(entries[name] or {}) do
      local key = normalise(e.lhs)
      for _, mode in ipairs(e.modes) do
        rows[#rows + 1] = { e = e, mode = mode, key = key }
      end
    end
  end

  local problems = {}
  for i = 1, #rows do
    for j = i + 1, #rows do
      local a, b = rows[i], rows[j]
      local mode = a.e ~= b.e and shared_mode(a.mode, b.mode)
      if mode then
        if a.key == b.key then
          problems[#problems + 1] =
            { kind = "duplicate", mode = mode, lhs = a.e.lhs, other_lhs = b.e.lhs, owners = { a.e.owner, b.e.owner } }
        else
          local short, long = a, b
          if #a.key > #b.key then
            short, long = b, a
          end
          if long.key:sub(1, #short.key) == short.key and not (short.e.wait and long.e.wait) then
            problems[#problems + 1] = {
              kind = "prefix",
              mode = mode,
              lhs = short.e.lhs,
              other_lhs = long.e.lhs,
              owners = { short.e.owner, long.e.owner },
            }
          end
        end
      end
    end
  end
  return problems
end

function M.reset()
  order = {}
  entries = {}
end

return M
