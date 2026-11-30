-- lang.markdown alone: marksman attaches, prettier on <leader>f (markdown-toc only with a
-- <!-- toc --> marker), highlighting, and no markdownlint warnings.
local t = require("e2e.helper")

vim.o.swapfile = false

local function lines(buf)
  return vim.api.nvim_buf_get_lines(buf, 0, -1, false)
end

local function formatters(buf)
  return vim.tbl_map(function(f)
    return f.name
  end, require("conform").list_formatters_to_run(buf))
end

t.check("lazy.nvim installed everything", t.wait_lazy(300000))
for _, name in ipairs({ "marksman", "prettier", "markdown-toc" }) do
  t.check("Mason installed " .. name, t.wait_mason(name, 300000))
end
t.check(
  "markdownlint is not installed by Nimble Vim",
  not vim.list_contains(require("nimblevim.util.mason").wanted(), "markdownlint-cli2")
)
t.check(
  "the markdown parsers and queries are installed",
  t.wait(300000, function()
    local ts = require("nvim-treesitter")
    return vim.iter({ "markdown", "markdown_inline" }):all(function(lang)
      return vim.list_contains(ts.get_installed("parsers"), lang)
        and vim.list_contains(ts.get_installed("queries"), lang)
    end)
  end, 500)
)

local dir = vim.fn.stdpath("cache") .. "/lang-markdown"
vim.fn.delete(dir, "rf")
vim.fn.mkdir(dir, "p")
vim.fn.writefile({}, dir .. "/.marksman.toml")
vim.fn.writefile({ "#  Notes", "*  one", "*  two" }, dir .. "/notes.md")
vim.fn.writefile({ "# Guide", "", "<!-- toc -->", "", "## Install", "", "Text." }, dir .. "/guide.md")
vim.cmd.cd(dir)

local buf = t.edit(dir .. "/notes.md")
t.check("a .md file is markdown", vim.bo[buf].filetype == "markdown")
t.check(
  "Markdown highlighting is on",
  t.wait(10000, function()
    return vim.treesitter.highlighter.active[buf] ~= nil
  end)
)
local client
t.check(
  "marksman attaches",
  t.wait(60000, function()
    client = vim.lsp.get_clients({ bufnr = buf, name = "marksman" })[1]
    return client and client.initialized
  end)
)
t.check("its root is the .marksman.toml folder", client.root_dir == vim.uv.fs_realpath(dir), client.root_dir)

t.check(
  "prettier alone formats a file without a toc marker",
  vim.deep_equal(formatters(buf), { "prettier" }),
  vim.inspect(formatters(buf))
)
t.keys("<leader>f")
t.check(
  "<leader>f formats with prettier",
  t.wait(20000, function()
    return vim.deep_equal(lines(buf), { "# Notes", "", "- one", "- two" })
  end),
  vim.inspect(lines(buf))
)

local guide = t.edit(dir .. "/guide.md")
t.check(
  "markdown-toc joins in a file with a toc marker",
  vim.deep_equal(formatters(guide), { "prettier", "markdown-toc" }),
  vim.inspect(formatters(guide))
)
t.keys("<leader>f")
t.check(
  "<leader>f writes the table of contents",
  t.wait(20000, function()
    return vim.list_contains(lines(guide), "- [Install](#install)")
  end),
  vim.inspect(lines(guide))
)

vim.wait(3000)
t.check("no markdownlint warnings", not vim.iter(vim.diagnostic.get()):any(function(d)
  return tostring(d.source):lower():find("markdownlint", 1, true) ~= nil
end), vim.inspect(vim.diagnostic.get()))
