local t = require("e2e.helper")

local ok, pending = t.wait_lazy()
t.check("lazy.nvim has nothing left to install", ok, pending)
-- Intelephense asks through a prompt once it has activated a licence, and headless nvim cannot answer.
vim.lsp.handlers["window/showMessageRequest"] = function()
  return vim.NIL
end

local dir = vim.fn.stdpath("cache") .. "/editing"
vim.fn.delete(dir, "rf")
vim.fn.mkdir(dir, "p")

local function sample(name, lines)
  local path = dir .. "/" .. name
  vim.fn.writefile(lines, path)
  local buf = t.edit(path)
  vim.api.nvim_win_set_cursor(0, { 1, 0 })
  return buf
end
local function lines()
  return vim.api.nvim_buf_get_lines(0, 0, -1, false)
end
local function same(want)
  return vim.deep_equal(lines(), want), vim.inspect(lines())
end

sample("comment.lua", { "local a = 1", "local b = 2", "", "local c = 3" })
t.keys("<C-/><C-/>")
t.check("<C-/><C-/> comments the line", same({ "-- local a = 1", "local b = 2", "", "local c = 3" }))
t.keys("<C-/><C-/>")
t.check("<C-/><C-/> again uncomments it", same({ "local a = 1", "local b = 2", "", "local c = 3" }))
t.keys("<C-_><C-_>")
t.check("<C-_><C-_> comments the line", same({ "-- local a = 1", "local b = 2", "", "local c = 3" }))
t.keys("u")
t.keys("Vj<C-/><C-/>")
t.check("<C-/><C-/> comments a selection", same({ "-- local a = 1", "-- local b = 2", "", "local c = 3" }))
t.keys("u")
t.keys("<C-/>s")
t.check("<C-/>s comments the sentence", same({ "-- local a = 1", "-- local b = 2", "", "local c = 3" }))
t.keys("u")

sample("function.lua", { "local function f()", "  return 1", "end", "local d = 4" })
vim.api.nvim_win_set_cursor(0, { 2, 2 })
if vim.fn.maparg("af", "o") == "" then
  t.check("<C-/>f not checked: editor.syntax has no af text object yet", true)
else
  t.keys("<C-/>f")
  t.check("<C-/>f comments the function", same({ "-- local function f()", "--   return 1", "-- end", "local d = 4" }))
end

t.check("ts-comments is loaded", require("lazy.core.config").plugins["ts-comments.nvim"]._.loaded ~= nil)

sample("surround.txt", { "hello world" })
t.keys('ysiw"')
t.check('ysiw" surrounds the word', same({ '"hello" world' }))
t.keys("cs\"'")
t.check("cs\"' changes the quotes", same({ "'hello' world" }))
t.keys("ds'")
t.check("ds' deletes them", same({ "hello world" }))
t.keys("yss)")
t.check("yss) surrounds the line", same({ "(hello world)" }))

sample("pairs.lua", { "" })
t.keys("i<Esc>")
t.keys("ilocal t = {<Esc>")
t.check("an opening brace gets its pair", same({ "local t = {}" }))
t.keys("o(x<Esc>")
t.check("an opening paren gets its pair", same({ "local t = {}", "(x)" }))

sample("split.lua", { "local t = { 1, 2, 3 }" })
vim.api.nvim_win_set_cursor(0, { 1, 10 })
t.keys("gS")
t.check(
  "gS splits the table",
  t.wait(2000, function()
    return #lines() == 5
  end),
  vim.inspect(lines())
)
t.check("split lines are right", same({ "local t = {", "  1,", "  2,", "  3,", "}" }))
vim.api.nvim_win_set_cursor(0, { 1, 10 })
t.keys("gS")
t.check(
  "gS joins it again",
  t.wait(2000, function()
    return #lines() == 1
  end),
  vim.inspect(lines())
)
t.check("joined line is right", same({ "local t = { 1, 2, 3 }" }))

-- Comment and uncomment give the line back in every language, with the parser's trees (comments
-- in PHP get a phpdoc tree of their own) parsed between the two, as a redraw does.
t.check("Mason installed tree-sitter-cli", t.wait_mason("tree-sitter-cli", 300000))
local parsers = { "php", "php_only", "phpdoc", "blade", "html", "lua", "javascript", "css" }
t.check(
  "the parsers for the comment checks are installed",
  t.wait(300000, function()
    local have = require("nvim-treesitter").get_installed("parsers")
    return vim.iter(parsers):all(function(p)
      return vim.list_contains(have, p)
    end)
  end, 500),
  vim.inspect(require("nvim-treesitter").get_installed("parsers"))
)
local function parse()
  local parser = vim.treesitter.get_parser(0, nil, { error = false })
  if parser then
    parser:parse(true)
  end
end
local round_trips = {
  { "x.php", { "<?php", "", "function f()", "{", "        unset($a[1]);", "}" }, 5, "        // unset($a[1]);" },
  { "y.php", { "<?php", "function f()", "{", "        unset($a[1]);", "}" }, 4, "        // unset($a[1]);" },
  { "x.blade.php", { "<div>", "    <p>{{ $name }}</p>", "</div>" }, 2, "    <!-- <p>{{ $name }}</p> -->" },
  { "x.lua", { "local function f()", "    return 1", "end" }, 2, "    -- return 1" },
  { "x.js", { "function f() {", "    return 1;", "}" }, 2, "    // return 1;" },
  { "x.css", { "a {", "    color: red;", "}" }, 2, "    /* color: red; */" },
}
for _, c in ipairs(round_trips) do
  local name, text, row, commented = c[1], c[2], c[3], c[4]
  sample(name, text)
  -- On the first character of the line, as after typing it: in PHP that is inside the comment.
  for _, key in ipairs({ "<C-/><C-/>", "<C-/>s" }) do
    vim.api.nvim_win_set_cursor(0, { row, 0 })
    t.keys("^")
    parse()
    t.keys(key)
    if key == "<C-/><C-/>" then
      local got = vim.api.nvim_buf_get_lines(0, row - 1, row, false)[1]
      t.check(("%s comments a line in %s"):format(key, name), got == commented, vim.inspect(got))
    else
      t.check(("%s comments in %s"):format(key, name), not vim.deep_equal(lines(), text), vim.inspect(lines()))
      if text[1] == "<?php" then
        t.check(("%s leaves <?php alone in %s"):format(key, name), lines()[1] == "<?php", vim.inspect(lines()))
      end
    end
    t.keys("^")
    parse()
    t.keys(key)
    t.check(("%s again gives the %s lines back"):format(key, name), same(text))
  end
end

-- Ctrl-/ s in the middle of a PHP file comments the statements up to the blank lines around them.
sample("mid.php", { "<?php", "", "$a = 1;", "$b = 2;", "", "$c = 3;", "$d = 4;", "", "$e = 5;" })
vim.api.nvim_win_set_cursor(0, { 6, 0 })
parse()
t.keys("<C-/>s")
t.check(
  "<C-/>s in the middle of a PHP file comments that paragraph",
  same({ "<?php", "", "$a = 1;", "$b = 2;", "", "// $c = 3;", "// $d = 4;", "", "$e = 5;" })
)
