-- New lines in PHP and Blade keep the level of the code around them: o, O and Enter after a
-- statement, after an opening brace and before a closing one, and = reindents to the same levels.
-- PHP is written with 4 spaces (PSR-12, as Pint formats it), whatever the indent width setting.
-- Typed into a Nimble Vim in a terminal of its own, a key at a time, as tab_line_screen.lua does:
-- the first o in a full window scrolls it, and the empty row under the path row (ui/gap.lua) then
-- took the cursor one cell back while Insert mode waited for the next key.
local t = require("e2e.helper")

t.check("lazy.nvim has nothing left to install", t.wait_lazy(300000))

local dir = vim.fs.joinpath(vim.fn.stdpath("cache"), "php-indent")
vim.fn.delete(dir, "rf")
vim.fn.mkdir(dir, "p")
dir = vim.uv.fs_realpath(dir)
local SERVICE = {
  "<?php",
  "",
  "namespace App\\Services;",
  "",
  "use App\\Models\\Product;",
  "",
  "class CartService",
  "{",
  "    /** @var array<int, array{product: Product, quantity: int}> */",
  "    private array $lines = [];",
  "",
  "    public function add(Product $product, int $quantity = 1): void",
  "    {",
  "        $this->lines[] = ['product' => $product, 'quantity' => $quantity];",
  "    }",
  "",
  "    public function count(): int",
  "    {",
  "        return array_sum(array_column($this->lines, 'quantity'));",
  "    }",
  "",
  "    public function subtotal(): int",
  "    {",
  "        $total = 0;",
  "",
  "        foreach ($this->lines as $line) {",
  "            $total += $line['product']->price;",
  "        }",
  "",
  "        return $total;",
  "    }",
  "}",
}
local VIEW = {
  "@extends('layouts.shop')",
  "",
  "@section('content')",
  '    <section class="cart">',
  "        <h1>Your cart</h1>",
  '        <p class="cart-count">{{ $count }} items</p>',
  "    </section>",
  "@endsection",
}
vim.fn.writefile(SERVICE, dir .. "/CartService.php")
vim.fn.writefile(VIEW, dir .. "/cart.blade.php")

local sock = vim.fs.joinpath(vim.fn.stdpath("cache"), "php-indent.sock")
vim.fn.delete(sock)
local exit_code
local job = vim.fn.jobstart({ vim.v.progpath, "--listen", sock, "-n", "CartService.php" }, {
  cwd = dir,
  pty = true,
  width = 120,
  height = 34,
  env = { TERM = "xterm-256color", COLORTERM = "truecolor" },
  on_exit = function(_, code)
    exit_code = code
  end,
})
t.check("the editor starts in a terminal", job > 0, job)
local chan
t.check(
  "the test reaches it",
  t.wait(60000, function()
    if vim.uv.fs_stat(sock) then
      local ok, c = pcall(vim.fn.sockconnect, "pipe", sock, { rpc = true })
      chan = ok and c > 0 and c or nil
    end
    return chan ~= nil
  end, 200)
)
local function lua(code, ...)
  return vim.rpcrequest(chan, "nvim_exec_lua", code, { ... })
end
local function pause(ms)
  t.wait(ms, function()
    return exit_code ~= nil
  end)
end
local function ready(name)
  return t.wait(30000, function()
    return pcall(lua, [[
      local name = ...
      assert(vim.fs.basename(vim.api.nvim_buf_get_name(0)) == name)
      assert(vim.treesitter.highlighter.active[vim.api.nvim_get_current_buf()] and vim.bo.indentexpr:find("nvim-treesitter", 1, true))
    ]], name)
  end, 200)
end
t.check("PHP has tree-sitter indent", ready("CartService.php"))

-- From line lnum of the file, each key on its own, then Esc: the line the cursor ends on.
local function typed(name, lnum, keys)
  lua(
    [[
      local name, lnum = ...
      vim.cmd("silent edit! " .. name)
      vim.api.nvim_win_set_cursor(0, { lnum, 0 })
    ]],
    name,
    lnum
  )
  ready(name)
  for _, key in ipairs(keys) do
    vim.rpcrequest(chan, "nvim_input", key)
    pause(150)
  end
  vim.rpcrequest(chan, "nvim_input", "<Esc>")
  pause(150)
  return lua([[return vim.api.nvim_get_current_line()]])
end
local function expect(name, lnum, keys, want, what)
  local got = typed(name, lnum, keys)
  t.check(("%s: %s"):format(name, what), got == want, ("%q, want %q"):format(got, want))
end

t.check("PHP indents with 4 spaces", lua([[return vim.bo.shiftwidth == 4 and vim.bo.expandtab]]))
local php = "CartService.php"
expect(php, 24, { "o", "$x" }, "        $x", "o after a statement in a method keeps its level")
expect(php, 24, { "O", "$x" }, "        $x", "O above it too")
expect(php, 24, { "A", "<CR>", "$x" }, "        $x", "Enter at the end of it too")
expect(php, 23, { "o", "$x" }, "        $x", "o after the method's opening brace goes one level in")
expect(php, 26, { "A", "<CR>", "$x" }, "            $x", "Enter after an opening brace goes one level in")
expect(php, 27, { "A", "<CR>", "}" }, "        }", "a closing brace typed on a new line goes back a level")
expect(php, 30, { "o", "$x" }, "        $x", "o before the method's closing brace keeps the body's level")
expect(php, 31, { "O", "$x" }, "        $x", "O on the closing brace too")
expect(php, 31, { "o", "$x" }, "    $x", "o after the method's closing brace is at the class's level")
local reindented = lua([[
  vim.cmd("silent edit! CartService.php")
  vim.api.nvim_buf_set_lines(0, 23, 24, false, { "$total = 0;" })
  vim.api.nvim_buf_set_lines(0, 26, 27, false, { "  $total += $line['product']->price;" })
  vim.cmd("normal! gg=G")
  return vim.api.nvim_buf_get_lines(0, 0, -1, false)
]])
t.check("= reindents to the same levels", vim.deep_equal(reindented, SERVICE), vim.inspect(reindented))

local blade = "cart.blade.php"
lua([[vim.cmd("silent edit! cart.blade.php")]])
t.check("Blade has tree-sitter indent", ready(blade))
t.check("Blade indents with 4 spaces", lua([[return vim.bo.shiftwidth == 4 and vim.bo.expandtab]]))
expect(blade, 5, { "o", "x" }, "        x", "o after a tag keeps its level")
expect(blade, 5, { "O", "x" }, "        x", "O above it too")
expect(blade, 4, { "A", "<CR>", "x" }, "        x", "Enter after an opening tag goes one level in")
expect(blade, 3, { "o", "x" }, "    x", "o after @section goes one level in")
expect(blade, 6, { "o", "x" }, "        x", "o before a closing tag keeps the level inside it")

-- A .editorconfig still has the last word.
vim.fn.writefile({ "root = true", "", "[*.php]", "indent_size = 2" }, dir .. "/.editorconfig")
t.check(
  "an .editorconfig width wins",
  lua([[
    vim.cmd("silent! %bwipeout!")
    vim.cmd("edit CartService.php")
    return vim.bo.shiftwidth
  ]]) == 2
)

pcall(lua, [[vim.cmd("qall!")]])
t.wait(5000, function()
  return exit_code ~= nil
end)
vim.fn.jobstop(job)
vim.fn.delete(dir, "rf")
