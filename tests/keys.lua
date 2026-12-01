-- Run with: nvim --headless --clean -l tests/keys.lua
vim.opt.rtp:prepend(vim.fn.getcwd())

local function check(name, ok, detail)
  if not ok then
    io.stderr:write("FAIL " .. name .. (detail and (": " .. tostring(detail)) or "") .. "\n")
    os.exit(1)
  end
  io.stdout:write("ok   " .. name .. "\n")
end

local keys = require("nimblevim.keys")

local function only(problems, kind)
  return #problems == 1 and problems[1].kind == kind, vim.inspect(problems)
end

keys.declare("a", { { "n", "<leader>x", "x", desc = "a x" } })
keys.declare("b", { { "n", "<leader>x", "x", desc = "b x" } })
local p = keys.clashes()
check("duplicate across owners", only(p, "duplicate"))
check("duplicate names both owners", p[1].owners[1] == "a" and p[1].owners[2] == "b", vim.inspect(p))
check("clashes limited to given owners", #keys.clashes({ "a" }) == 0)
keys.declare("user", { { "n", "<leader>x", "x", desc = "user x" } })
check("user keys override without a clash", #keys.clashes() == 1, vim.inspect(keys.clashes()))
check("user keys clash when asked for", #keys.clashes({ "a", "user" }) == 1)

keys.reset()
keys.declare("a", { { "n", "gx", "x", desc = "one" }, { "n", "gx", "y", desc = "two" } })
p = keys.clashes()
check("duplicate within one owner", only(p, "duplicate"))
check("duplicate within one owner names it twice", p[1].owners[1] == "a" and p[1].owners[2] == "a")

keys.reset()
keys.declare("a", { { "n", "<leader>x", "x", desc = "leader" } })
keys.declare("b", { { "n", "<Space>x", "x", desc = "space" } })
keys.declare("c", { { "n", " x", "x", desc = "literal" } })
p = keys.clashes()
check("<leader>x, <Space>x and ' x' are one key", #p == 3, vim.inspect(p))

vim.g.mapleader = ","
p = keys.clashes()
check("leader follows mapleader", #p == 1 and p[1].owners[1] == "b" and p[1].owners[2] == "c", vim.inspect(p))
vim.g.mapleader = nil

keys.reset()
keys.declare("a", { { "n", "<C-p>", "x", desc = "lower" } })
keys.declare("b", { { "n", "<c-P>", "x", desc = "upper" } })
check("ctrl chords ignore case", only(keys.clashes(), "duplicate"))

keys.reset()
keys.declare("a", { { "n", "<leader>y", "x", desc = "short" } })
keys.declare("b", { { "n", "<leader>yy", "x", desc = "long" } })
p = keys.clashes()
check("prefix detected", only(p, "prefix"))
check(
  "prefix reports short then long",
  p[1].lhs == "<leader>y" and p[1].other_lhs == "<leader>yy" and p[1].owners[1] == "a" and p[1].owners[2] == "b",
  vim.inspect(p)
)

keys.reset()
keys.declare("a", { { "n", "<leader>y", "x", desc = "short", wait = true } })
keys.declare("b", { { "n", "<leader>yy", "x", desc = "long", wait = true } })
check("wait on both sides allows a prefix", #keys.clashes() == 0)
keys.declare("b", { { "n", "<leader>yy", "x", desc = "long" } })
check("wait on one side is still a prefix", only(keys.clashes(), "prefix"))

keys.reset()
keys.declare("a", { { "n", "gq", "x", desc = "normal" } })
keys.declare("b", { { "i", "gq", "x", desc = "insert" } })
check("different modes do not clash", #keys.clashes() == 0)
keys.declare("b", { { "v", "gq", "x", desc = "visual" } })
keys.declare("c", { { "x", "gq", "x", desc = "visual only" } })
p = keys.clashes()
check("v overlaps x", only(p, "duplicate"))
check("v overlaps x reports x", p[1].mode == "x", vim.inspect(p))

keys.reset()
keys.declare("a", { { { "n", "x" }, "gz", "x", desc = "both" } })
local rows = keys.list("a")
check("list of modes gives one row per mode", #rows == 2 and rows[1].mode == "n" and rows[2].mode == "x")
keys.declare("b", { { "x", "gz", "x", desc = "visual" } })
p = keys.clashes()
check("list of modes clashes per mode", only(p, "duplicate"))
check("list of modes clash is in x", p[1].mode == "x")

keys.reset()
keys.declare("t", {
  { "n", "<F13>", "<cmd>echo 13<cr>", desc = "string rhs", silent = true },
  {
    "n",
    "<F14>",
    function()
      vim.g.nimblevim_test_f14 = true
    end,
    desc = "function rhs",
  },
  { "n", "<F15>", nil, desc = "not built yet" },
  { "n", "<F16>", "<cmd>echo 16<cr>", desc = "builtin", builtin = true },
  { { "n", "x" }, "<F17>", "<cmd>echo 17<cr>", desc = "two modes", wait = true },
})
check("nothing set before apply", vim.fn.maparg("<F13>", "n") == "")
local count = keys.apply("t")
check("apply returns the count set", count == 3, count)
local m = vim.fn.maparg("<F13>", "n", false, true)
check("apply sets a string rhs", m.rhs == "<cmd>echo 13<cr>" and m.desc == "string rhs", vim.inspect(m))
check("apply passes keymap opts", m.silent == 1, vim.inspect(m))
m = vim.fn.maparg("<F14>", "n", false, true)
check("apply sets a function rhs", type(m.callback) == "function", vim.inspect(m))
vim.api.nvim_feedkeys(vim.keycode("<F14>"), "xt", false)
check("function rhs runs", vim.g.nimblevim_test_f14 == true)
check("apply sets every mode", vim.fn.maparg("<F17>", "n") ~= "" and vim.fn.maparg("<F17>", "x") ~= "")
check("rhs nil is never set", vim.fn.maparg("<F15>", "n") == "")
check("builtin is never set", vim.fn.maparg("<F16>", "n") == "")

local by = {}
for _, row in ipairs(keys.list("t")) do
  by[row.lhs .. row.mode] = row
end
check("list has every row", #keys.list("t") == 6 and #keys.list() == 6)
check("list marks set keys", by["<F13>n"].set and by["<F17>x"].set)
check("list records rhs nil", by["<F15>n"] and not by["<F15>n"].set and not by["<F15>n"].builtin)
check("list records builtin", by["<F16>n"] and by["<F16>n"].builtin and not by["<F16>n"].set)
check("list row shape", by["<F13>n"].owner == "t" and by["<F13>n"].desc == "string rhs")

keys.declare("t", { { "n", "<F18>", "x", desc = "replacement" } })
rows = keys.list("t")
check("declare twice replaces", #rows == 1 and rows[1].lhs == "<F18>" and not rows[1].set)
check("list of unknown owner is empty", #keys.list("nobody") == 0)

local warnings = {}
local notify = vim.notify
vim.notify = function(msg)
  warnings[#warnings + 1] = msg
end
keys.declare("bad", { { "n", "<F19>", "x" }, { "n", "<F20>", "x", desc = "fine" } })
vim.notify = notify
check("a key without desc is skipped with a warning", #keys.list("bad") == 1 and #warnings == 1, vim.inspect(warnings))

keys.reset()
check("reset clears everything", #keys.list() == 0 and #keys.clashes() == 0)

vim.g.mapleader = " "
local core = require("nimblevim.keys.core")
keys.declare("core", core)
local core_rows = 0
for _, key in ipairs(core) do
  core_rows = core_rows + (type(key[1]) == "table" and #key[1] or 1)
end
check("every core key is accepted", #keys.list("core") == core_rows, #keys.list("core") .. " of " .. core_rows)
p = keys.clashes({ "core" })
check("core keys do not clash", #p == 0, vim.inspect(p))

for _, lhs in ipairs({ "grr", "gri", "gra", "grn", "grt", "[d", "]d" }) do
  check("builtin " .. lhs .. " is a Neovim default", vim.fn.maparg(lhs, "n") ~= "")
end

local settable = 0
for _, key in ipairs(core) do
  if key[3] ~= nil and not key.builtin then
    settable = settable + 1
  end
end
count = keys.apply("core")
check("core keys apply", count == settable, count .. " of " .. settable)
check("core <leader>cp is set", vim.fn.maparg(" cp", "n") ~= "")
check("core leaves builtins alone", vim.fn.maparg("grr", "n", false, true).desc == "vim.lsp.buf.references()")

-- Esc clears the highlight of the last search, and only that: the option stays on.
vim.api.nvim_buf_set_lines(0, 0, -1, false, { "one two", "two three" })
vim.o.hlsearch = true
vim.fn.setreg("/", "two")
vim.cmd("silent normal! n")
check("a search highlights its matches", vim.v.hlsearch == 1)
vim.api.nvim_feedkeys(vim.keycode("<Esc>"), "x", false)
check("Esc clears the search highlight", vim.v.hlsearch == 0 and vim.o.hlsearch)
vim.cmd("silent normal! n")
check("the next search shows it again", vim.v.hlsearch == 1)

-- ,v in visual mode puts the copy straight after the selection, in every kind of visual mode. With
-- Nimble's autocmds, which keep the cursor where it was after a yank.
require("nimblevim.config.autocmds").setup()
local function duplicate(text, row, col, select)
  vim.api.nvim_buf_set_lines(0, 0, -1, false, text)
  vim.api.nvim_win_set_cursor(0, { row, col })
  vim.api.nvim_feedkeys(vim.keycode(select), "x", false)
  -- A real screen fires CursorMoved once the selection is made; typed keys here do not.
  vim.api.nvim_exec_autocmds("CursorMoved", {})
  vim.api.nvim_feedkeys(",v", "x", false)
  return vim.api.nvim_buf_get_lines(0, 0, -1, false)
end
local function dup_check(name, got, want)
  check(name, vim.deep_equal(got, want), vim.inspect(got))
end
local php = { "    $a = foo(bar);", "    $b = 2;" }
dup_check(
  "visual ,v duplicates a word after itself",
  duplicate(php, 1, 9, "viw"),
  { "    $a = foofoo(bar);", "    $b = 2;" }
)
dup_check(
  "visual ,v duplicates a selection over two lines after itself",
  duplicate(php, 1, 9, "vj"),
  { "    $a = foo(bar);", "    $b = 2foo(bar);", "    $b = 2;" }
)
dup_check(
  "visual ,v duplicates a selection to the end of the line after itself",
  duplicate(php, 1, 9, "v$"),
  { "    $a = foo(bar);", "foo(bar);", "    $b = 2;" }
)
dup_check(
  "visual ,v duplicates whole lines below them",
  duplicate(php, 1, 0, "Vj"),
  { "    $a = foo(bar);", "    $b = 2;", "    $a = foo(bar);", "    $b = 2;" }
)
check("and leaves the cursor on the copy", vim.deep_equal(vim.api.nvim_win_get_cursor(0), { 3, 4 }))
dup_check(
  "visual ,v duplicates a block to its right",
  duplicate(php, 1, 4, "<C-v>jl"),
  { "    $a$a = foo(bar);", "    $b$b = 2;" }
)
dup_check(
  "visual ,v duplicates a block selected up and left to its right",
  duplicate(php, 2, 5, "<C-v>kh"),
  { "    $a$a = foo(bar);", "    $b$b = 2;" }
)
dup_check(
  "visual ,v duplicates a selection made backwards after itself",
  duplicate(php, 2, 6, "vk"),
  { "    $a = foo(bar);", "    $b  = foo(bar);", "    $b = 2;" }
)
