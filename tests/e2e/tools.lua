-- The git extras and tools modules: fugitive, diff viewer, diagnostics list, Markdown rendering,
-- tag jumps, PHP refactor menu and the Pest test runner. The modules nimble.json has on are checked
-- first, as started; then each off one is switched on with :NimbleOn and checked the same way.
-- tools.json starts with the tools on, git_extras.json (git_extras.lua runs this file) with the git
-- ones on, so each module is checked both ways.
local t = require("e2e.helper")

local ORDER = {
  "git.fugitive",
  "git.diffview",
  "tools.diagnostics-list",
  "tools.markdown-render",
  "tools.tag-jump",
  "tools.php-refactor",
  "tools.test",
}
-- The plugin a module brings, which lazy.nvim does not know while the module is off.
local PLUGIN = {
  ["git.fugitive"] = "vim-fugitive",
  ["git.diffview"] = "diffview-plus.nvim",
  ["tools.diagnostics-list"] = "trouble.nvim",
  ["tools.markdown-render"] = "render-markdown.nvim",
  ["tools.php-refactor"] = "phpactor",
  ["tools.test"] = "neotest",
}

vim.o.swapfile = false
vim.lsp.handlers["window/showMessageRequest"] = function()
  return vim.NIL
end
local messages = {}
local notify = vim.notify
vim.notify = function(msg, ...)
  messages[#messages + 1] = tostring(msg)
  return notify(msg, ...)
end
local function said(text)
  return vim.iter(messages):any(function(m)
    return m:find(text, 1, true) ~= nil
  end)
end

local Config = require("lazy.core.config")
local modules = require("nimblevim.modules")
local ok, pending = t.wait_lazy(300000)
t.check("lazy.nvim has nothing left to install", ok, pending)

local dir = vim.fs.joinpath(vim.fn.stdpath("cache"), t.name)
vim.fn.delete(dir, "rf")
vim.fn.mkdir(dir, "p")
dir = vim.uv.fs_realpath(dir)

local function loaded(name)
  local plugin = Config.plugins[name]
  return plugin ~= nil and plugin._.loaded ~= nil
end
local function command(name, buf)
  if buf then
    return vim.api.nvim_buf_get_commands(buf, {})[name] ~= nil
  end
  return vim.fn.exists(":" .. name) == 2
end
local function sample(name, lines)
  local path = vim.fs.joinpath(dir, name)
  vim.fn.mkdir(vim.fs.dirname(path), "p")
  vim.fn.writefile(lines, path)
  return path
end
local function text(buf)
  return table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n")
end
local function window(ft)
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if vim.bo[vim.api.nvim_win_get_buf(win)].filetype == ft then
      return win
    end
  end
end
local function cursor()
  return vim.api.nvim_win_get_cursor(0)
end
local function parser(lang)
  return t.wait(300000, function()
    return vim.list_contains(require("nvim-treesitter").get_installed("parsers"), lang)
  end, 500)
end
-- Terminal buffers stay: neotest keeps writing its output to one after a run has finished.
local function reset()
  pcall(vim.cmd, "silent! tabonly!")
  pcall(vim.cmd, "silent! only!")
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.bo[buf].buftype ~= "terminal" then
      pcall(vim.api.nvim_buf_delete, buf, { force = true })
    end
  end
end

local repo
local function git(...)
  local cmd = { "git", "-C", repo, "-c", "user.name=Nimble Test", "-c", "user.email=nimble@localhost" }
  local out = vim.system(vim.list_extend(cmd, { ... }), { text = true }):wait()
  t.check("git " .. table.concat({ ... }, " "), out.code == 0, out.stderr)
end
local function git_repo()
  if repo then
    return repo .. "/sample.txt"
  end
  repo = vim.fs.joinpath(dir, "repo")
  vim.fn.mkdir(repo, "p")
  local file = repo .. "/sample.txt"
  vim.fn.writefile({ "one", "two", "three" }, file)
  git("init", "-q")
  git("add", ".")
  git("-c", "commit.gpgsign=false", "commit", "-q", "-m", "first commit")
  vim.fn.writefile({ "one", "two", "three", "four" }, file)
  git("-c", "commit.gpgsign=false", "commit", "-q", "-am", "second commit")
  vim.fn.writefile({ "one", "TWO", "three", "four" }, file)
  return file
end

-- One PHP project for phpactor and Pest. Pest is installed with Composer into the e2e cache once and
-- kept, so only the first run downloads it.
local function php_project()
  local root = vim.fs.joinpath(vim.fn.stdpath("cache"), "pest-project")
  if vim.fn.executable("php") == 0 or vim.fn.executable("composer") == 0 then
    return nil
  end
  if vim.fn.executable(root .. "/vendor/bin/pest") == 0 then
    vim.fn.mkdir(root, "p")
    vim.fn.writefile({
      vim.json.encode({
        name = "nimble/pest",
        autoload = { ["psr-4"] = { ["App\\"] = "src/" } },
        config = { ["allow-plugins"] = { ["pestphp/pest-plugin"] = true } },
      }),
    }, root .. "/composer.json")
    local cmd = { "composer", "require", "--dev", "--no-interaction", "--no-progress", "pestphp/pest" }
    local out = vim.system(cmd, { cwd = root, text = true }):wait(240000)
    t.check("Composer installs Pest for the sample project", out.code == 0, out.stderr)
  end
  vim.fn.mkdir(root .. "/src", "p")
  vim.fn.mkdir(root .. "/tests/Unit", "p")
  vim.fn.writefile({ "<?php", "", "namespace App;", "", "class Hello", "{", "}" }, root .. "/src/Hello.php")
  vim.fn.writefile({ "<?php" }, root .. "/tests/Pest.php")
  -- As pest --init writes it. Without one, Pest 5 cannot start where php.ini turns assertions off,
  -- as Debian's and Ubuntu's do.
  vim.fn.writefile({
    '<?xml version="1.0" encoding="UTF-8"?>',
    '<phpunit bootstrap="vendor/autoload.php" colors="true">',
    '  <testsuites><testsuite name="Unit"><directory>tests</directory></testsuite></testsuites>',
    "</phpunit>",
  }, root .. "/phpunit.xml")
  vim.fn.writefile({
    "<?php",
    "",
    "test('adds', function () {",
    "    expect(1 + 1)->toBe(2);",
    "});",
    "",
    "test('fails', function () {",
    "    expect(1)->toBe(2);",
    "});",
  }, root .. "/tests/Unit/ExampleTest.php")
  return vim.uv.fs_realpath(root)
end

local checks = {}

checks["git.fugitive"] = function(p)
  local file = git_repo()
  vim.cmd.cd(repo)
  t.edit(file)
  t.check(p .. "vim-fugitive is loaded", loaded("vim-fugitive"))
  for _, name in ipairs({ "G", "Git", "Gdiffsplit", "Gvdiffsplit", "Gread", "Gwrite", "GBrowse", "GMove" }) do
    t.check(p .. ":" .. name .. " exists", command(name))
  end
  vim.cmd("Git")
  local win = window("fugitive")
  t.check(p .. ":Git opens the status window", win ~= nil)
  local status = win and text(vim.api.nvim_win_get_buf(win)) or ""
  t.check(
    p .. "which lists the changed file",
    status:find("Unstaged", 1, true) and status:find("sample.txt", 1, true),
    status
  )
  reset()
  t.edit(file)
  vim.cmd("Gvdiffsplit")
  local diffs = vim.tbl_filter(function(w)
    return vim.wo[w].diff
  end, vim.api.nvim_tabpage_list_wins(0))
  t.check(p .. ":Gvdiffsplit diffs the file against the index", #diffs == 2, #diffs)
  vim.cmd("diffoff!")
  reset()
end

-- Diffview opens its diff windows after its panel; closing before that leaves it working on gone windows.
local function side_by_side()
  return t.wait(10000, function()
    local n = 0
    for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
      n = n + (vim.wo[w].diff and 1 or 0)
    end
    return n == 2
  end)
end

local function diff_windows()
  local wins = vim.tbl_filter(function(w)
    return vim.wo[w].diff
  end, vim.api.nvim_tabpage_list_wins(0))
  table.sort(wins, function(a, b)
    return vim.api.nvim_win_get_position(a)[2] < vim.api.nvim_win_get_position(b)[2]
  end)
  return wins
end

checks["git.diffview"] = function(p)
  local file = git_repo()
  vim.cmd.cd(repo)
  -- "four" deleted in the working tree, for the diff's left side.
  local before = vim.fn.readfile(file)
  vim.fn.writefile({ "one", "TWO", "three" }, file)
  t.edit(file)
  for _, name in ipairs({ "DiffviewOpen", "DiffviewClose", "DiffviewFileHistory", "DiffviewToggleFiles" }) do
    t.check(p .. ":" .. name .. " exists", command(name))
  end
  vim.cmd("DiffviewOpen")
  t.check(p .. "diffview loads on :DiffviewOpen", loaded("diffview-plus.nvim"))
  t.check(p .. ":DiffviewOpen opens a tab", #vim.api.nvim_list_tabpages() == 2, #vim.api.nvim_list_tabpages())
  local files
  t.check(
    p .. "its file panel lists the changed file",
    t.wait(10000, function()
      files = window("DiffviewFiles")
      return files and text(vim.api.nvim_win_get_buf(files)):find("sample.txt", 1, true)
    end),
    files and text(vim.api.nvim_win_get_buf(files))
  )
  t.check(p .. "and shows the change side by side", side_by_side())
  local left = diff_windows()[1]
  local deleted = left and vim.api.nvim_win_call(left, function()
    return vim.fn.diff_hlID(4, 1)
  end)
  t.check(
    p .. "the deleted line is a diff line on the left",
    deleted == vim.fn.hlID("DiffAdd"),
    deleted and vim.fn.synIDattr(deleted, "name")
  )
  local winhl = left and vim.wo[left].winhighlight or ""
  t.check(
    p .. "the left side draws it as a deletion",
    winhl:find("DiffAdd:DiffviewDiffAddAsDelete", 1, true) ~= nil,
    winhl
  )
  local bg = vim.api.nvim_get_hl(0, { name = "DiffviewDiffAddAsDelete", link = false }).bg
  local tint = require("nimblevim.theme.palette").diff_delete
  t.check(p .. "on the delete tint", bg and ("#%06x"):format(bg) == tint:lower(), bg and ("#%06x"):format(bg))
  vim.cmd("DiffviewClose")
  vim.fn.writefile(before, file)
  vim.cmd.checktime()
  t.check(p .. ":DiffviewClose closes it", #vim.api.nvim_list_tabpages() == 1)
  t.edit(file)
  vim.cmd("DiffviewFileHistory %")
  local history
  t.check(
    p .. ":DiffviewFileHistory lists the commits",
    t.wait(10000, function()
      history = window("DiffviewFileHistory")
      local listed = history and text(vim.api.nvim_win_get_buf(history)) or ""
      return listed:find("first commit", 1, true) and listed:find("second commit", 1, true)
    end),
    history and text(vim.api.nvim_win_get_buf(history))
  )
  t.check(p .. "and shows the last commit's change side by side", side_by_side())
  vim.cmd("DiffviewClose")
  reset()
end

checks["tools.diagnostics-list"] = function(p)
  t.check(p .. ":Trouble exists", command("Trouble"))
  local buf = t.edit(sample("diag.txt", { "one", "two" }))
  local ns = vim.api.nvim_create_namespace("nimble-e2e")
  vim.diagnostic.set(ns, buf, {
    { lnum = 1, col = 0, message = "nimble sample problem", severity = vim.diagnostic.severity.ERROR },
  })
  vim.cmd("Trouble diagnostics open")
  t.check(p .. "trouble loads on :Trouble", loaded("trouble.nvim"))
  local win
  t.check(
    p .. ":Trouble diagnostics lists the diagnostic",
    t.wait(10000, function()
      win = window("trouble")
      return win and text(vim.api.nvim_win_get_buf(win)):find("nimble sample problem", 1, true)
    end),
    win and text(vim.api.nvim_win_get_buf(win))
  )
  t.check(p .. "at the bottom, 10 lines high", win and vim.api.nvim_win_get_height(win) == 10)
  local list = win and vim.api.nvim_win_get_buf(win)
  for lhs, desc in pairs({ j = "next", k = "prev", ["<Tab>"] = "jump", m = "toggle this buffer" }) do
    local map = {}
    if list then
      map = vim.api.nvim_buf_call(list, function()
        return vim.fn.maparg(lhs, "n", false, true)
      end)
    end
    t.check(
      p .. "the list has " .. lhs,
      map.buffer == 1 and (map.desc or ""):lower():find(desc, 1, true),
      vim.inspect(map)
    )
  end
  vim.cmd("Trouble diagnostics close")
  t.check(
    p .. "and closes",
    t.wait(5000, function()
      return window("trouble") == nil
    end)
  )
  vim.diagnostic.reset(ns)
  reset()
end

checks["tools.markdown-render"] = function(p)
  local early = vim.fn.bufnr(vim.fs.joinpath(dir, "early.md"))
  t.check(p .. "the markdown parsers are installed", parser("markdown") and parser("markdown_inline"))
  local buf = t.edit(sample("notes.md", { "# Title", "", "Some text.", "", "```lua", "local x = 1", "```" }))
  local ns = vim.api.nvim_create_namespace("render-markdown.nvim")
  t.check(
    p .. "render-markdown loads with a Markdown file",
    t.wait(5000, function()
      return loaded("render-markdown.nvim")
    end)
  )
  t.check(p .. ":RenderMarkdown exists", command("RenderMarkdown"))
  if early ~= -1 then
    t.check(
      p .. "a Markdown buffer open before the switch-on is attached too",
      require("render-markdown.core.manager").attached(early)
    )
  end
  t.check(
    p .. "the Markdown buffer gets rendered marks",
    t.wait(10000, function()
      return #vim.api.nvim_buf_get_extmarks(buf, ns, 0, -1, {}) > 0
    end)
  )
  reset()
end

checks["tools.tag-jump"] = function(p)
  t.check(p .. "the html parser is installed", parser("html"))
  t.edit(sample("page.html", {
    "<html>",
    "  <body>",
    '    <div id="a">',
    "      <p>one</p>",
    "      <p>two</p>",
    "      <span>three</span>",
    "    </div>",
    "  </body>",
    "</html>",
  }))
  local function from(row, col, lhs, want, what)
    vim.api.nvim_win_set_cursor(0, { row, col })
    t.keys(lhs)
    t.check(p .. lhs .. " " .. what, vim.deep_equal(cursor(), want), vim.inspect(cursor()))
  end
  from(5, 9, "<leader>jp", { 3, 5 }, "jumps to the parent tag")
  from(5, 9, "<leader>js", { 4, 7 }, "jumps to the previous sibling tag")
  from(5, 9, "<leader>jS", { 6, 7 }, "jumps to the next sibling tag")
  from(3, 5, "<leader>jc", { 4, 7 }, "jumps to the child tag")
  from(4, 7, "<leader>js", { 4, 7 }, "stays put with no previous sibling")
  t.keys("<C-o>")
  t.check(p .. "a jump goes in the jump list", vim.api.nvim_win_get_cursor(0)[1] == 3, vim.inspect(cursor()))
  t.edit(sample("plain.txt", { "no tags here" }))
  t.keys("<leader>jp")
  t.check(p .. "a file with no parser says so", said("Tag jumps: no tree-sitter parser"), vim.inspect(messages))
  reset()
end

checks["tools.php-refactor"] = function(p)
  t.check(p .. "the phpactor plugin is installed", t.wait_lazy(300000))
  local root = php_project()
  if not root then
    t.edit(sample("Hello.php", { "<?php", "class Hello {}" }))
    t.keys("<leader>pm")
    t.check(
      p .. "without PHP or Composer <leader>pm says what is missing",
      said("PHP refactor:"),
      vim.inspect(messages)
    )
    return
  end
  vim.cmd.cd(root)
  local dir_of = Config.plugins.phpactor.dir
  t.check(p .. "phpactor is built", vim.uv.fs_stat(dir_of .. "/vendor/autoload.php") ~= nil, dir_of)
  -- phpactor asks through confirm() and input(), which a headless test cannot answer: right after
  -- phpactor's input functions load, they are replaced by ones that note what was asked.
  vim.g.nimble_asked = vim.NIL
  vim.api.nvim_create_autocmd("SourcePost", {
    pattern = "*/autoload/phpactor/input.vim",
    callback = function()
      vim.cmd([[
        function! phpactor#input#choice(label, choices, keyMap, ResultHandler)
          let g:nimble_asked = {'label': a:label, 'choices': keys(a:choices)}
          throw 'cancelled'
        endfunction
        function! phpactor#input#text(label, default, completionType, ResultHandler)
          let g:nimble_asked = {'label': a:label, 'default': a:default}
          throw 'cancelled'
        endfunction
      ]])
    end,
  })
  local path = root .. "/src/Hello.php"
  local early = vim.fn.bufnr(path) ~= -1
  if early then
    vim.cmd.buffer(vim.fn.bufnr(path))
    t.check(p .. "in a PHP file open before the switch-on phpactor waits for a key", not loaded("phpactor"))
  else
    t.edit(path)
  end
  vim.api.nvim_win_set_cursor(0, { 5, 6 })
  t.keys("<leader>pm")
  t.check(p .. (early and "<leader>pm loads phpactor" or "phpactor is loaded"), loaded("phpactor"))
  local asked = vim.g.nimble_asked
  t.check(
    p .. "<leader>pm opens the refactor menu",
    type(asked) == "table" and type(asked.choices) == "table" and #asked.choices > 0,
    vim.inspect(asked) .. " " .. vim.inspect(messages)
  )
  vim.g.nimble_asked = vim.NIL
  t.keys("<leader>pn")
  asked = vim.g.nimble_asked
  t.check(
    p .. "<leader>pn starts a new class (phpactor asks its first question)",
    type(asked) == "table" and type(asked.label) == "string" and asked.label ~= "",
    vim.inspect(asked) .. " " .. vim.inspect(messages)
  )
  t.check(p .. ":PhpactorClassNew exists", command("PhpactorClassNew"))
  local later = t.edit(root .. "/tests/Pest.php")
  t.check(p .. "a PHP file opened after has :PhpactorContextMenu", command("PhpactorContextMenu", later))
  local php = vim.g.phpactorPhpBin
  vim.g.phpactorPhpBin = "nimble-missing-php"
  t.keys("<leader>pm")
  vim.g.phpactorPhpBin = php
  t.check(
    p .. "without PHP <leader>pm says so",
    said("PHP refactor: nimble-missing-php is not on your PATH"),
    vim.inspect(messages)
  )
  reset()
end

-- After a run neotest shows the output of the failed test under the cursor in a terminal popup.
local function output_popup()
  local popup
  t.wait(10000, function()
    for _, win in ipairs(vim.api.nvim_list_wins()) do
      local buf = vim.api.nvim_win_get_buf(win)
      if vim.api.nvim_win_get_config(win).relative ~= "" and vim.bo[buf].buftype == "terminal" then
        popup = win
        return true
      end
    end
  end)
  if popup then
    vim.api.nvim_win_close(popup, true)
  end
  return popup ~= nil
end

checks["tools.test"] = function(p)
  t.check(p .. "the php parser is installed", parser("php"))
  -- neotest starts outside the project; the Pest run below follows a :cd into it.
  vim.cmd.cd(dir)
  t.edit(sample("notes.txt", { "no tests" }))
  t.keys("<leader>tn")
  t.check(p .. "the keys load neotest", loaded("neotest"))
  t.check(p .. ":Neotest exists", command("Neotest"))
  t.check(p .. "with the Pest adapter", pcall(require, "neotest-pest"))
  t.check(
    p .. "<leader>tn outside a test file says there are no tests",
    t.wait(10000, function()
      return said("No tests found")
    end),
    vim.inspect(messages)
  )
  local root = php_project()
  if not root then
    return t.check(p .. "no PHP or Composer here: the Pest run is not checked", true)
  end
  vim.cmd.cd(root)
  local neotest = require("neotest")
  local buf = t.edit(root .. "/tests/Unit/ExampleTest.php")
  local id
  t.check(
    p .. "after a :cd into the project neotest finds the Pest tests",
    t.wait(30000, function()
      id = neotest.state.adapter_ids()[1]
      local tree = id and neotest.state.positions(id, { buffer = buf })
      return tree and #vim.iter(tree:iter()):totable() >= 3
    end, 200),
    vim.inspect(neotest.state.adapter_ids())
  )
  local function counts()
    return neotest.state.status_counts(id, { buffer = buf }) or {}
  end
  vim.api.nvim_win_set_cursor(0, { 4, 4 })
  t.keys("<leader>tn")
  t.check(
    p .. "<leader>tn runs the nearest test",
    t.wait(60000, function()
      local c = counts()
      return c.passed == 1 and c.failed == 0 and c.running == 0
    end, 200),
    vim.inspect(counts())
  )
  -- The output frame and the sidebar below are checked at the drawn 150 x 42.
  local columns, lines = vim.o.columns, vim.o.lines
  vim.o.columns, vim.o.lines = 150, 42
  vim.api.nvim_win_set_cursor(0, { 8, 4 })
  t.keys("<leader>tf")
  t.check(
    p .. "<leader>tf runs this file's tests",
    t.wait(60000, function()
      local c = counts()
      return c.passed == 1 and c.failed == 1 and c.running == 0
    end, 200),
    vim.inspect(counts())
  )
  local tests = require("nimblevim.ui.tests")
  local f
  t.check(
    p .. "the failing test's output shows in the frame",
    t.wait(10000, function()
      f = tests.output_frame()
      return f ~= nil
    end)
  )
  if f then
    t.check(
      p .. "titled Test output, the test's name on the right",
      f.opts.title == "Test output" and f.opts.count == "fails",
      vim.inspect({ f.opts.title, f.opts.count })
    )
    t.check(p .. "with a rounded border", vim.api.nvim_win_get_config(f.win).border[1] == "╭")
    local _, out = tests.output_frame()
    local top
    t.check(
      p .. "Pest's output in the box, from the failure",
      t.wait(5000, function()
        local info = vim.fn.getwininfo(out)[1]
        top = vim.api.nvim_buf_get_lines(info.bufnr, info.topline - 1, info.topline, false)[1]
        local text = table.concat(vim.api.nvim_buf_get_lines(info.bufnr, 0, -1, false), "\n")
        return not vim.api.nvim_win_get_config(out).hide
          and info.height == 10
          and info.width == 72
          and top:find("FAILED", 1, true)
          and text:find("Failed asserting that 1 is identical to 2.", 1, true)
          and text:find("Tests:    1 failed, 1 passed", 1, true)
      end),
      top
    )
    local l = f.layout.outer
    t.check(
      p .. "84 x 16 at row 24, 10 cells from the left",
      l.width == 84 and l.height == 16 and l.col == 10 and l.row == 24,
      vim.inspect(l)
    )
  end
  t.check(p .. "and shows the failing test's output in a popup", output_popup())
  t.check(
    p .. "closing the output closes its frame",
    t.wait(2000, function()
      return tests.output_frame() == nil
    end)
  )
  local signs = vim.fn.sign_getplaced(buf, { group = "neotest-status" })[1].signs
  t.check(p .. "no test marks in the gutter", #signs == 0, vim.inspect(signs))

  -- The sidebar. Rows and columns are 0-based screen cells.
  local function screen(row, from)
    vim.cmd.redraw()
    local out = {}
    for col = (from or 0) + 1, vim.o.columns do
      out[#out + 1] = vim.fn.screenstring(row + 1, col)
    end
    return table.concat(out)
  end
  local function at(row, text, col)
    local s = screen(row)
    local i = s:find(text, 1, true)
    return i ~= nil and vim.fn.strdisplaywidth(s:sub(1, i - 1)) == col, s
  end
  local function blank(row)
    return vim.trim(screen(row, 96)) == "", screen(row, 96)
  end
  vim.api.nvim_win_set_cursor(0, { 8, 4 })
  t.keys("<leader>ts")
  local side = tests.win()
  t.check(
    p .. "space ts opens the test sidebar on the right, 54 wide",
    side and vim.api.nvim_win_get_width(side) == 54 and vim.fn.win_screenpos(side)[2] == 97,
    side and vim.fn.win_screenpos(side)
  )
  if not side then
    vim.o.columns, vim.o.lines = columns, lines
    return reset()
  end
  t.check(p .. "with focus", vim.api.nvim_get_current_win() == side)
  t.check(
    p .. "on the test under the cursor in the file",
    t.wait(5000, function()
      return vim.api.nvim_get_current_line() == "      fails"
    end),
    vim.api.nvim_get_current_line()
  )
  local rows = { "Tests", "▾ tests", "  ▾ Unit", "    ▾ ExampleTest.php", "      adds", "      fails" }
  t.check(
    p .. "the tree of tests, folders and the file open",
    t.wait(5000, function()
      return vim.deep_equal(vim.api.nvim_buf_get_lines(0, 0, -1, false), rows)
    end),
    vim.inspect(vim.api.nvim_buf_get_lines(0, 0, -1, false))
  )
  t.check(p .. "row 1 is blank", blank(1))
  t.check(p .. "the title on row 2, 3 cells in", at(2, "Tests", 99))
  t.check(p .. "the counts at its right, 3 cells from the edge", at(2, "1 passed  1 failed   ", 129))
  t.check(p .. "row 3 is blank", blank(3))
  t.check(p .. "folders from row 4", at(4, "▾ tests", 99))
  t.check(p .. "the file's status at the right", at(6, "▾ ExampleTest.php", 103) and at(6, "failed   ", 141))
  t.check(p .. "each test's status", at(7, "adds", 105) and at(7, "passed   ", 141) and at(8, "failed   ", 141))
  t.check(p .. "a blank row, then the last run", blank(9) and at(10, "Last run", 99))
  t.check(p .. "how many tests and how long", screen(10):match("2 tests in %d+%.%d%ds   $") ~= nil, screen(10))
  local title = t.cell(2, 99)
  t.check(
    p .. "the title bold and bright on the deep background",
    title.char == "T" and title.bold and title.fg == t.hex("NimbleListTitle") and title.bg == t.hex("NimbleList", "bg"),
    vim.inspect(title)
  )
  local sidebar = require("nimblevim.ui.sidebar")
  t.check(
    p .. "the key row while it has focus",
    t.wait(2000, function()
      local s = sidebar.text() or ""
      return sidebar.current() == "tests"
        and s:find("Tests    r run    o output    i go to test    J next failed    w watch    enter expand", 1, true)
        and s:find("? all keys   $")
    end),
    sidebar.text()
  )
  vim.api.nvim_win_set_cursor(side, { 1, 0 })
  t.keys("J")
  t.check(p .. "J goes to the next failed row", vim.api.nvim_win_get_cursor(side)[1] == 4)
  t.keys("J")
  t.check(p .. "and the next", vim.api.nvim_win_get_cursor(side)[1] == 6)
  t.keys("K")
  t.check(p .. "K goes back", vim.api.nvim_win_get_cursor(side)[1] == 4)
  t.keys("J")
  t.keys("o")
  t.check(
    p .. "o shows the row's output in the frame, focus kept",
    t.wait(5000, function()
      local of = tests.output_frame()
      return of ~= nil and of.opts.count == "fails" and vim.api.nvim_get_current_win() == side
    end)
  )
  t.keys("k")
  -- Headless, typed keys do not fire CursorMoved.
  vim.api.nvim_exec_autocmds("CursorMoved", { buffer = vim.api.nvim_win_get_buf(side) })
  t.check(
    p .. "moving to another row closes it",
    t.wait(2000, function()
      return tests.output_frame() == nil
    end)
  )
  vim.api.nvim_win_set_cursor(side, { 4, 0 })
  t.keys("<CR>")
  t.check(p .. "enter on the file row closes it", vim.api.nvim_buf_line_count(0) == 4)
  t.keys("<CR>")
  t.check(p .. "and opens it", vim.api.nvim_buf_line_count(0) == 6)
  vim.api.nvim_win_set_cursor(side, { 6, 0 })
  t.keys("i")
  t.check(
    p .. "i goes to the test in the file",
    vim.api.nvim_get_current_buf() == buf and vim.api.nvim_win_get_cursor(0)[1] == 7,
    vim.inspect(vim.api.nvim_win_get_cursor(0))
  )
  t.keys("<leader>ts")
  t.check(p .. "space ts closes it", tests.win() == nil)
  vim.cmd("Neotest summary")
  t.check(p .. ":Neotest summary opens it too", tests.win() ~= nil)
  t.keys("q")
  t.check(p .. "q closes it", tests.win() == nil)
  vim.o.columns, vim.o.lines = columns, lines
  reset()
end

-- Run before the switch-on, to see the module reach what is already open.
local before = {
  ["tools.php-refactor"] = function()
    local root = php_project()
    if root then
      vim.cmd.cd(root)
      t.edit(root .. "/src/Hello.php")
    end
  end,
  ["tools.markdown-render"] = function()
    t.edit(sample("early.md", { "# Early" }))
  end,
}

local later = {}
for _, id in ipairs(ORDER) do
  if modules.is_on(id) then
    reset()
    checks[id](id .. " (on at start): ")
  else
    later[#later + 1] = id
  end
end
for _, id in ipairs(later) do
  local p = id .. " (switched on live): "
  reset()
  if before[id] then
    before[id]()
  end
  if PLUGIN[id] then
    t.check(p .. PLUGIN[id] .. " is not known to lazy.nvim before", Config.plugins[PLUGIN[id]] == nil)
  end
  vim.cmd("NimbleOn " .. id)
  t.check(p .. ":NimbleOn finishes live", said("Nimble Vim: " .. id .. " is on"), vim.inspect(messages))
  checks[id](p)
end
