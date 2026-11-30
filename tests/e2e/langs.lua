-- The step 4 languages switched on mid-session with :NimbleOn, one after another, each with a file
-- already open: its server attaches to that file, its formatter runs on <leader>f, its parsers are
-- asked for and highlighting is on. langs.json starts with all of them off. Dart needs flutter on
-- PATH, Rust rust-analyzer and rustfmt.
local t = require("e2e.helper")

vim.o.swapfile = false

local messages = {}
local notify = vim.notify
vim.notify = function(msg, ...)
  messages[#messages + 1] = msg
  return notify(msg, ...)
end

local modules = require("nimblevim.modules")
local ts = require("nimblevim.util.treesitter")
local asked = {}
local install = ts.install
ts.install = function(langs)
  vim.list_extend(asked, langs or {})
  return install(langs)
end

local function lines(buf)
  return vim.api.nvim_buf_get_lines(buf, 0, -1, false)
end

local root = vim.fn.stdpath("cache") .. "/langs-live"
vim.fn.delete(root, "rf")
local function write(path, content)
  path = vim.fs.joinpath(root, path)
  vim.fn.mkdir(vim.fs.dirname(path), "p")
  vim.fn.writefile(content, path)
  return path
end

write("py/pyproject.toml", { "[project]", 'name = "sample"', 'version = "0.1.0"' })
write("rs/Cargo.toml", { "[package]", 'name = "sample"', 'version = "0.1.0"', 'edition = "2021"' })
write("dart/pubspec.yaml", { "name: sample", "environment:", "  sdk: ^3.0.0" })
write("md/.marksman.toml", {})
write("lua/.git", {})

local LANGS = {
  {
    id = "lang.python",
    file = write("py/sample.py", { "def greet(name):", '    return  "hi "+name' }),
    servers = { "pyright", "ruff" },
    formatters = { "ruff_format" },
    parsers = { "python" },
    tools = { "pyright", "ruff" },
    want = { "def greet(name):", '    return "hi " + name' },
  },
  {
    id = "lang.rust",
    file = write("rs/src/main.rs", { "fn main(){", 'println!("hi");}' }),
    servers = { "rust_analyzer" },
    formatters = { "rustfmt" },
    parsers = { "rust", "toml" },
    tools = {},
    want = { "fn main() {", '    println!("hi");', "}" },
  },
  {
    id = "lang.dart",
    file = write("dart/bin/main.dart", { "void main(){print('hi');}" }),
    servers = { "dartls" },
    formatters = {},
    parsers = { "dart" },
    tools = {},
    want = { "void main() {", "  print('hi');", "}" },
  },
  {
    id = "lang.markdown",
    file = write("md/notes.md", { "#  Notes", "*  one" }),
    servers = { "marksman" },
    formatters = { "prettier" },
    parsers = { "markdown", "markdown_inline" },
    tools = { "marksman", "prettier", "markdown-toc" },
    want = { "# Notes", "", "- one" },
  },
  {
    id = "lang.data",
    file = write("data/settings.json", { '{"a":1}' }),
    servers = { "jsonls" },
    formatters = { "prettier" },
    parsers = { "json", "yaml", "dockerfile" },
    tools = { "json-lsp", "yaml-language-server", "dockerfile-language-server", "docker-compose-language-service" },
    want = { '{ "a": 1 }' },
  },
  {
    id = "lang.shell",
    file = write("sh/sample.sh", { "if true;then", "echo hi", "fi" }),
    servers = {},
    formatters = { "shfmt" },
    parsers = { "bash" },
    tools = { "shfmt" },
    want = { "if true; then", "  echo hi", "fi" },
  },
  {
    id = "lang.lua",
    file = write("lua/sample.lua", { "local  x={1,2}", "return x" }),
    servers = { "lua_ls" },
    formatters = { "stylua" },
    parsers = { "lua", "luadoc", "luap" },
    tools = { "lua-language-server", "stylua" },
    want = { "local x = { 1, 2 }", "return x" },
  },
}

t.check("lazy.nvim has nothing left to install", t.wait_lazy(300000))
t.check("flutter-tools is not known to lazy at start", require("lazy.core.config").plugins["flutter-tools.nvim"] == nil)
local conform = require("conform")
for _, l in ipairs(LANGS) do
  t.check(l.id .. " is off at start", not modules.running(l.id))
  l.buf = t.edit(l.file)
  t.check(vim.fs.basename(l.file) .. " has no server before", #vim.lsp.get_clients({ bufnr = l.buf }) == 0)
  t.check(vim.fs.basename(l.file) .. " has no formatter before", #conform.list_formatters_to_run(l.buf) == 0)
end

local function attached(buf, name)
  return t.wait(120000, function()
    local c = vim.lsp.get_clients({ bufnr = buf, name = name })[1]
    return c and c.initialized
  end)
end

for _, l in ipairs(LANGS) do
  messages = {}
  asked = {}
  vim.cmd.cd(vim.fs.dirname(l.file))
  vim.cmd("NimbleOn " .. l.id)
  t.check(
    ":NimbleOn " .. l.id .. " finishes live",
    vim.list_contains(messages, "Nimble Vim: " .. l.id .. " is on"),
    vim.inspect(messages)
  )
  for _, name in ipairs(l.tools) do
    t.check("Mason installs " .. name, t.wait_mason(name, 300000))
  end
  for _, lang in ipairs(l.parsers) do
    t.check(
      "the " .. lang .. " parser is asked for or there",
      vim.list_contains(asked, lang) or vim.list_contains(require("nvim-treesitter").get_installed("parsers"), lang),
      vim.inspect(asked)
    )
  end
  vim.api.nvim_set_current_buf(l.buf)
  t.check(
    "highlighting is on in the open " .. vim.bo[l.buf].filetype .. " file",
    t.wait(300000, function()
      return vim.treesitter.highlighter.active[l.buf] ~= nil
    end, 500)
  )
  for _, name in ipairs(l.servers) do
    t.check(name .. " attaches to the file that was already open", attached(l.buf, name))
  end
  local names = vim.tbl_map(function(f)
    return f.name
  end, conform.list_formatters_to_run(l.buf))
  t.check("its formatters reach conform", vim.deep_equal(names, l.formatters), vim.inspect(names))
  -- dartls answers formatting with nothing until it has analysed the file, so this is tried again.
  t.check(
    "<leader>f formats it",
    t.wait(60000, function()
      if not vim.deep_equal(lines(l.buf), l.want) then
        t.keys("<leader>f")
        vim.wait(1500, function()
          return vim.deep_equal(lines(l.buf), l.want)
        end)
      end
      return vim.deep_equal(lines(l.buf), l.want)
    end, 2000),
    vim.inspect(lines(l.buf))
  )
end

t.check("the Flutter commands exist after the live switch-on", vim.fn.exists(":FlutterRun") == 2)
