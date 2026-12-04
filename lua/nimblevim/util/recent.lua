-- Nimble Vim's own record of when each file was last opened, to the microsecond. Neovim's list
-- (v:oldfiles, from shada) keeps times to the second, so files opened within one second come back
-- from it in any order. The start screen and space h list files by this record, newest first, then
-- the rest of v:oldfiles (files opened before the record began) in its order.
--
-- The record: a JSON object { [path] = microseconds } in stdpath("state"), read once, written at
-- exit merged with what other instances wrote meanwhile (the newer time wins), to a temporary file
-- renamed over it. Files that are gone are left out, and only the newest M.limit are kept.
local M = {}

M.limit = 200

local times -- path -> microseconds, read on first use
local changed = false
local last = 0

function M.path()
  return vim.g.nimblevim_recent_path or vim.fs.joinpath(vim.fn.stdpath("state"), "nimble-recent.json")
end

-- The record on disk; empty when it is missing or not what this module writes.
local function read()
  local f = io.open(M.path(), "r")
  if not f then
    return {}
  end
  local text = f:read("*a") or ""
  f:close()
  local ok, data = pcall(vim.json.decode, text)
  local out = {}
  if ok and type(data) == "table" then
    for path, time in pairs(data) do
      if type(path) == "string" and type(time) == "number" then
        out[path] = time
      end
    end
  end
  return out
end

local function record()
  times = times or read()
  return times
end

-- Microseconds since the epoch, always after the last time given out.
local function now()
  local sec, usec = vim.uv.gettimeofday()
  last = math.max(sec * 1000000 + usec, last + 1)
  return last
end

-- { { path, time } }, newest first.
local function newest_first(map)
  local list = {}
  for path, time in pairs(map) do
    list[#list + 1] = { path, time }
  end
  table.sort(list, function(a, b)
    return a[2] > b[2] or (a[2] == b[2] and a[1] < b[1])
  end)
  return list
end

-- Notes that the file at path was opened now.
function M.add(path)
  record()[vim.fs.normalize(path)] = now()
  changed = true
end

-- A buffer was entered: a file's is noted.
function M.entered(buf)
  local name = vim.api.nvim_buf_get_name(buf)
  if vim.bo[buf].buftype == "" and name ~= "" and not name:match("^%a[%w+.-]*://") then
    M.add(name)
  end
end

-- Paths of the files last opened, newest first: the record's, then the rest of v:oldfiles. Files
-- that are gone may be among them.
function M.files()
  local out, seen = {}, {}
  for _, entry in ipairs(newest_first(record())) do
    seen[entry[1]] = true
    out[#out + 1] = entry[1]
  end
  for _, file in ipairs(vim.v.oldfiles) do
    local path = vim.fs.normalize(file)
    if not seen[path] then
      seen[path] = true
      out[#out + 1] = path
    end
  end
  return out
end

-- Writes the record, merged with the one on disk, when this instance noted anything.
function M.save()
  if not changed then
    return
  end
  local merged = read()
  for path, time in pairs(times) do
    if not merged[path] or merged[path] < time then
      merged[path] = time
    end
  end
  local keep, n = {}, 0
  for _, entry in ipairs(newest_first(merged)) do
    if n == M.limit then
      break
    end
    if vim.uv.fs_stat(entry[1]) then
      keep[entry[1]] = entry[2]
      n = n + 1
    end
  end
  local path = M.path()
  vim.fn.mkdir(vim.fs.dirname(path), "p")
  local tmp = ("%s.%d.tmp"):format(path, vim.uv.os_getpid())
  local f = io.open(tmp, "w")
  if not f then
    return
  end
  local ok = f:write(n > 0 and vim.json.encode(keep) or "{}")
  f:close()
  if not (ok and vim.uv.fs_rename(tmp, path)) then
    os.remove(tmp)
    return
  end
  times, changed = keep, false
end

return M
