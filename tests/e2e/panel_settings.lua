-- The Settings tab in a real session, driven by typed keys: PHP version reaches the running
-- Intelephense and the next one, format on save formats a PHP file with Pint, and indent width
-- applies to open files. panel_settings.json leaves PHP and what it needs on.
local t = require("e2e.helper")

vim.lsp.handlers["window/showMessageRequest"] = function()
  return vim.NIL
end
vim.o.swapfile = false
t.check("lazy.nvim has nothing left to install", t.wait_lazy(300000))
for _, name in ipairs({ "intelephense", "pint" }) do
  t.check("Mason installed " .. name, t.wait_mason(name, 300000))
end
local panel = require("nimblevim.panel")
local state = require("nimblevim.state")
local icons = require("nimblevim.ui.icons")

-- What Intelephense reads when it asks for its settings.
local pulled = {}
local on_configuration = vim.lsp.handlers["workspace/configuration"]
vim.lsp.handlers["workspace/configuration"] = function(err, params, ctx)
  local result = on_configuration(err, params, ctx)
  local client = vim.lsp.get_client_by_id(ctx.client_id)
  if client and client.name == "intelephense" and type(result) == "table" then
    for _, section in ipairs(result) do
      pulled[#pulled + 1] = vim.tbl_get(section, "environment", "phpVersion")
    end
  end
  return result
end

local function row(label)
  for i, line in ipairs(panel.lines()) do
    if line:match("^    " .. vim.pesc(label) .. "  ") then
      return i, line
    end
  end
end
local function press(label, keys)
  local i = row(label)
  t.check("the " .. label .. " row is shown", i ~= nil, vim.inspect(panel.lines()))
  vim.api.nvim_win_set_cursor(panel.info().win, { i, 0 })
  t.keys(keys)
  local _, line = row(label)
  return line
end
local function message()
  return (panel.info() or {}).message or ""
end
local function lines(buf)
  return vim.api.nvim_buf_get_lines(buf, 0, -1, false)
end

local project = vim.fn.stdpath("cache") .. "/settings-project"
vim.fn.delete(project, "rf")
vim.fn.mkdir(project, "p")
vim.fn.system({ "cp", "-R", t.repo .. "/tests/e2e/fixtures/laravel/.", project })
project = vim.uv.fs_realpath(project)
vim.cmd.cd(project)
local spoilt = {
  "<?php",
  "",
  "namespace App;",
  "",
  "class Spoilt",
  "{",
  "public function hello(): string",
  "{",
  "return 'hello';",
  "}",
  "}",
}
vim.fn.writefile(spoilt, project .. "/app/Spoilt.php")
local php = t.edit(project .. "/app/Spoilt.php")
local function intelephense()
  local c = vim.lsp.get_clients({ bufnr = php, name = "intelephense" })[1]
  return c and c.initialized and c
end
t.check("Intelephense attaches", t.wait(120000, intelephense))
t.check(
  "it starts on PHP 8.4",
  vim.tbl_get(intelephense().settings, "intelephense", "environment", "phpVersion") == "8.4"
)
local first = intelephense()

-- PHP version.

t.keys(",m3")
t.check(",m then 3 shows Settings", panel.is_open() and panel.info().tab == "settings")
local line = press("PHP version", "<CR>")
t.check(
  "narrow, Enter opens the details under the row",
  line
    and line:match("^    PHP version%s+8%.4  " .. vim.pesc(icons.get("chevron.open").glyph) .. " $") ~= nil
    and table.concat(panel.details(), "\n"):find(icons.get("mark.chosen").glyph .. " 8.4", 1, true),
  line
)
t.keys("<CR>")
line = press("PHP version", "<Space>")
t.check("Space makes it 8.5, in use now", line and line:match("^    PHP version%s+8%.5$") ~= nil, line)
t.check("saved", vim.tbl_get(state.read(), "settings", "lang.php", "php_version") == "8.5", vim.inspect(state.read()))
t.check("the message says so", message() == "PHP version is 8.5, in use now", message())
t.check(
  "the running Intelephense has 8.5",
  vim.tbl_get(first.settings, "intelephense", "environment", "phpVersion") == "8.5"
)
t.check(
  "and reads 8.5 when it asks for its settings again",
  t.wait(15000, function()
    return pulled[#pulled] == "8.5"
  end),
  vim.inspect(pulled)
)
t.check("nothing waits for a restart", #require("nimblevim.panel.restart").pending() == 0)
t.keys("q")

first:stop(true)
t.wait(10000, function()
  return first:is_stopped()
end)
vim.cmd("edit")
t.check(
  "an Intelephense started after the change has 8.5",
  t.wait(60000, function()
    local c = intelephense()
    return c and c.id ~= first.id and vim.tbl_get(c.settings, "intelephense", "environment", "phpVersion") == "8.5"
  end)
)

-- Format on save.

vim.cmd("silent write")
t.check(
  "with format on save off, saving leaves the file as typed",
  vim.deep_equal(vim.fn.readfile(project .. "/app/Spoilt.php"), spoilt)
)
t.keys(",m3")
line = press("Format on save", "<Space>")
t.check(
  "Space switches it on, in use now",
  line and line:match("Format on save%s+" .. vim.pesc(icons.get("mark.on").glyph) .. " yes$") ~= nil,
  line
)
t.check(
  "saved",
  vim.deep_equal(state.read().settings["editor.format"], { format_on_save = true }),
  vim.inspect(state.read())
)
t.keys("q")
t.check("back in the PHP file", vim.api.nvim_get_current_buf() == php)
vim.api.nvim_buf_set_lines(php, -1, -1, false, { "" })
vim.cmd("silent write")
local written = vim.fn.readfile(project .. "/app/Spoilt.php")
t.check(
  "saving formats the file with Pint",
  vim.list_contains(written, "    public function hello(): string")
    and vim.list_contains(written, "        return 'hello';"),
  vim.inspect(written)
)
t.check("the buffer matches the file", vim.deep_equal(lines(php), written), vim.inspect(lines(php)))

-- Indent width.

vim.fn.writefile({ "notes" }, project .. "/notes.txt")
local notes = t.edit(project .. "/notes.txt")
t.check("a text file starts at 2", vim.bo[notes].shiftwidth == 2)
t.keys(",m3")
line = press("Indent width", "<Space>")
t.check("Space makes it 4, now", line and line:match("Indent width%s+4$") ~= nil, line)
t.keys("q")
t.check("the open text file now indents by 4", vim.bo[notes].shiftwidth == 4 and vim.bo[notes].tabstop == 4)
t.check("so does the open PHP file", vim.bo[php].shiftwidth == 4)
t.check(
  "nimble.json holds only the changes",
  vim.deep_equal(state.read().settings, {
    core = { indent_width = 4 },
    ["editor.format"] = { format_on_save = true },
    ["lang.php"] = { php_version = "8.5" },
  }),
  vim.inspect(state.read().settings)
)

-- Back to the defaults with d.

t.keys(",m3")
for _, label in ipairs({ "PHP version", "Format on save", "Indent width" }) do
  press(label, "d")
end
t.keys("q")
t.check("d on each leaves no settings in nimble.json", state.read().settings == nil, vim.inspect(state.read()))
t.check("the text file is back to 2", vim.bo[notes].shiftwidth == 2)
t.check(
  "the running Intelephense is back on 8.4",
  vim.tbl_get(intelephense().settings, "intelephense", "environment", "phpVersion") == "8.4"
)
