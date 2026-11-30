-- Run with: nvim --headless --clean -l tests/config.lua
vim.opt.rtp:prepend(vim.fn.getcwd())

local function check(name, ok, detail)
  if not ok then
    io.stderr:write("FAIL " .. name .. (detail and (": " .. tostring(detail)) or "") .. "\n")
    os.exit(1)
  end
  io.stdout:write("ok   " .. name .. "\n")
end

local tmp = vim.fn.tempname()
vim.fn.mkdir(tmp, "p")
tmp = vim.uv.fs_realpath(tmp)
vim.env.XDG_STATE_HOME = tmp .. "/state"

local options = require("nimblevim.config.options")
local autocmds = require("nimblevim.config.autocmds")
for i = 1, 2 do
  local ok, err = pcall(options.setup)
  check("options.setup run " .. i, ok, err)
  ok, err = pcall(autocmds.setup)
  check("autocmds.setup run " .. i, ok, err)
end

local o = vim.o
check("indent is 2 spaces", o.shiftwidth == 2 and o.tabstop == 2 and o.softtabstop == 2 and o.expandtab)
check("wrap off", o.wrap == false)
check("spell off", o.spell == false)
if vim.fn.has("clipboard") == 1 then
  check("system clipboard", o.clipboard == "unnamedplus")
else
  check("no clipboard tool: yanks stay in Neovim, with no error", o.clipboard == "")
end
check("relative numbers", o.number and o.relativenumber)
check("hidden command line", o.cmdheight == 0)
check("persistent undo", o.undofile and o.undodir == vim.fn.stdpath("state") .. "/undo//", o.undodir)
check(
  "backups outside the working dir",
  o.backup and o.backupdir == vim.fn.stdpath("state") .. "/backup//",
  o.backupdir
)
check("backup dir under the test state dir", vim.startswith(o.backupdir, tmp), o.backupdir)
check("autoread", o.autoread)
check("diagnostic text beside the line off", vim.diagnostic.config().virtual_text == false)
for _, name in ipairs({ ".env", ".env.local", ".env.production" }) do
  local ft = vim.filetype.match({ filename = name })
  check(name .. " detected as conf", ft == "conf", ft)
end
check(":Rfinder exists", vim.fn.exists(":Rfinder") == 2)
check("backup dir created", vim.fn.isdirectory(vim.fn.stdpath("state") .. "/backup") == 1)
check(
  "no other directories created",
  vim.deep_equal(vim.fn.readdir(vim.fn.stdpath("state")), { "backup" }),
  vim.inspect(vim.fn.readdir(vim.fn.stdpath("state")))
)

-- On Linux tempname() is under /tmp, which the default 'backupskip' leaves out.
vim.o.backupskip = ""
local file = tmp .. "/file.txt"
vim.cmd.edit(file)
vim.api.nvim_buf_set_lines(0, 0, -1, false, { "one" })
vim.cmd("silent write")
vim.api.nvim_buf_set_lines(0, 0, -1, false, { "two" })
vim.cmd("silent write")
local backups = vim.fn.glob(vim.fn.stdpath("state") .. "/backup/*", true, true)
check("a write leaves a backup", #backups == 1 and vim.fn.readfile(backups[1])[1] == "one", vim.inspect(backups))
vim.cmd("silent bwipeout")

local events =
  { "BufEnter", "CursorHold", "CursorHoldI", "FocusGained", "BufReadPost", "CursorMoved", "TextYankPost", "VimEnter" }
for _, event in ipairs(events) do
  local n = #vim.api.nvim_get_autocmds({ group = "nimblevim", event = event })
  check("one " .. event .. " autocmd", n == 1, n)
end
for _, ft in ipairs(autocmds.prose) do
  local n = #vim.api.nvim_get_autocmds({ group = "nimblevim", event = "FileType", pattern = ft })
  check("one FileType " .. ft .. " autocmd", n == 1, n)
end
local total = #vim.api.nvim_get_autocmds({ group = "nimblevim" })
check("no other autocmds", total == #events + #autocmds.prose, total)

local md = vim.api.nvim_create_buf(true, false)
vim.api.nvim_set_current_buf(md)
vim.bo.filetype = "markdown"
check("spell on for markdown", vim.wo.spell == true)
local lua = vim.api.nvim_create_buf(true, false)
vim.api.nvim_set_current_buf(lua)
vim.wo.spell = false
vim.bo.filetype = "lua"
check("spell stays off for code", vim.wo.spell == false)

vim.api.nvim_buf_set_lines(lua, 0, -1, false, { "hello world" })
vim.api.nvim_win_set_cursor(0, { 1, 8 })
vim.api.nvim_exec_autocmds("CursorMoved", { group = "nimblevim" })
vim.cmd("normal! yiw")
check("yank copied the word", vim.fn.getreg('"') == "world", vim.fn.getreg('"'))
check("cursor kept after yank", vim.api.nvim_win_get_cursor(0)[2] == 8, vim.api.nvim_win_get_cursor(0)[2])

local file = tmp .. "/sub/file.php"
vim.fn.mkdir(tmp .. "/sub", "p")
vim.fn.writefile({ "<?php" }, tmp .. "/composer.json")
vim.fn.writefile({ "a", "b", "c", "d" }, file)
vim.cmd.edit(file)
vim.api.nvim_win_set_cursor(0, { 3, 0 })
local buf = vim.api.nvim_get_current_buf()
vim.cmd.enew()
vim.cmd.bdelete(buf)
vim.cmd.edit(file)
vim.api.nvim_win_set_cursor(0, { 1, 0 })
vim.api.nvim_exec_autocmds("BufReadPost", { group = "nimblevim", buffer = vim.api.nvim_get_current_buf() })
check("reopens at the last position", vim.api.nvim_win_get_cursor(0)[1] == 3, vim.api.nvim_win_get_cursor(0)[1])

local cwd = vim.fn.getcwd()
vim.api.nvim_exec_autocmds("VimEnter", { group = "nimblevim" })
local root = vim.fn.getcwd()
vim.fn.chdir(cwd)
check("changes to the project root", root == tmp, root)

vim.fn.delete(tmp, "rf")
