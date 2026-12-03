-- The keys of the core and the built modules that no other e2e test types, each typed once.
-- Neovim's own LSP keys run against a language server in this process.
local t = require("e2e.helper")

local ok, pending = t.wait_lazy(300000)
t.check("lazy.nvim has nothing left to install", ok, pending)
t.check("yanks stay inside the test", vim.fn["provider#clipboard#Executable"]() == "e2e")
vim.o.swapfile = false

local dir = vim.fn.stdpath("cache") .. "/keys"
vim.fn.delete(dir, "rf")
vim.fn.mkdir(dir, "p")

local function sample(name, text, row, col)
  local path = dir .. "/" .. name
  vim.fn.writefile(text, path)
  local buf = t.edit(path)
  vim.api.nvim_win_set_cursor(0, { row or 1, col or 0 })
  return buf
end
local function lines()
  return vim.api.nvim_buf_get_lines(0, 0, -1, false)
end
local function same(want)
  return vim.deep_equal(lines(), want), vim.inspect(lines())
end
local function row()
  return vim.api.nvim_win_get_cursor(0)[1]
end

-- Core

sample("core.txt", { "foo", "bar" })
t.keys("i;;")
t.check(";; adds ; at the end of the line", same({ "foo;", "bar" }))
t.keys("ji,,")
t.check(",, adds , at the end of the line", same({ "foo;", "bar," }))

sample("dup.txt", { "a", "b", "c" })
t.keys("Vj,v")
t.check(",v in visual duplicates the selection", same({ "a", "b", "a", "b", "c" }))

sample("all.txt", { "one", "two" })
t.keys(",,ay")
t.check(",,a selects all", vim.fn.getreg("+") == "one\ntwo\n", vim.inspect(vim.fn.getreg("+")))
vim.fn.setreg("+", "")
t.keys(",,y")
t.check(",,y copies the whole file", vim.fn.getreg("+") == "one\ntwo\n", vim.inspect(vim.fn.getreg("+")))

t.keys(",4")
t.check(",4 indents with 4 spaces", vim.bo.shiftwidth == 4 and vim.bo.tabstop == 4 and vim.bo.expandtab)
t.keys(",2")
t.check(",2 indents with 2 spaces", vim.bo.shiftwidth == 2 and vim.bo.tabstop == 2 and vim.bo.expandtab)

sample("replace.txt", { "foo bar foo", "foo" })
t.keys("viw<C-f>baz<CR>a")
t.check("<C-f> replaces the selection everywhere", same({ "baz bar baz", "baz" }))

t.keys("<leader>cp")
t.check("<leader>cp copies the file path", vim.fn.getreg("+") == vim.fn.expand("%:p"), vim.fn.getreg("+"))

local opened
local ui_open = vim.ui.open
vim.ui.open = function(path)
  opened = path
  return nil, nil
end
t.keys("<leader>x")
vim.ui.open = ui_open
t.check("<leader>x opens the file in its app", opened == vim.fn.expand("%:p"), opened)

local hl = vim.o.hlsearch
t.keys("H")
t.check("H toggles search highlight", vim.o.hlsearch ~= hl)
t.keys("H")

-- The keys from the old config, with the plugins that map Insert keys (completion, pairs) loaded.
sample("indent.lua", { "local a = 1", "local b = 2" })
t.keys("Vj>>")
t.check("visual > keeps the selection, so > again indents more", same({ "    local a = 1", "    local b = 2" }))
t.keys("<<Esc>")
t.check("visual < keeps it too", same({ "  local a = 1", "  local b = 2" }))

sample("paste.txt", { "keep one two" })
t.keys("yiwwviwpwviwp")
t.check("visual p keeps what was copied", same({ "keep keep keep" }))

sample("wrap.txt", { string.rep("word ", 60), "next" })
vim.wo.wrap = true
t.keys("j")
t.check("j on wrapped text stays on the line", row() == 1, row())
t.keys("1j")
t.check("1j goes to the next line", row() == 2, row())
vim.wo.wrap = false

sample("step.lua", { "f(x)" }, 1, 2)
t.keys("i<C-l>y<Esc>")
t.check("insert Ctrl-l steps over the next character", same({ "f(xy)" }))
t.keys("A<C-l>z<Esc>")
t.check("insert Ctrl-l at the end of the line stays in Insert", same({ "f(xy)z" }))

sample("push.lua", { "if x then", "  call()", "end" }, 2, 2)
t.keys("<C-j>")
t.check("Ctrl-j pushes the text down, leaving an empty line", same({ "if x then", "", "  call()", "end" }))
t.keys("<C-k>")
t.check("Ctrl-k pulls it back an indent step", same({ "if x then", "", "call()", "end" }))
t.keys("<C-k>")
t.check("Ctrl-k at no indent joins it onto the line above", same({ "if x then", "call()", "end" }))

vim.cmd("split")
local wins = #vim.api.nvim_tabpage_list_wins(0)
t.keys("q:")
t.check("q: closes the window", #vim.api.nvim_tabpage_list_wins(0) == wins - 1, #vim.api.nvim_tabpage_list_wins(0))
t.check("q: opens no command-line window", vim.fn.getcmdwintype() == "", vim.fn.getcmdwintype())

local diag = sample("diag.txt", { "one", "two", "three" }, 2)
local ns = vim.api.nvim_create_namespace("nimble.keys")
vim.diagnostic.set(ns, diag, {
  { lnum = 0, col = 0, message = "first problem", severity = vim.diagnostic.severity.ERROR },
  { lnum = 2, col = 0, message = "last problem", severity = vim.diagnostic.severity.ERROR },
})
t.keys("]d")
t.check("]d goes to the next diagnostic", row() == 3, row())
t.keys("[d")
t.check("[d goes to the previous diagnostic", row() == 1, row())
local function float_text()
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    -- Not a one-cell join on a frame's border (ui/frame.lua).
    if vim.api.nvim_win_get_config(win).relative ~= "" and vim.api.nvim_win_get_width(win) > 1 then
      return table.concat(vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(win), 0, -1, false), "\n"), win
    end
  end
end
local function close_floats()
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    if vim.api.nvim_win_get_config(win).relative ~= "" then
      vim.api.nvim_win_close(win, true)
    end
  end
end
close_floats()
t.keys("<leader>d")
local text = float_text()
t.check("<leader>d shows the diagnostic in a popup", text and text:find("first problem", 1, true) ~= nil, text)
t.keys("<Esc>")
t.check("Esc closes the popup", float_text() == nil, float_text())
t.check("and leaves no Esc key behind on the file", vim.fn.maparg("<Esc>", "n", false, true).buffer ~= 1)
t.keys("<leader>d")
t.keys("<leader>d")
t.check("<leader>d again goes into the popup", vim.api.nvim_win_get_config(0).relative ~= "")
t.keys("<Esc>")
t.check("Esc closes it from inside too", float_text() == nil, float_text())
close_floats()
vim.diagnostic.reset(ns, diag)

-- Neovim's own keys the key map lists

sample("builtin.txt", { "abc", "  def" })
t.keys("A!<Esc>gg0giX<Esc>")
t.check("gi inserts where insert mode stopped", same({ "abc!X", "  def" }))
t.keys("gggJ")
t.check("gJ joins without spaces", same({ "abc!X  def" }))
t.keys("gg0")
local shown = vim.api.nvim_exec2("lua require('e2e.helper').keys('ga')", { output = true }).output
t.check("ga shows the character code", shown:find("<a>  97", 1, true) ~= nil, shown)

sample("tag.html", { "<div><b>hi</b></div>" }, 1, 8)
t.keys("yit")
t.check("it selects inside a tag", vim.fn.getreg("+") == "hi", vim.fn.getreg("+"))
t.keys("yat")
t.check("at selects around a tag", vim.fn.getreg("+") == "<b>hi</b>", vim.fn.getreg("+"))

-- A language server in this process for gd, gri, grt, gra and grn.
local function range(line, a, b)
  return { start = { line = line, character = a or 0 }, ["end"] = { line = line, character = b or 3 } }
end
local lsp_buf = sample("code.nimbletest", { "foo uses bar", "bar", "type Bar", "impl foo" }, 1, 0)
vim.bo[lsp_buf].filetype = "nimbletest"
local uri = vim.uri_from_bufnr(lsp_buf)
local function edit(newText)
  return { changes = { [uri] = { { range = range(0, 0, 3), newText = newText } } } }
end
local RESULTS = {
  initialize = {
    capabilities = {
      definitionProvider = true,
      implementationProvider = true,
      typeDefinitionProvider = true,
      codeActionProvider = true,
      renameProvider = true,
    },
  },
  ["textDocument/definition"] = { { uri = uri, range = range(1) }, { uri = uri, range = range(3, 5, 8) } },
  ["textDocument/implementation"] = { { uri = uri, range = range(3) } },
  ["textDocument/typeDefinition"] = { { uri = uri, range = range(2) } },
  ["textDocument/codeAction"] = { { title = "Shout", edit = edit("FOO") } },
  ["textDocument/rename"] = edit("qux"),
}
local function fake_server(dispatchers)
  local closing, id = false, 0
  return {
    request = function(method, _, callback)
      id = id + 1
      vim.schedule(function()
        callback(nil, RESULTS[method])
      end)
      return true, id
    end,
    notify = function(method)
      if method == "exit" then
        dispatchers.on_exit(0, 15)
      end
      return true
    end,
    is_closing = function()
      return closing
    end,
    terminate = function()
      closing = true
    end,
  }
end
vim.lsp.start({ name = "nimble-fake", cmd = fake_server, root_dir = dir }, { bufnr = lsp_buf })
t.check(
  "fake server attached",
  t.wait(5000, function()
    return #vim.lsp.get_clients({ bufnr = lsp_buf, method = "textDocument/implementation" }) > 0
  end)
)

t.keys("gri")
t.check(
  "gri goes to the implementation",
  t.wait(3000, function()
    return row() == 4
  end),
  row()
)
vim.api.nvim_win_set_cursor(0, { 1, 0 })
t.keys("grt")
t.check(
  "grt goes to the type definition",
  t.wait(3000, function()
    return row() == 3
  end),
  row()
)

local ui_select, ui_input = vim.ui.select, vim.ui.input
vim.ui.select = function(items, _, on_choice)
  on_choice(items[1], 1)
end
vim.ui.input = function(_, on_confirm)
  on_confirm("qux")
end
vim.api.nvim_win_set_cursor(0, { 1, 0 })
t.keys("gra")
t.check(
  "gra runs a code action",
  t.wait(3000, function()
    return lines()[1] == "FOO uses bar"
  end),
  lines()[1]
)
t.keys("grn")
t.check(
  "grn renames",
  t.wait(3000, function()
    return lines()[1] == "qux uses bar"
  end),
  lines()[1]
)
vim.ui.select, vim.ui.input = ui_select, ui_input

-- gd with several definitions and editor.finder on: a Telescope list.
local function picker()
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.bo[buf].filetype == "TelescopePrompt" then
      return require("telescope.actions.state").get_current_picker(buf), buf
    end
  end
end
t.keys("gd")
t.check(
  "gd with two definitions opens a Telescope list",
  t.wait(5000, function()
    local p = picker()
    return p and p.prompt_title == "LSP Definitions"
  end),
  picker() and picker().prompt_title
)
t.keys("<Ignore>")
local _, prompt = picker()
if prompt then
  require("telescope.actions").close(prompt)
end

-- gd with one definition in another file and editor.finder on: straight there, no list left open.
local other = dir .. "/other.nimbletest"
vim.fn.writefile({ "", "  bar here" }, other)
RESULTS["textDocument/definition"] = { { uri = vim.uri_from_fname(other), range = range(1, 2, 5) } }
vim.api.nvim_set_current_buf(lsp_buf)
vim.api.nvim_win_set_cursor(0, { 1, 0 })
t.keys("gd")
t.check(
  "gd with one definition jumps to it",
  t.wait(5000, function()
    return vim.api.nvim_buf_get_name(0) == vim.fs.normalize(other)
  end),
  vim.api.nvim_buf_get_name(0)
)
t.check("on its line and column", vim.deep_equal(vim.api.nvim_win_get_cursor(0), { 2, 2 }))
t.check("no Telescope list is left open", picker() == nil)
vim.api.nvim_set_current_buf(lsp_buf)

-- editor.syntax: swap parameters

sample("swap.lua", { "foo(a, b, c)" }, 1, 4)
t.keys("<leader>>")
t.check("<leader>> swaps a parameter right", same({ "foo(b, a, c)" }))
sample("swap2.lua", { "foo(a, b, c)" }, 1, 7)
t.keys("<leader><")
t.check("<leader>< swaps a parameter left", same({ "foo(b, a, c)" }))

-- editor.editing: the <C-_> twins

sample("twins.lua", { "local a = 1", "local b = 2", "", "local function f()", "  return 1", "end" })
t.keys("Vj<C-_><C-_>")
t.check(
  "<C-_><C-_> comments a selection",
  same({ "-- local a = 1", "-- local b = 2", "", "local function f()", "  return 1", "end" })
)
t.keys("u")
t.keys("<C-_>s")
t.check(
  "<C-_>s comments the sentence",
  same({ "-- local a = 1", "-- local b = 2", "", "local function f()", "  return 1", "end" })
)
t.keys("u")
vim.api.nvim_win_set_cursor(0, { 5, 2 })
t.keys("<C-_>f")
t.check(
  "<C-_>f comments the function",
  same({ "local a = 1", "local b = 2", "", "-- local function f()", "--   return 1", "-- end" })
)

-- editor.buffers: <leader>3 to <leader>8

vim.cmd("silent! %bwipeout!")
local names = {}
for n = 1, 9 do
  names[n] = "buf" .. n
  vim.fn.writefile({ names[n] }, dir .. "/" .. names[n] .. ".txt")
  t.edit(dir .. "/" .. names[n] .. ".txt")
end
vim.cmd.redrawtabline()
for n = 3, 8 do
  t.keys("<leader>" .. n)
  local name = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(0), ":t:r")
  t.check(("<leader>%d shows buffer %d"):format(n, n), name == names[n], name)
end

-- Ctrl-j and Ctrl-k are Normal keys in files; the finder's prompt and the panel's filter still move
-- their lists with them.
sample("lists.txt", { "x" })
t.keys("<C-p>")
t.check(
  "Ctrl-p opens the file finder",
  t.wait(5000, function()
    local p = picker()
    return p and p.prompt_title == "Find files" and p.manager and p.manager:num_results() >= 3
  end),
  picker() and picker().prompt_title
)
t.keys("<Ignore>")
local finder, finder_prompt = picker()
local function selected()
  return finder:get_selection_row()
end
local first = selected()
-- t.keys ends Insert after each call, so each one starts it again in the prompt.
t.keys("a<C-j>")
t.check("Ctrl-j in the finder's prompt moves its selection", selected() ~= first, selected())
t.check("and types nothing", picker():_get_prompt() == "", picker():_get_prompt())
t.keys("a<C-k>")
t.check("Ctrl-k moves it back", selected() == first, selected())
require("telescope.actions").close(finder_prompt)
vim.cmd.stopinsert()

t.keys(",m")
local panel = require("nimblevim.panel")
t.check("the panel opens", panel.is_open())
local pwin = panel.info().win
local function panel_row()
  return vim.api.nvim_win_get_cursor(pwin)[1]
end
local top = panel_row()
t.keys("/<C-j><C-j><CR>")
local down = panel_row()
t.check("Ctrl-j in the panel's filter moves down the list", down > top, top .. " -> " .. down)
t.keys("/<C-k><CR>")
t.check("Ctrl-k moves back up", panel_row() < down and panel_row() > top, panel_row())
t.keys("j")
t.check("j in the panel moves a row, not through the global j", panel_row() == down, panel_row())
panel.close()

-- At run time, with every plugin loaded: no plugin has replaced a Nimble key or mapped a longer key
-- that starts with one, which would make it wait.
local Config = require("lazy.core.config")
local all = vim.tbl_filter(function(name)
  return Config.plugins[name]._.cond ~= false
end, vim.tbl_keys(Config.plugins))
t.check("every plugin loads", pcall(require("lazy").load, { plugins = all }))
vim.cmd("enew")
local replaced, longer = t.key_conflicts()
t.check("no plugin replaced a Nimble key", #replaced == 0, table.concat(replaced, "\n"))
t.check("no plugin key starts with a Nimble key", #longer == 0, table.concat(longer, "\n"))
