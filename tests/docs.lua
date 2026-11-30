-- Run with: nvim --headless --clean -l tests/docs.lua
-- The README and the help file name the same commands, modules and keys as the code.
local root = vim.fn.getcwd()
vim.opt.rtp:prepend(root)
vim.g.mapleader = " "

local function check(name, ok, detail)
  if not ok then
    io.stderr:write("FAIL " .. name .. (detail and (": " .. tostring(detail)) or "") .. "\n")
    os.exit(1)
  end
  io.stdout:write("ok   " .. name .. "\n")
end

local dir = vim.fn.tempname()
vim.fn.mkdir(dir, "p")
vim.g.nimblevim_state_path = dir .. "/nimble.json"
vim.notify = function() end

-- The README documents the macOS key map; the Option-key twins are only declared on a Mac.
local has = vim.fn.has
vim.fn.has = function(feature)
  if feature == "mac" then
    return 1
  end
  return has(feature)
end

local function read(path)
  local f = io.open(path, "r")
  if not f then
    return nil
  end
  local text = f:read("*a")
  f:close()
  return text
end

local readme = read(root .. "/README.md")
local help = read(root .. "/doc/nimblevim.txt")
check("README.md exists", readme ~= nil)
check("doc/nimblevim.txt exists", help ~= nil)

local function sorted_keys(set)
  local out = vim.tbl_keys(set)
  table.sort(out)
  return out
end

-- Items in a but not in b, as one line.
local function missing(a, b)
  local out = {}
  for _, k in ipairs(sorted_keys(a)) do
    if not b[k] then
      out[#out + 1] = (k:gsub("%z", " "))
    end
  end
  return table.concat(out, ", ")
end

local function same(name, docs, code)
  local extra, absent = missing(docs, code), missing(code, docs)
  check(name, extra == "" and absent == "", ("in the docs only: [%s]; in the code only: [%s]"):format(extra, absent))
end

-- The lines of a "## Heading" section, up to the next "## ".
local function section(text, heading)
  local out, inside = {}, false
  for line in (text .. "\n"):gmatch("(.-)\n") do
    if line:match("^## ") then
      inside = line == "## " .. heading
    elseif inside then
      out[#out + 1] = line
    end
  end
  return out
end

-- The cells of a table row, or nil for other lines and the header separator.
local function cells(line)
  if not line:match("^|") or line:match("^|%s*%-%-%-") then
    return nil
  end
  local out = {}
  for cell in line:sub(2):gmatch("(.-)%s*|") do
    out[#out + 1] = vim.trim(cell)
  end
  return out
end

local function code_spans(text)
  local out = {}
  for span in text:gmatch("`([^`]+)`") do
    out[#out + 1] = span
  end
  return out
end

-- Commands ------------------------------------------------------------------------------------

local code_cmds = {}
local lua_files = vim.fn.globpath(root .. "/lua", "**/*.lua", true, true)
for _, path in ipairs(lua_files) do
  for name in (read(path) or ""):gmatch('create_user_command%(%s*"(%u%w*)"') do
    code_cmds[name] = true
  end
end
check("the code defines commands", next(code_cmds) ~= nil)

local readme_cmds = {}
for _, line in ipairs(section(readme, "Commands")) do
  local row = cells(line)
  if row and row[1] ~= "Command" then
    local name = row[1]:match("^`:(%u%w*)")
    if name then
      readme_cmds[name] = true
    end
  end
end
same("the README's Commands table lists every command the code defines", readme_cmds, code_cmds)

local help_cmds = {}
for name in help:gmatch("%*:(%u%w*)%*") do
  help_cmds[name] = true
end
same("the help file has a tag for every command the code defines", help_cmds, code_cmds)

local function stale(text)
  local out = {}
  for name in text:gmatch(":(Nimble%w*)") do
    if not code_cmds[name] then
      out[name] = true
    end
  end
  return table.concat(sorted_keys(out), ", ")
end
check("the README names no :Nimble command the code lacks", stale(readme) == "", stale(readme))
check("the help file names no :Nimble command the code lacks", stale(help) == "", stale(help))

-- Modules -------------------------------------------------------------------------------------

local modules = require("nimblevim.modules")
local all = modules.all()
check("the loader finds 45 modules", #all == 45, #all)

local code_mods, readme_mods, bad_rows = {}, {}, {}
for _, mod in ipairs(all) do
  code_mods[mod.id .. "\0" .. (mod.default and "on" or "off")] = true
end
for _, line in ipairs(section(readme, "Modules")) do
  local row = cells(line)
  if row and row[1] ~= "Module" then
    local id = row[1]:match("^`([%w%.%-]+)`$")
    if id and (row[2] == "on" or row[2] == "off") then
      readme_mods[id .. "\0" .. row[2]] = true
    else
      bad_rows[#bad_rows + 1] = line
    end
  end
end
check("every module row has an id and on or off", #bad_rows == 0, "\n" .. table.concat(bad_rows, "\n"))
same("the README's module table matches the loader, with the right defaults", readme_mods, code_mods)

-- Keys ----------------------------------------------------------------------------------------

local keys = require("nimblevim.keys")
local ui = require("nimblevim.panel.ui")
keys.declare("core", require("nimblevim.keys.core"))
for _, mod in ipairs(all) do
  keys.declare(mod.id, mod.keys or {})
end

local function label(lhs, desc)
  return (ui.key(lhs, desc):gsub("Alt%-", "Option-"))
end

local MODE = { normal = "n", visual = "x", insert = "i", operator = "o", terminal = "t", command = "c", select = "s" }

local code_keys = {}
for _, k in ipairs(keys.list()) do
  code_keys[k.owner .. "\0" .. k.mode .. "\0" .. label(k.lhs, k.desc)] = true
end
check("the registry has keys", next(code_keys) ~= nil)

local readme_keys, bad = {}, {}
for _, line in ipairs(section(readme, "Keys")) do
  local row = cells(line)
  if row and row[1] ~= "Key" then
    local owner = row[4] and row[4]:match("^`([%w%.%-]+)`$")
    local labels = code_spans(row[1])
    if #row ~= 4 or not owner or #labels == 0 then
      bad[#bad + 1] = line
    else
      for word in row[2]:gmatch("[^,%s]+") do
        local mode = MODE[word]
        if not mode then
          bad[#bad + 1] = ("unknown mode %q in: %s"):format(word, line)
        end
        for _, l in ipairs(labels) do
          readme_keys[owner .. "\0" .. (mode or word) .. "\0" .. l] = true
        end
      end
    end
  end
end
check("every key table row has a key, a mode and a module", #bad == 0, "\n" .. table.concat(bad, "\n"))
same("the README's key tables match the key registry, owner and mode included", readme_keys, code_keys)

-- Settings ------------------------------------------------------------------------------------

local settings = require("nimblevim.panel.settings")
local code_settings = {}
for _, g in ipairs(settings.groups()) do
  for _, s in ipairs(g.settings) do
    local choices = s.def.choices or (type(s.def.default) == "boolean" and { true, false }) or {}
    local shown = table.concat(vim.tbl_map(settings.show, choices), ", ")
    local key = table.concat({ g.id, settings.label(s.key, s.def), shown, settings.show(s.def.default) }, "\0")
    code_settings[key] = true
  end
end
local readme_settings = {}
for _, line in ipairs(section(readme, "Settings and nimble.json")) do
  local row = cells(line)
  if row and row[1] ~= "Setting" then
    local name, id = row[1]:match("^(.-) %(`([%w%.%-]+)`%)$")
    readme_settings[table.concat({ id or "core", name or row[1], row[2], row[3] }, "\0")] = true
  end
end
same("the README's Settings table has the panel's labels, choices and defaults", readme_settings, code_settings)

-- Linux install ---------------------------------------------------------------------------------

-- The words after the first prefix in text, to the end of its shell command (continuation lines
-- joined, up to a newline or &&).
local function command(text, prefix)
  local joined = text:gsub("\\\n", " ") .. "\n"
  local at = joined:find(prefix, 1, true)
  if at then
    local rest = joined:sub(at + #prefix):match("^([^\n]*)")
    return vim.split(vim.trim(rest:match("^(.-)%s*&&") or rest), "%s+")
  end
end

local function packages(words)
  local out = {}
  for _, w in ipairs(words or {}) do
    if not w:match("^%-") then
      out[w] = true
    end
  end
  return out
end

local dockerfile = read(root .. "/tests/linux/Dockerfile")
check("tests/linux/Dockerfile exists", dockerfile ~= nil)
local readme_apt = command(readme, "sudo apt install ")
check("the README has a Debian and Ubuntu apt install line", readme_apt ~= nil)
local docker_apt = command(dockerfile, "DEBIAN_FRONTEND=noninteractive apt-get install ")
check("the Dockerfile installs the README's packages", docker_apt ~= nil)
same(
  "the Linux test image installs exactly the README's Debian and Ubuntu packages",
  packages(readme_apt),
  packages(docker_apt)
)
local readme_nvim = readme:match("releases/download/v([%d%.]+)/nvim%-linux")
local docker_nvim = dockerfile:match("ARG NVIM_VERSION=([%d%.]+)")
check(
  "the README and the Linux test install the same Neovim",
  readme_nvim and readme_nvim == docker_nvim,
  ("README %s, Dockerfile %s"):format(tostring(readme_nvim), tostring(docker_nvim))
)
local DEBIAN = { bookworm = "12", trixie = "13", forky = "14" }
local codename = dockerfile:match("FROM debian:(%a+)")
check(
  "the README's Linux install names the Debian release the Linux test runs",
  codename and DEBIAN[codename] and readme:find("Debian " .. DEBIAN[codename] .. ", or later", 1, true),
  codename
)
local min_nvim = require("nimblevim.health").min_nvim
check("the README names Health's minimum Neovim", readme:find("Neovim " .. min_nvim .. " or newer", 1, true) ~= nil)

-- Text ----------------------------------------------------------------------------------------

local texts = { ["README.md"] = readme, ["doc/nimblevim.txt"] = help }
local starter = vim.env.NIMBLEVIM_STARTER or (root .. "/../nimblevim-starter")
local starter_readme = read(starter .. "/README.md")
if starter_readme then
  texts["starter README.md"] = starter_readme
else
  io.stdout:write("skip the starter README: not found at " .. starter .. "\n")
end

for name, text in pairs(texts) do
  check(name .. " has no em dash", not text:find("\226\128\148", 1, true))
  local home = text:match("/Users/[%w._-]+") or text:match("/home/[%w._-]+") or text:match("[A-Z]:\\Users\\")
  check(name .. " has no home path", home == nil, home)
end

check("the help file ends with a help modeline", help:find("vim:[^\n]*ft=help", 1) ~= nil)
check("doc/tags is ignored by git", vim.list_contains(vim.split(read(root .. "/.gitignore") or "", "\n"), "doc/tags"))
