-- editor.syntax on nvim-treesitter's main branch: parsers, highlighting, text objects, jumps and
-- grow / shrink selection. syntax.json keeps only editor.syntax and editor.lsp (Mason) on.
local t = require("e2e.helper")
local ts = require("nimblevim.util.treesitter")

local ok, pending = t.wait_lazy()
t.check("lazy.nvim has nothing left to install", ok, pending)
local plugins = require("lazy.core.config").plugins
t.check("nvim-treesitter is on its main branch", plugins["nvim-treesitter"].branch == "main")
t.check("nvim-treesitter is loaded at startup", plugins["nvim-treesitter"]._.loaded ~= nil)

t.check("Mason installs tree-sitter-cli", t.wait_mason("tree-sitter-cli"))
t.check("the tree-sitter command is found", t.wait(10000, ts.cli))

local LANGS = { "php", "php_only", "blade", "html", "lua", "javascript" }
ts.install(LANGS)
-- The queries are installed after the parser, so a parser that loads is not finished yet.
local function loaded()
  local queries = require("nvim-treesitter").get_installed("queries")
  return vim.iter(LANGS):all(function(lang)
    return vim.treesitter.language.add(lang) == true and vim.list_contains(queries, lang)
  end)
end
t.check("parsers install and load: " .. table.concat(LANGS, ", "), t.wait(600000, loaded, 500))
local site = vim.fs.normalize(vim.fn.stdpath("data") .. "/site/parser/php.so")
t.check(
  "parsers live in the e2e root",
  vim.startswith(site, vim.fs.normalize(t.root)) and vim.uv.fs_stat(site) ~= nil,
  site
)
t.check(
  "the parser folder is on the runtimepath",
  vim.list_contains(vim.opt.rtp:get(), vim.fs.joinpath(vim.fn.stdpath("data"), "site")),
  vim.o.rtp
)

local dir = vim.fn.stdpath("cache") .. "/syntax"
vim.fn.mkdir(dir, "p")

local PHP = {
  "<?php", -- 1
  "",
  "namespace App;",
  "",
  "class Greeter", -- 5
  "{",
  "    public function greet(string $name, int $times): string",
  "    {",
  "        if ($times > 1) {",
  "            return str_repeat($name, $times);", -- 10
  "        }",
  "        // say hello",
  "        foreach ([1, 2] as $i) {",
  "            echo $i;",
  "        }", -- 15
  '        return "Hello {$name}";',
  "    }",
  "",
  "    public function bye(): void",
  "    {", -- 20
  "        echo 'bye';",
  "    }",
  "}",
  "",
  "function helper($a, $b)", -- 25
  "{",
  "    return $a + $b;",
  "}",
  "?>",
  '<div class="box" id="main">', -- 30
  "  <p>Hi</p>",
  "</div>",
}
local php = dir .. "/sample.php"
vim.fn.writefile(PHP, php)
local buf = t.edit(php)
t.check("php filetype", vim.bo[buf].filetype == "php", vim.bo[buf].filetype)
t.check("php highlighting is on", vim.treesitter.highlighter.active[buf] ~= nil)
t.check(
  "php indent is treesitter's",
  vim.bo[buf].indentexpr:find("nvim-treesitter", 1, true) ~= nil,
  vim.bo[buf].indentexpr
)

-- Captures at a 1-based line and 0-based column, as "lang:capture". Headless nvim never redraws,
-- which is when the highlighter parses, so the buffer is parsed here.
local function captures(row, col)
  vim.treesitter.get_parser(0):parse(true)
  local out = {}
  for _, c in ipairs(vim.treesitter.get_captures_at_pos(0, row - 1, col)) do
    out[#out + 1] = c.lang .. ":" .. c.capture
  end
  return out
end
local function has(row, col, want)
  local got = captures(row, col)
  t.check(("line %d col %d has %s"):format(row, col, want), vim.list_contains(got, want), table.concat(got, " "))
end
has(7, 11, "php:keyword.function")
has(7, 20, "php:function.method")
has(30, 1, "html:tag")

-- Runs keys from normal mode at a 1-based line and 0-based column; returns the yanked text.
local function yank(row, col, keys)
  vim.cmd("normal! \27")
  vim.api.nvim_win_set_cursor(0, { row, col })
  vim.fn.setreg('"', "")
  t.keys(keys)
  return vim.fn.getreg('"')
end
local function object(row, col, keys, want)
  local got = yank(row, col, keys)
  t.check(("%s at %d:%d"):format(keys, row, col), got == want, vim.inspect(got))
end

local body = table.concat(vim.list_slice(PHP, 9, 16), "\n"):sub(9)
local greet = table.concat(vim.list_slice(PHP, 7, 17), "\n"):sub(5)
object(10, 12, "yif", body)
object(10, 12, "yaf", greet)
object(10, 12, "vify", body)
object(10, 12, "yim", body)
object(10, 12, "yam", greet)
object(10, 12, "yan", "greet")
object(21, 8, "yan", "bye")
object(10, 12, "yic", table.concat(vim.list_slice(PHP, 7, 22), "\n"):sub(5))
object(10, 12, "yac", table.concat(vim.list_slice(PHP, 5, 23), "\n"))
object(10, 12, "yio", "return str_repeat($name, $times);")
object(10, 12, "yao", table.concat(vim.list_slice(PHP, 9, 11), "\n"):sub(9))
object(7, 30, "yia", "string $name")
object(7, 30, "yaa", "string $name,")
object(14, 12, "yil", "echo $i;")
object(14, 12, "yal", table.concat(vim.list_slice(PHP, 13, 15), "\n"):sub(9))
object(12, 10, "ya/", "// say hello")
object(30, 6, "yix", "box")
object(30, 6, "yax", 'class="box"')

local function jump(row, keys, want)
  vim.api.nvim_win_set_cursor(0, { row, 0 })
  vim.cmd("normal! ^")
  t.keys(keys)
  local got = vim.api.nvim_win_get_cursor(0)[1]
  t.check(("%s from line %d lands on %d"):format(keys, row, want), got == want, got)
end
jump(1, "]f", 7)
jump(7, "]f", 19)
jump(19, "]f", 25)
jump(28, "[f", 25)
jump(25, "[f", 19)
jump(1, "]m", 7)
jump(7, "]m", 19)
jump(23, "[m", 19)
jump(1, "]]", 5)
jump(28, "[[", 5)

object(10, 30, "vvy", "$name")
object(10, 30, "vvvy", "($name, $times)")
object(10, 30, "vvvvy", "str_repeat($name, $times)")
object(10, 30, "vvvvVy", "($name, $times)")
object(10, 30, "vvvvVVy", "$name")
object(10, 30, "vvVy", "$name")
object(10, 30, "vVy", PHP[10] .. "\n")
object(16, 25, "vvvy", "$name")

local BLADE = {
  "@if ($user)", -- 1
  '  <div class="card" x-data="{ open: false }">',
  "    {{ $user->name }}",
  "  </div>",
  "@endif", -- 5
}
local blade = dir .. "/card.blade.php"
vim.fn.writefile(BLADE, blade)
buf = t.edit(blade)
t.check("blade filetype", vim.bo[buf].filetype == "blade", vim.bo[buf].filetype)
t.check("blade highlighting is on", vim.treesitter.highlighter.active[buf] ~= nil)
has(1, 1, "blade:tag")
has(2, 3, "blade:tag")
has(3, 8, "php_only:variable")
has(2, 31, "javascript:variable.member")
object(2, 10, "yix", "card")
object(2, 10, "yax", 'class="card"')

local grown = {}
for n = 2, 8 do
  grown[#grown + 1] = yank(3, 8, ("v"):rep(n) .. "y")
end
t.check("grow climbs out of embedded PHP into Blade", vim.list_contains(grown, "{{ $user->name }}"), vim.inspect(grown))
