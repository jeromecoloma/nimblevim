-- lang.php in a Laravel project: Intelephense, Pint, blade-formatter, Blade highlighting, blade-nav.
-- By default it runs on a copy of the small project in fixtures/laravel. To run it on a real one,
-- read only, set NIMBLE_E2E_LARAVEL to its folder. Nothing is written inside that project; the
-- formatting checks work on copies under the test root.
local t = require("e2e.helper")

local function first(paths, pred)
  table.sort(paths)
  for _, path in ipairs(paths) do
    if pred(path) then
      return path
    end
  end
end

local function has(path, text)
  return table.concat(vim.fn.readfile(path), "\n"):find(text, 1, true) ~= nil
end

local project = vim.env.NIMBLE_E2E_LARAVEL
if project then
  project = vim.fs.normalize(project)
  t.check("NIMBLE_E2E_LARAVEL is a Laravel project", vim.fn.filereadable(project .. "/artisan") == 1, project)
else
  project = vim.fn.stdpath("cache") .. "/laravel-fixture"
  vim.fn.delete(project, "rf")
  vim.fn.mkdir(project, "p")
  vim.fn.system({ "cp", "-R", t.repo .. "/tests/e2e/fixtures/laravel/.", project })
  t.check("copied the fixture project", vim.v.shell_error == 0 and vim.fn.filereadable(project .. "/artisan") == 1)
end
project = vim.uv.fs_realpath(project)

-- A controller that extends the base Controller, a Blade view, and a page that uses a component.
local controller = first(vim.fn.globpath(project, "app/Http/Controllers/**/*.php", false, true), function(path)
  return has(path, "extends Controller")
end)
local blade_files = vim.fn.globpath(project, "resources/views/**/*.blade.php", false, true)
local view = first(blade_files, function()
  return true
end)
local page, component
first(blade_files, function(path)
  local name = table.concat(vim.fn.readfile(path), "\n"):match("<x%-([%w%.%-]+)")
  local file = name and ("%s/resources/views/components/%s.blade.php"):format(project, name:gsub("%.", "/"))
  if file and vim.fn.filereadable(file) == 1 then
    page, component = path, file
    return true
  end
end)
t.check("found a controller", controller ~= nil)
t.check("found a Blade view", view ~= nil)
local class = controller
  and table.concat(vim.fn.readfile(controller), "\n"):match("class%s+([%w_]+)%s+extends Controller")

local function lines(buf)
  return vim.api.nvim_buf_get_lines(buf, 0, -1, false)
end

local function find(buf, text)
  for i, l in ipairs(lines(buf)) do
    local col = l:find(text, 1, true)
    if col then
      return i, col - 1
    end
  end
end

local function intelephense(buf)
  local c = vim.lsp.get_clients({ bufnr = buf, name = "intelephense" })[1]
  return c and c.initialized and c
end

local function float_text()
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    -- Not a one-cell join on a frame's border (ui/frame.lua).
    if vim.api.nvim_win_get_config(win).relative ~= "" and vim.api.nvim_win_get_width(win) > 1 then
      return table.concat(lines(vim.api.nvim_win_get_buf(win)), "\n"), win
    end
  end
end

-- Intelephense asks through a prompt once it has activated a licence, and headless nvim cannot answer.
vim.lsp.handlers["window/showMessageRequest"] = function()
  return vim.NIL
end
-- A run stopped half way must not leave swap files that stop the next one.
vim.o.swapfile = false

t.check("lazy.nvim installed everything", t.wait_lazy(300000))
for _, name in ipairs({ "intelephense", "pint", "blade-formatter", "tree-sitter-cli" }) do
  t.check("Mason installed " .. name, t.wait_mason(name, 300000))
end
t.check(
  "the PHP and Blade parsers are installed",
  t.wait(300000, function()
    local have = require("nvim-treesitter").get_installed("parsers")
    return vim.iter({ "php", "php_only", "phpdoc", "blade", "html" }):all(function(p)
      return vim.list_contains(have, p)
    end)
  end, 500),
  vim.inspect(require("nvim-treesitter").get_installed("parsers"))
)

local spec = require("nimblevim.modules").get("lang.php").plugins({ php_version = "8.3" })
t.check(
  "the php_version setting reaches Intelephense",
  vim.tbl_get(spec[1], "opts", "servers", "intelephense", "settings", "intelephense", "environment", "phpVersion")
    == "8.3"
)

-- First, as in real use: blade-nav switches itself off for the session when the first PHP or Blade
-- file it sees is outside a Laravel project.
if page then
  local buf = t.edit(page)
  local row, col = find(buf, "<x-")
  vim.api.nvim_win_set_cursor(0, { row, col + 3 })
  t.keys("gf")
  t.check(
    "gf on a Blade component opens its view (blade-nav)",
    t.wait(10000, function()
      return vim.api.nvim_buf_get_name(0) == component
    end),
    vim.api.nvim_buf_get_name(0)
  )
else
  t.check("skip gf: no page in the project uses a component", true)
end

-- Blade highlighting, on a sample.
local dir = vim.fn.stdpath("cache") .. "/php-test"
vim.fn.delete(dir, "rf")
vim.fn.mkdir(dir, "p")
vim.fn.writefile({
  "@if ($user)",
  "  <p>{{ $user->name }}</p>",
  "@endif",
}, dir .. "/sample.blade.php")
local blade = t.edit(dir .. "/sample.blade.php")
t.check("a .blade.php file is blade", vim.bo[blade].filetype == "blade", vim.bo[blade].filetype)
t.check("Blade highlighting is on", vim.treesitter.highlighter.active[blade] ~= nil)
local function captures(row, col)
  vim.treesitter.get_parser(blade):parse(true)
  return vim.tbl_map(function(c)
    return c.lang .. ":" .. c.capture
  end, vim.treesitter.get_captures_at_pos(blade, row, col))
end
local directive = captures(0, 1)
t.check(
  "a capture inside a directive",
  vim.iter(directive):any(function(c)
    return vim.startswith(c, "blade:")
  end),
  vim.inspect(directive)
)
local echo = captures(1, 10)
t.check("a PHP variable capture inside {{ }}", vim.list_contains(echo, "php_only:variable"), vim.inspect(echo))
t.check("commentstring in Blade comes from the html ftplugin", vim.bo[blade].commentstring == "<!-- %s -->")

-- Formatting, on copies of project files spoilt on purpose.
local function copy(src, dest)
  t.check("found " .. vim.fn.fnamemodify(src, ":t"), vim.fn.filereadable(src) == 1, src)
  vim.fn.writefile(vim.fn.readfile(src), dest)
end
for _, cfg in ipairs({ "pint.json", ".bladeformatterrc.json", ".bladeformatterrc" }) do
  if vim.fn.filereadable(vim.fs.joinpath(project, cfg)) == 1 then
    copy(vim.fs.joinpath(project, cfg), vim.fs.joinpath(dir, cfg))
  end
end
vim.cmd.cd(dir)

local function spoil_and_format(src, dest, formatter)
  copy(src, dest)
  local buf = t.edit(dest)
  local flat = vim.tbl_map(function(l)
    return (l:gsub("^%s+", ""))
  end, lines(buf))
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, flat)
  local names = vim.tbl_map(function(f)
    return f.name
  end, require("conform").list_formatters_to_run(buf))
  t.check(
    formatter .. " is the formatter for " .. vim.bo[buf].filetype,
    vim.deep_equal(names, { formatter }),
    vim.inspect(names)
  )
  t.keys("<leader>f")
  t.check(
    formatter .. " re-indents the spoilt copy",
    t.wait(30000, function()
      return not vim.deep_equal(lines(buf), flat)
        and vim.iter(lines(buf)):any(function(l)
          return l:match("^%s+%S") ~= nil
        end)
    end),
    vim.inspect(lines(buf))
  )
  return buf
end

local php = spoil_and_format(controller, dir .. "/" .. vim.fs.basename(controller), "pint")
t.check(
  "Pint indents method bodies by 8 spaces",
  vim.iter(lines(php)):any(function(l)
    return l:match("^        %S") ~= nil
  end),
  vim.inspect(lines(php))
)
spoil_and_format(view, dir .. "/" .. vim.fs.basename(view), "blade-formatter")

-- Intelephense on the project. A small project can finish indexing before it is seen attached.
local indexed = false
vim.api.nvim_create_autocmd("LspProgress", {
  callback = function(ev)
    local value = ev.data.params.value
    local c = vim.lsp.get_client_by_id(ev.data.client_id)
    if type(value) == "table" and value.kind == "end" and c and c.name == "intelephense" and c.root_dir == project then
      indexed = true
    end
  end,
})
local buf = t.edit(controller)
t.check(
  "Intelephense attaches to a controller",
  t.wait(120000, function()
    return intelephense(buf)
  end)
)
local client = intelephense(buf)
t.check("its root is the Laravel app", client.root_dir == vim.fs.normalize(project), client.root_dir)
t.check("it targets PHP 8.4", vim.tbl_get(client.settings, "intelephense", "environment", "phpVersion") == "8.4")
t.check("it does not format, Pint does", client.server_capabilities.documentFormattingProvider == false)

t.check(
  "Intelephense finishes indexing",
  t.wait(240000, function()
    return indexed
  end)
)

local row, col = find(buf, "extends Controller")
vim.api.nvim_win_set_cursor(0, { row, col + #"extends " })
t.keys("gd")
t.check(
  "gd on a class name lands in another file",
  t.wait(15000, function()
    return vim.endswith(vim.api.nvim_buf_get_name(0), "/Controllers/Controller.php")
  end),
  vim.api.nvim_buf_get_name(0)
)
t.check("on the class line", vim.api.nvim_get_current_line():find("class Controller", 1, true) ~= nil)

vim.api.nvim_set_current_buf(buf)
row, col = find(buf, "class " .. class)
vim.api.nvim_win_set_cursor(0, { row, col + #"class " })
vim.fn.setqflist({}, "r")
t.keys("grr")
t.check(
  "grr on a class lists references in other files",
  t.wait(30000, function()
    return vim.iter(vim.fn.getqflist()):any(function(item)
      return item.bufnr ~= buf
    end)
  end),
  vim.inspect(vim.fn.getqflist())
)
vim.cmd.cclose()
vim.api.nvim_set_current_buf(buf)
vim.api.nvim_win_set_cursor(0, { row, col + #"class " })

t.keys("K")
local text
t.check(
  "K shows hover docs",
  t.wait(15000, function()
    text = float_text()
    return text and text:find(class, 1, true)
  end),
  text
)
local _, win = float_text()
vim.api.nvim_win_close(win, true)

t.check(
  "nothing was written in the project",
  vim.iter(vim.api.nvim_list_bufs()):all(function(b)
    return not vim.startswith(vim.api.nvim_buf_get_name(b), project) or not vim.bo[b].modified
  end)
)
