-- nimble.json: only what differs from the module defaults.
local M = {}

local function warn(msg)
  vim.notify("Nimble Vim: " .. msg, vim.log.levels.WARN)
end

function M.path()
  return vim.g.nimblevim_state_path or (vim.fn.stdpath("config") .. "/nimble.json")
end

-- Returns the decoded table, or nil and a reason when the file is not a JSON object.
local function load()
  local f = io.open(M.path(), "r")
  if not f then
    return {}
  end
  local text = f:read("*a") or ""
  f:close()
  if vim.trim(text) == "" then
    return {}
  end
  local ok, data = pcall(vim.json.decode, text, { luanil = { object = true, array = true } })
  if not ok then
    return nil, data
  end
  if type(data) ~= "table" then
    return nil, "not a JSON object"
  end
  return data
end

-- Why nimble.json cannot be read, as one line, or nil when it reads (or is not there yet).
-- While it cannot be read, nothing is saved to it, so the file is never overwritten.
function M.problem()
  local data, err = load()
  if data then
    return nil
  end
  return (tostring(err):gsub("\n.*", ""))
end

local warned = {}
local shown = false

-- While the panel is open it shows the problem itself, so read() does not warn about it then.
function M.shown(on)
  shown = on == true
end

function M.read()
  local data, err = load()
  if not data then
    local msg = ("%s is not valid JSON, using the defaults (%s)"):format(M.path(), err)
    if not warned[msg] then
      warned[msg] = true
      if not shown then
        warn(msg)
      end
    end
    return {}
  end
  return data
end

local function is_scalar(v)
  return type(v) ~= "table" or vim.tbl_isempty(v)
end

local function encode(v, indent)
  if type(v) ~= "table" then
    return vim.json.encode(v)
  end
  if vim.tbl_isempty(v) then
    return "{}"
  end
  local inner = indent .. "  "
  local parts = {}
  if vim.islist(v) then
    local inline = vim.iter(v):all(is_scalar)
    for _, item in ipairs(v) do
      parts[#parts + 1] = (inline and "" or inner) .. encode(item, inner)
    end
    if inline then
      return "[" .. table.concat(parts, ", ") .. "]"
    end
    return "[\n" .. table.concat(parts, ",\n") .. "\n" .. indent .. "]"
  end
  local keys = vim.tbl_map(tostring, vim.tbl_keys(v))
  table.sort(keys)
  for _, key in ipairs(keys) do
    local value = v[key]
    if value == nil then
      value = v[tonumber(key)]
    end
    parts[#parts + 1] = inner .. vim.json.encode(key) .. ": " .. encode(value, inner)
  end
  return "{\n" .. table.concat(parts, ",\n") .. "\n" .. indent .. "}"
end

local function prune(data)
  if type(data.settings) == "table" then
    for id, values in pairs(data.settings) do
      if type(values) == "table" and vim.tbl_isempty(values) then
        data.settings[id] = nil
      end
    end
  end
  for key, value in pairs(data) do
    if type(value) == "table" and vim.tbl_isempty(value) then
      data[key] = nil
    end
  end
  return data
end

function M.write(tbl)
  local path = M.path()
  vim.fn.mkdir(vim.fn.fnamemodify(path, ":h"), "p")
  local f, err = io.open(path, "w")
  if not f then
    warn(("could not write %s (%s)"):format(path, err))
    return false
  end
  f:write(encode(prune(tbl or {}), "") .. "\n")
  f:close()
  return true
end

local function update(fn)
  local data, err = load()
  if not data then
    warn(("%s is not valid JSON, change not saved (%s)"):format(M.path(), err))
    return false
  end
  fn(data)
  return M.write(data)
end

local function section(tbl, key)
  if type(tbl[key]) ~= "table" then
    tbl[key] = {}
  end
  return tbl[key]
end

function M.set_module(id, on, default)
  return update(function(data)
    local modules = section(data, "modules")
    if on == default then
      modules[id] = nil
    else
      modules[id] = on
    end
  end)
end

function M.set_setting(id, key, value, default)
  return update(function(data)
    local values = section(section(data, "settings"), id)
    if vim.deep_equal(value, default) then
      values[key] = nil
    else
      values[key] = value
    end
  end)
end

function M.mark_off_after_restart(id)
  return update(function(data)
    local list = section(data, "off_after_restart")
    if not vim.list_contains(list, id) then
      list[#list + 1] = id
      table.sort(list)
    end
  end)
end

function M.unmark_off_after_restart(id)
  return update(function(data)
    data.off_after_restart = vim.tbl_filter(function(item)
      return item ~= id
    end, section(data, "off_after_restart"))
  end)
end

return M
