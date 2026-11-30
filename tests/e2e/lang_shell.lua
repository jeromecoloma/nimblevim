-- lang.shell alone: shfmt on <leader>f with the buffer's indent, bash highlighting for sh files.
-- No language server: neither the seed config nor the LazyVim one uses bashls.
local t = require("e2e.helper")

vim.o.swapfile = false

local function lines(buf)
  return vim.api.nvim_buf_get_lines(buf, 0, -1, false)
end

t.check("lazy.nvim installed everything", t.wait_lazy(300000))
t.check("Mason installed shfmt", t.wait_mason("shfmt", 300000))
t.check(
  "the bash parser and queries are installed",
  t.wait(300000, function()
    local ts = require("nvim-treesitter")
    return vim.list_contains(ts.get_installed("parsers"), "bash")
      and vim.list_contains(ts.get_installed("queries"), "bash")
  end, 500)
)

local dir = vim.fn.stdpath("cache") .. "/lang-shell"
vim.fn.delete(dir, "rf")
vim.fn.mkdir(dir, "p")
vim.fn.writefile({ "#!/bin/sh", "if true;then", "echo hi", "fi" }, dir .. "/sample.sh")
vim.cmd.cd(dir)

local buf = t.edit(dir .. "/sample.sh")
t.check("a .sh file is sh", vim.bo[buf].filetype == "sh")
t.check(
  "shell highlighting is on, with the bash parser",
  t.wait(10000, function()
    local hl = vim.treesitter.highlighter.active[buf]
    return hl and hl.tree:lang() == "bash"
  end)
)
t.check("no language server", #vim.lsp.get_clients({ bufnr = buf }) == 0)

local names = vim.tbl_map(function(f)
  return f.name
end, require("conform").list_formatters_to_run(buf))
t.check("shfmt is the sh formatter", vim.deep_equal(names, { "shfmt" }), vim.inspect(names))
vim.bo[buf].shiftwidth = 2
t.keys("<leader>f")
t.check(
  "<leader>f formats with shfmt, indenting by the buffer's 2",
  t.wait(20000, function()
    return vim.deep_equal(lines(buf), { "#!/bin/sh", "if true; then", "  echo hi", "fi" })
  end),
  vim.inspect(lines(buf))
)
