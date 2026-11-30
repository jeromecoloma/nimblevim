-- lang.dart alone: flutter-tools starts dartls from the Flutter SDK, dart format through dartls on
-- <leader>f, highlighting, the Flutter commands. Needs flutter on PATH. Without it the module
-- loads no flutter-tools and says so in one line.
local t = require("e2e.helper")

vim.o.swapfile = false

local messages = {}
local notify = vim.notify
vim.notify = function(msg, ...)
  messages[#messages + 1] = msg
  return notify(msg, ...)
end

local function lines(buf)
  return vim.api.nvim_buf_get_lines(buf, 0, -1, false)
end

t.check("flutter is on PATH", vim.fn.executable("flutter") == 1)
t.check("lazy.nvim installed everything", t.wait_lazy(300000))
t.check(
  "the dart parser and queries are installed",
  t.wait(300000, function()
    local ts = require("nvim-treesitter")
    return vim.list_contains(ts.get_installed("parsers"), "dart")
      and vim.list_contains(ts.get_installed("queries"), "dart")
  end, 500)
)
local Config = require("lazy.core.config")
t.check("flutter-tools is not loaded before a Dart file", not Config.plugins["flutter-tools.nvim"]._.loaded)

local dir = vim.fn.stdpath("cache") .. "/lang-dart"
vim.fn.delete(dir, "rf")
vim.fn.mkdir(dir .. "/bin", "p")
vim.fn.writefile({ "name: sample", "environment:", "  sdk: ^3.0.0" }, dir .. "/pubspec.yaml")
vim.fn.writefile({ "void main(){print('hi');}" }, dir .. "/bin/main.dart")
vim.cmd.cd(dir)

local buf = t.edit(dir .. "/bin/main.dart")
t.check("a .dart file is dart", vim.bo[buf].filetype == "dart")
t.check("flutter-tools loads on the Dart file", Config.plugins["flutter-tools.nvim"]._.loaded ~= nil)
t.check(
  "Dart highlighting is on",
  t.wait(10000, function()
    return vim.treesitter.highlighter.active[buf] ~= nil
  end)
)
local client
t.check(
  "dartls attaches, started by flutter-tools",
  t.wait(120000, function()
    client = vim.lsp.get_clients({ bufnr = buf, name = "dartls" })[1]
    return client and client.initialized
  end)
)
t.check("its root is the pubspec.yaml folder", client.root_dir == vim.uv.fs_realpath(dir), client.root_dir)
t.check(
  "it runs the Flutter SDK's dart",
  client.config.cmd[1]:find("flutter", 1, true) ~= nil,
  vim.inspect(client.config.cmd)
)
t.check("nvim-lspconfig's dartls is left out", not vim.lsp.is_enabled("dartls"))
t.check("the Flutter commands exist", vim.fn.exists(":FlutterRun") == 2 and vim.fn.exists(":FlutterDevices") == 2)
t.check("no message about a missing SDK", #messages == 0, vim.inspect(messages))

t.check("no Dart formatter in conform, so dartls formats", #require("conform").list_formatters_to_run(buf) == 0)
-- dartls answers formatting with nothing until it has analysed the file, so <leader>f is tried again.
local want = { "void main() {", "  print('hi');", "}" }
t.check(
  "<leader>f formats through dartls",
  t.wait(60000, function()
    if not vim.deep_equal(lines(buf), want) then
      t.keys("<leader>f")
      vim.wait(1500, function()
        return vim.deep_equal(lines(buf), want)
      end)
    end
    return vim.deep_equal(lines(buf), want)
  end, 2000),
  vim.inspect(lines(buf))
)

-- Without the SDK: no flutter-tools, dartls from dart when there is one, and one line said.
local path = vim.env.PATH
local mod = require("nimblevim.modules").get("lang.dart")
local function flutter_tools(specs)
  return vim.iter(specs):any(function(s)
    return s[1] == "nvim-flutter/flutter-tools.nvim"
  end)
end
local bin = vim.fn.stdpath("cache") .. "/lang-dart-bin"
vim.fn.delete(bin, "rf")
vim.fn.mkdir(bin, "p")
vim.uv.fs_symlink(vim.fn.exepath("dart"), bin .. "/dart")

vim.env.PATH = "/usr/bin:/bin"
local specs = mod.plugins()
t.check("without flutter or dart there is no flutter-tools", not flutter_tools(specs))
t.check("and no dartls", vim.tbl_get(specs[1], "opts", "servers", "dartls") == false)
vim.cmd.source(vim.fs.joinpath(t.repo, "ftplugin/dart.lua"))
t.check(
  "it says so in one line",
  #messages == 1 and messages[1]:find("no Flutter SDK or dart on your PATH", 1, true) and not messages[1]:find("\n"),
  vim.inspect(messages)
)

vim.env.PATH = bin .. ":/usr/bin:/bin"
specs = mod.plugins()
vim.env.PATH = path
t.check("with only dart, no flutter-tools", not flutter_tools(specs))
t.check("and nvim-lspconfig's dartls", type(vim.tbl_get(specs[1], "opts", "servers", "dartls")) == "table")
