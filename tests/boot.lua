-- Run with: make test
local root = vim.fn.getcwd()
vim.opt.rtp:prepend(root)
vim.opt.rtp:prepend(root .. "/tests/fixtures/rtp")
vim.opt.rtp:prepend(root .. "/tests/fixtures/user")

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

local notes = {}
vim.notify = function(msg)
  notes[#notes + 1] = msg
end

local ok, nimble = pcall(require, "nimblevim")
check("require nimblevim", ok, nimble)
check("version is set", type(nimble.version) == "string" and nimble.version ~= "")

local spec_ok, spec = pcall(require, "nimblevim.plugins")
check("nimblevim.plugins returns a table", spec_ok and type(spec) == "table", spec)

local setup_ok, err = pcall(nimble.setup, {})
check("setup runs with malformed modules around", setup_ok, err)
check(
  "malformed modules are named in warnings",
  vim.iter(notes):any(function(msg)
    return msg:find("fixture/broken.lua", 1, true) ~= nil
  end),
  vim.inspect(notes)
)
setup_ok, err = pcall(nimble.setup, {})
check("setup runs twice", setup_ok, err)

check("leader is space", vim.g.mapleader == " ")
check("core key is set", vim.fn.maparg(",v", "n") == "yyp")
check("core <leader> key is set under space", vim.fn.maparg(" cp", "n", false, true).desc == "Copy this file's path")
check("the panel key is set", vim.fn.maparg(",m", "n", false, true).desc == "Open the Nimble panel")
check("key of a module that is off is not set", vim.fn.maparg(" zf", "n") == "")
check("autocmds are in place", #vim.api.nvim_get_autocmds({ group = "nimblevim", event = "TextYankPost" }) == 1)

check("user options run after Nimble's", vim.o.relativenumber == false)
check("user options run once per setup", vim.g.nimblevim_user_options == 2, vim.g.nimblevim_user_options)
check("user key wins", vim.fn.maparg("H", "n", false, true).desc == "User H")
local keys = require("nimblevim.keys")
check("user key is not a clash", #keys.clashes() == 0, vim.inspect(keys.clashes()))
check("NimbleKeys command exists", vim.fn.exists(":NimbleKeys") == 2)

require("nimblevim.state").write({ modules = { ["fixture.off"] = true } })
nimble.setup({})
check("key of a module that is on is set", vim.fn.maparg(" zf", "n", false, true).desc == "Fixture key")

notes = {}
vim.cmd("NimbleOff fixture.base")
check(
  ":NimbleOff of a needed module says what needs it",
  notes[1] == "Nimble Vim: fixture.base stays on: needed by fixture.on",
  vim.inspect(notes)
)
check(":NimbleOff of a needed module does not mark it", require("nimblevim.state").read().off_after_restart == nil)
