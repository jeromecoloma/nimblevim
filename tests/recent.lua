-- Run with: make test
-- util/recent.lua, Nimble's record of when each file was opened: files opened within one second
-- keep their order, the record survives a restart, merges with another instance's, and is pruned.
vim.opt.rtp:prepend(vim.fn.getcwd())

local function check(name, ok, detail)
  if not ok then
    io.stderr:write("FAIL " .. name .. (detail and (": " .. tostring(detail)) or "") .. "\n")
    os.exit(1)
  end
  io.stdout:write("ok   " .. name .. "\n")
end

local dir = vim.fn.tempname()
vim.fn.mkdir(dir .. "/shop", "p")
dir = vim.uv.fs_realpath(dir)
vim.g.nimblevim_recent_path = dir .. "/state/nimble-recent.json"
local names = { "CartService.php", "Product.php", "CartController.php", "Money.php", "cart.ts" }
local files = {}
for i, name in ipairs(names) do
  files[i] = dir .. "/shop/" .. name
  vim.fn.writefile({ "x" }, files[i])
end

local function fresh()
  package.loaded["nimblevim.util.recent"] = nil
  return require("nimblevim.util.recent")
end

local function read()
  local f = io.open(vim.g.nimblevim_recent_path, "r")
  local text = f and f:read("*a")
  if f then
    f:close()
  end
  return text and vim.json.decode(text)
end

local recent = fresh()
-- Shada says otherwise: its times are to the second.
vim.v.oldfiles = { files[1], files[2], files[3], files[4], files[5], dir .. "/older.txt" }
local start = os.time()
for _, file in ipairs(files) do
  vim.cmd.edit(vim.fn.fnameescape(file))
  recent.entered(vim.api.nvim_get_current_buf())
end
local list = recent.files()
check("opened in the same second", os.time() - start <= 1)
check(
  "newest first, then the rest of v:oldfiles",
  vim.deep_equal(list, { files[5], files[4], files[3], files[2], files[1], dir .. "/older.txt" }),
  vim.inspect(list)
)

vim.cmd("enew")
recent.entered(vim.api.nvim_get_current_buf())
vim.cmd("help")
recent.entered(vim.api.nvim_get_current_buf())
vim.cmd("only")
check("no unnamed or help buffers", #recent.files() == 6, vim.inspect(recent.files()))

check("nothing written before exit", read() == nil)
recent.save()
local saved = read()
check("saved as path -> microseconds", saved and saved[files[5]] and saved[files[5]] > os.time() * 1000000 - 5000000, vim.inspect(saved))
check("no temporary file left", #vim.fn.glob(dir .. "/state/*.tmp", false, true) == 0)

recent = fresh()
vim.v.oldfiles = {}
check("read back after a restart in the same order", vim.deep_equal(recent.files(), { files[5], files[4], files[3], files[2], files[1] }), vim.inspect(recent.files()))

-- Another instance opened Product.php since, and saved first: the newer time wins.
local other = read()
other[files[2]] = other[files[5]] + 10
local f = io.open(vim.g.nimblevim_recent_path, "w")
f:write(vim.json.encode(other))
f:close()
recent.add(files[1])
os.remove(files[3])
recent.save()
recent = fresh()
check(
  "merged with the other instance's, gone files left out",
  vim.deep_equal(recent.files(), { files[1], files[2], files[5], files[4] }),
  vim.inspect(recent.files())
)

recent.limit = 2
recent.add(files[4])
recent.save()
check("only the newest kept", vim.deep_equal(vim.tbl_keys(read()), { files[1], files[4] }) or vim.deep_equal(vim.tbl_keys(read()), { files[4], files[1] }), vim.inspect(read()))

f = io.open(vim.g.nimblevim_recent_path, "w")
f:write("not json")
f:close()
recent = fresh()
check("a broken record reads as empty", vim.deep_equal(recent.files(), {}), vim.inspect(recent.files()))
recent.add(files[2])
recent.save()
check("and is written over", vim.deep_equal(vim.tbl_keys(read()), { files[2] }), vim.inspect(read()))

vim.fn.delete(dir, "rf")
