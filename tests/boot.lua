-- Run with: make test
vim.opt.rtp:prepend(vim.fn.getcwd())

local function check(name, ok, detail)
  if not ok then
    io.stderr:write("FAIL " .. name .. (detail and (": " .. tostring(detail)) or "") .. "\n")
    os.exit(1)
  end
  io.stdout:write("ok   " .. name .. "\n")
end

local ok, nimble = pcall(require, "nimblevim")
check("require nimblevim", ok, nimble)
check("version is set", type(nimble.version) == "string" and nimble.version ~= "")

local setup_ok, err = pcall(nimble.setup, {})
check("setup runs", setup_ok, err)

local spec_ok, spec = pcall(require, "nimblevim.plugins")
check("nimblevim.plugins returns a table", spec_ok and type(spec) == "table", spec)
