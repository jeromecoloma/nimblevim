-- lang.python alone: Pyright and Ruff attach, Ruff lints, ruff format on <leader>f, highlighting.
local t = require("e2e.helper")

vim.o.swapfile = false

local function lines(buf)
  return vim.api.nvim_buf_get_lines(buf, 0, -1, false)
end

local function client(buf, name)
  return t.wait(60000, function()
    local c = vim.lsp.get_clients({ bufnr = buf, name = name })[1]
    return c and c.initialized
  end) and vim.lsp.get_clients({ bufnr = buf, name = name })[1]
end

t.check("lazy.nvim installed everything", t.wait_lazy(300000))
for _, name in ipairs({ "pyright", "ruff" }) do
  t.check("Mason installed " .. name, t.wait_mason(name, 300000))
end
-- Parser and queries: a file opened between the two gets no highlighting until a restart.
t.check(
  "the python parser and queries are installed",
  t.wait(300000, function()
    local ts = require("nvim-treesitter")
    return vim.list_contains(ts.get_installed("parsers"), "python")
      and vim.list_contains(ts.get_installed("queries"), "python")
  end, 500)
)

local dir = vim.fn.stdpath("cache") .. "/lang-python"
vim.fn.delete(dir, "rf")
vim.fn.mkdir(dir, "p")
vim.fn.writefile({ "[project]", 'name = "sample"', 'version = "0.1.0"' }, dir .. "/pyproject.toml")
vim.fn.writefile({ "import os", "def greet(name):", '    return  "hi "+name' }, dir .. "/sample.py")
vim.cmd.cd(dir)

local buf = t.edit(dir .. "/sample.py")
t.check("a .py file is python", vim.bo[buf].filetype == "python")
t.check(
  "Python highlighting is on",
  t.wait(10000, function()
    return vim.treesitter.highlighter.active[buf] ~= nil
  end)
)

local pyright = client(buf, "pyright")
t.check("Pyright attaches", pyright)
t.check("its root is the pyproject.toml folder", pyright.root_dir == vim.uv.fs_realpath(dir), pyright.root_dir)
local ruff = client(buf, "ruff")
t.check("Ruff attaches", ruff)
t.check("Ruff leaves hover to Pyright", ruff.server_capabilities.hoverProvider == false)
t.check(
  "Ruff reports the unused import",
  t.wait(30000, function()
    return vim.iter(vim.diagnostic.get(buf)):any(function(d)
      return d.source == "Ruff" and tostring(d.code) == "F401"
    end)
  end),
  vim.inspect(vim.diagnostic.get(buf))
)

local names = vim.tbl_map(function(f)
  return f.name
end, require("conform").list_formatters_to_run(buf))
t.check("ruff_format is the Python formatter", vim.deep_equal(names, { "ruff_format" }), vim.inspect(names))
t.keys("<leader>f")
t.check(
  "<leader>f formats with ruff",
  t.wait(20000, function()
    return lines(buf)[#lines(buf)] == '    return "hi " + name'
  end),
  vim.inspect(lines(buf))
)
