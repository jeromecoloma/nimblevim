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

-- A list's terminal cursor: hidden while it has focus (ui/sidebar.lua's entry), shown elsewhere.
local function no_cursor()
  return vim.endswith(vim.o.guicursor, ",n-v:block-NimbleCursorHidden")
    and vim.api.nvim_get_hl(0, { name = "NimbleCursorHidden" }).blend == 100
end
local function cursor_shown()
  return vim.o.guicursor:find("NimbleCursorHidden", 1, true) == nil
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
  if win then
    local sbuf = vim.api.nvim_win_get_buf(win)
    local pal = require("nimblevim.theme.palette")
    t.check(
      p .. "the status window gets the list look",
      t.wait(5000, function()
        return vim.wo[win].winbar == " " and vim.wo[win].statuscolumn:find("plugin_list", 1, true) ~= nil
      end),
      vim.wo[win].winbar
    )
    local top = math.huge
    for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
      if vim.api.nvim_win_get_config(w).relative == "" then
        top = math.min(top, vim.api.nvim_win_get_position(w)[1])
      end
    end
    t.check(
      p .. "on top, full width, 12 rows high",
      vim.api.nvim_win_get_position(win)[1] == top
        and vim.api.nvim_win_get_width(win) == vim.o.columns
        and vim.api.nvim_win_get_height(win) == 12
        and vim.wo[win].winfixheight,
      vim.inspect({
        vim.api.nvim_win_get_position(win),
        vim.api.nvim_win_get_width(win),
        vim.api.nvim_win_get_height(win),
      })
    )
    t.check(p .. "not a listed buffer", not vim.bo[sbuf].buflisted)
    local lines = vim.api.nvim_buf_get_lines(sbuf, 0, -1, false)
    local heading, entry
    for i, line in ipairs(lines) do
      heading = heading or (line:match("^Unstaged %(%d+%)$") and i)
      entry = entry or (line:match("^M sample%.txt$") and i)
    end
    t.check(p .. "the cursor starts on the first file", entry and vim.api.nvim_win_get_cursor(win)[1] == entry)
    local marks = vim.api.nvim_buf_get_extmarks(sbuf, require("nimblevim.ui.plugin_list").ns, 0, -1, { details = true })
    local function has(row, pred)
      return vim.iter(marks):any(function(m)
        return m[2] == row and pred(m[4], m[3])
      end)
    end
    local function chunks(d, key)
      return table.concat(vim.tbl_map(function(c)
        return c[1]
      end, d[key] or {}))
    end
    local icons = require("nimblevim.ui.icons")
    local function icon(name)
      return icons.chunk(name)[1]
    end
    t.check(
      p .. "the first line shows the title after its muted icon, and the repo's folder",
      has(0, function(d)
        return d.virt_text_pos == "inline"
          and vim.deep_equal(
            d.virt_text,
            { { icon("git.branch"), "NimbleIconMuted" }, { "Git status", "NimbleListTitle" } }
          )
      end) and has(0, function(d)
        return d.virt_text_pos == "right_align" and chunks(d, "virt_text") == "repo   "
      end) and has(0, function(d)
        return d.conceal == "" and d.end_col == #lines[1]
      end),
      vim.inspect(marks)
    )
    t.check(
      p .. "and its header under it as a label column after a blank row, the label bright after its icon",
      has(0, function(d)
        local v = d.virt_lines or {}
        return #v == 2
          and chunks(v, 1) == ""
          and table.concat(vim.tbl_map(function(c)
              return c[1]
            end, v[2]))
              :match("^" .. vim.pesc(icon("git.branch")) .. "Head  %S")
            ~= nil
          and vim.deep_equal(v[2][1], { icon("git.branch"), "NimbleIconMuted" })
          and v[2][2][2] == "NimbleListTitle"
      end),
      vim.inspect(marks)
    )
    local help
    for i, line in ipairs(lines) do
      help = help or (line:match("^Help:") and i)
    end
    t.check(
      p .. "the Help label bright after its icon",
      help and has(help - 1, function(d)
        return d.virt_text_pos == "inline" and vim.deep_equal(d.virt_text, { { icon("ui.help"), "NimbleIconMuted" } })
      end) and has(help - 1, function(d)
        return d.hl_group == "NimbleListTitle" and d.end_col == 4
      end),
      vim.inspect(marks)
    )
    t.check(
      p .. "a section's muted icon and its count at the right edge",
      heading and has(heading - 1, function(d)
        return d.virt_text_pos == "inline"
          and vim.deep_equal(d.virt_text, { { icon("git.modified"), "NimbleIconMuted" } })
      end) and has(heading - 1, function(d)
        return d.virt_text_pos == "right_align" and chunks(d, "virt_text") == "1   "
      end) and has(heading - 1, function(d)
        return d.conceal == "" and d.end_col == #lines[heading]
      end),
      vim.inspect(marks)
    )
    t.check(
      p .. "a file's git state is its icon, no letter, then its file type's icon",
      entry and has(entry - 1, function(d, col)
        return col == 2
          and d.virt_text_pos == "inline"
          and vim.deep_equal(d.virt_text, { { icon("git.modified"), "NimbleIconAmber" }, icons.chunk("file.text") })
      end) and has(entry - 1, function(d, col)
        return col == 0 and d.conceal == "" and d.end_col == 2
      end),
      vim.inspect(marks)
    )
    t.check(p .. "headings are bright and bold", t.hex("fugitiveUnstagedHeading") == pal.fg_bright)
    t.check(p .. "status letters are in the change colour", t.hex("fugitiveUnstagedModifier") == pal.number)
    local sidebar = require("nimblevim.ui.sidebar")
    vim.api.nvim_set_current_win(win)
    t.check(
      p .. "the key row shows while it has focus",
      t.wait(2000, function()
        return sidebar.current() == "git-status"
      end)
    )
    local keyrow = sidebar.text() or ""
    -- At 80 columns the row drops its last keys first; the real editor shows them all at 150.
    for _, want in ipairs({ "Git status", "s stage", "u unstage", "= show changes inline", "g? all keys" }) do
      t.check(p .. "the key row has " .. want, keyrow:find(want, 1, true) ~= nil, keyrow)
    end
    t.check(p .. "no terminal cursor on the list", no_cursor(), vim.o.guicursor)
    vim.cmd.wincmd("p")
    t.check(p .. "the cursor shows again as focus leaves", t.wait(2000, cursor_shown), vim.o.guicursor)
  end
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
  if files then
    vim.api.nvim_set_current_win(files)
    t.check(p .. "no terminal cursor on the file panel", t.wait(2000, no_cursor), vim.o.guicursor)
  end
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
    winhl:find("DiffAdd:NimbleDiffRemovedLine", 1, true) ~= nil,
    winhl
  )
  local bg = vim.api.nvim_get_hl(0, { name = "NimbleDiffRemovedLine", link = false }).bg
  local tint = require("nimblevim.theme.palette").diff_delete
  t.check(p .. "on the deleted line's background", bg and ("#%06x"):format(bg) == tint:lower(), bg and ("#%06x"):format(bg))
  vim.cmd("DiffviewClose")
  vim.fn.writefile(before, file)
  vim.cmd.checktime()
  t.check(p .. ":DiffviewClose closes it", #vim.api.nvim_list_tabpages() == 1)
  t.check(p .. "the cursor shows again", t.wait(2000, cursor_shown), vim.o.guicursor)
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
  local other = vim.fn.bufadd(sample("other.txt", { "one", "two", "three" }))
  vim.fn.bufload(other)
  local ns = vim.api.nvim_create_namespace("nimble-e2e")
  vim.diagnostic.set(ns, buf, {
    { lnum = 1, col = 0, message = "nimble sample problem", severity = vim.diagnostic.severity.ERROR },
  })
  vim.diagnostic.set(ns, other, {
    { lnum = 2, col = 4, message = "nimble sample warning", severity = vim.diagnostic.severity.WARN },
  })
  local deps = Config.plugins["trouble.nvim"] and Config.plugins["trouble.nvim"].dependencies or {}
  t.check(p .. "trouble does not bring nvim-web-devicons", not vim.list_contains(deps, "nvim-web-devicons"), deps)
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
  t.check(
    p .. "at the bottom, full width, 12 rows high",
    win
      and vim.api.nvim_win_get_height(win) == 12
      and vim.api.nvim_win_get_width(win) == vim.o.columns
      and vim.api.nvim_win_get_position(win)[1] + 12 >= vim.o.lines - vim.o.cmdheight - 1,
    win and vim.inspect({ vim.api.nvim_win_get_position(win), vim.api.nvim_win_get_height(win) })
  )
  local list = win and vim.api.nvim_win_get_buf(win)
  if win then
    local pal = require("nimblevim.theme.palette")
    local icons = require("nimblevim.ui.icons")
    local file_icon, err_icon, warn_icon = icons.file("diag.txt"), icons.diagnostic(1), icons.diagnostic(2)
    local lines
    t.check(
      p .. "a file row with its type icon and folder, then the severity icon and word and the message",
      t.wait(5000, function()
        lines = vim.api.nvim_buf_get_lines(list, 0, -1, false)
        return lines[1] == ""
          and vim.startswith(lines[2], file_icon.glyph .. " diag.txt  ")
          and lines[3] == "  " .. err_icon.glyph .. " error     nimble sample problem"
          and vim.startswith(lines[4], file_icon.glyph .. " other.txt  ")
          and lines[5] == "  " .. warn_icon.glyph .. " warning   nimble sample warning"
      end),
      vim.inspect(lines)
    )
    local guides = vim.tbl_filter(function(c)
      return c >= 0x2500 and c < 0x2600
    end, vim.fn.str2list(text(list)))
    t.check(p .. "no tree guides", #guides == 0, vim.inspect(guides))
    local bar
    t.check(
      p .. "the title row has its icon, the counts and the scope",
      t.wait(5000, function()
        bar = t.winbar(win).text
        return bar:match("^   " .. icons.get("diagnostic.diagnostics").glyph .. " Diagnostics +1 error  1 warning  all files   $")
          and vim.api.nvim_strwidth(bar) == vim.o.columns
      end),
      bar
    )
    t.check(p .. "the title icon is muted", t.winbar(win).at(3) == "NimbleIconMuted", t.winbar(win).at(3))
    local marks = vim.api.nvim_buf_get_extmarks(list, require("nimblevim.ui.plugin_list").ns, 0, -1, { details = true })
    local function right(row)
      for _, m in ipairs(marks) do
        if m[2] == row and m[4].virt_text_pos == "right_align" then
          return table.concat(vim.tbl_map(function(c)
            return c[1]
          end, m[4].virt_text))
        end
      end
    end
    t.check(p .. "line:col at the right edge", right(2) == "2:1   " and right(4) == "3:5   ", vim.inspect(marks))
    t.check(p .. "each file's count at the right edge", right(1) == "1   " and right(3) == "1   ", vim.inspect(marks))
    t.check(
      p .. "a blank row between files",
      vim.iter(marks):any(function(m)
        return m[2] == 2 and m[4].virt_lines ~= nil
      end),
      vim.inspect(marks)
    )
    local icon = t.text_cell(win, 2, 0)
    t.check(
      p .. "the file's type icon in its colour",
      icon.char == file_icon.glyph and icon.fg == t.hex(file_icon.hl),
      vim.inspect(icon)
    )
    local name = t.text_cell(win, 2, 2)
    t.check(p .. "the file name is bright and bold", name.fg == pal.fg_bright and name.bold, vim.inspect(name))
    icon = t.text_cell(win, 3, 2)
    t.check(p .. "the error icon", icon.char == err_icon.glyph and icon.fg == t.hex(err_icon.hl), vim.inspect(icon))
    local severity = t.text_cell(win, 3, 4)
    t.check(p .. "error in the error colour", severity.fg == pal.error, vim.inspect(severity))
    icon = t.text_cell(win, 5, 2)
    t.check(p .. "the warning icon", icon.char == warn_icon.glyph and icon.fg == t.hex(warn_icon.hl), vim.inspect(icon))
    t.check(p .. "warning in the warning colour", t.text_cell(win, 5, 4).fg == pal.number)
    local sidebar = require("nimblevim.ui.sidebar")
    vim.api.nvim_set_current_win(win)
    t.check(
      p .. "the key row shows while it has focus",
      t.wait(2000, function()
        return sidebar.current() == "diagnostics"
      end)
    )
    local keyrow = sidebar.text() or ""
    -- At 80 columns the row drops its last keys first; the real editor shows them all at 150.
    for _, want in ipairs({ "Diagnostics", "enter jump", "Ctrl-x jump in a split", "? all keys" }) do
      t.check(p .. "the key row has " .. want, keyrow:find(want, 1, true) ~= nil, keyrow)
    end
    t.keys("m")
    t.check(
      p .. "m shows this file only, the title says so and the blank row stays",
      t.wait(5000, function()
        lines = vim.api.nvim_buf_get_lines(list, 0, -1, false)
        bar = t.winbar(win).text
        return bar:find("1 error  this file", 1, true)
          and lines[1] == ""
          and vim.startswith(lines[2], file_icon.glyph .. " diag.txt")
          and #lines == 3
      end),
      vim.inspect({ bar, lines })
    )
    t.keys("m")
    t.check(
      p .. "m again shows all files",
      t.wait(5000, function()
        lines = vim.api.nvim_buf_get_lines(list, 0, -1, false)
        return t.winbar(win).text:find("all files", 1, true) and lines[1] == "" and #lines == 5
      end),
      vim.inspect(lines)
    )
  end
  for lhs, desc in pairs({ j = "next", k = "prev", ["<Tab>"] = "jump", m = "this file or all files" }) do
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
  if win then
    vim.api.nvim_set_current_win(win)
    t.check(p .. "no terminal cursor on the list", t.wait(2000, no_cursor), vim.o.guicursor)
  end
  vim.cmd("Trouble diagnostics close")
  t.check(
    p .. "and closes",
    t.wait(5000, function()
      return window("trouble") == nil
    end)
  )
  t.check(p .. "the cursor shows again", t.wait(2000, cursor_shown), vim.o.guicursor)
  -- The preview of an item the file already shows keeps the file where it is: trouble centres
  -- it (zz) in a float over the file.
  local lines_before = vim.o.lines
  vim.o.lines = 42
  local long = {}
  for i = 1, 200 do
    long[i] = ("line %d"):format(i)
  end
  local lbuf = t.edit(sample("long.txt", long))
  local main = vim.api.nvim_get_current_win()
  vim.diagnostic.set(ns, lbuf, { { lnum = 49, col = 0, message = "nimble long problem", severity = 1 } })
  vim.cmd("Trouble diagnostics open")
  win = nil
  t.wait(10000, function()
    win = window("trouble")
    return win and text(vim.api.nvim_win_get_buf(win)):find("nimble long problem", 1, true)
  end)
  vim.api.nvim_win_set_cursor(main, { 48, 0 })
  vim.api.nvim_win_call(main, function()
    vim.fn.winrestview({ topline = 40 })
  end)
  vim.cmd("redraw")
  local top = vim.api.nvim_win_call(main, vim.fn.winsaveview).topline
  local shown
  if win then
    vim.api.nvim_set_current_win(win)
    local row = vim.fn.match(vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(win), 0, -1, false), "nimble long")
    vim.api.nvim_win_set_cursor(win, { row + 1, 0 })
    vim.api.nvim_exec_autocmds("CursorMoved", { buffer = vim.api.nvim_win_get_buf(win) })
    t.wait(3000, function()
      for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
        if vim.w[w].trouble_preview and vim.api.nvim_win_get_buf(w) == lbuf then
          shown = vim.api.nvim_win_call(w, vim.fn.winsaveview).topline
          return shown == 40
        end
      end
    end)
  end
  t.check(p .. "the preview keeps the file where it is", top == 40 and shown == top, { top, shown })
  vim.cmd("Trouble diagnostics close")
  vim.o.lines = lines_before
  vim.diagnostic.reset(ns)
  reset()
end

checks["tools.markdown-render"] = function(p)
  local early = vim.fn.bufnr(vim.fs.joinpath(dir, "early.md"))
  t.check(p .. "the markdown parsers are installed", parser("markdown") and parser("markdown_inline"))
  local buf = t.edit(sample("notes.md", {
    "# Title",
    "",
    "Some text.",
    "",
    "```lua",
    "local x = 1",
    "```",
    "",
    "| Tea    | Price |",
    "| ------ | ----- |",
    "| Sencha | £4.50 |",
    "",
    "- [ ] tea",
    "- [x] cake",
    "- scone",
    "",
    "> quoted",
    "",
    "See [docs](https://example.com).",
  }))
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
  -- As drawn: the heading marker as its level's icon in the level's colour with no background, the
  -- code block's language after its file-type icon on the fence row, the table's lines between its
  -- rows and its numbers in the number colour, checkboxes, bullets, the quote mark and the link
  -- icon from ui/icons.lua.
  vim.api.nvim_win_set_cursor(0, { 3, 0 })
  -- CursorMoved does not come by itself in a headless test.
  vim.api.nvim_exec_autocmds("CursorMoved", { buffer = buf })
  local marks = {}
  -- The cursor's line shows its source: away from the heading, its marks come back a moment later.
  t.wait(5000, function()
    marks = vim.api.nvim_buf_get_extmarks(buf, ns, 0, 0, { details = true })
    return #marks > 0
  end)
  marks = vim.api.nvim_buf_get_extmarks(buf, ns, 0, -1, { details = true })
  local function find(pred)
    return vim.iter(marks):find(function(m)
      return pred(m[2], m[3], m[4])
    end)
  end
  local function has(chunk, group)
    local hl = chunk and chunk[2]
    return hl == group or (type(hl) == "table" and vim.tbl_contains(hl, group))
  end
  local function text(chunks)
    return table.concat(vim.tbl_map(function(c)
      return c[1]
    end, chunks or {}))
  end
  local icons = require("nimblevim.ui.icons")
  local function icon_at(row, name)
    local role = icons.get(name)
    return find(function(r, _, d)
      return r == row
        and d.virt_text
        and vim.startswith(text(d.virt_text), role.glyph)
        and has(d.virt_text[1], role.hl)
    end)
  end
  t.check(
    p .. "the heading's marker is its level's icon in its colour",
    icon_at(0, "markdown.heading_1"),
    vim.inspect(marks)
  )
  t.check(
    p .. "and has no background",
    not find(function(_, _, d)
      return (d.hl_group or ""):find("^RenderMarkdownH%dBg$")
    end)
  )
  t.check(
    p .. "the code block names its language, muted, after its file-type icon",
    find(function(row, _, d)
      local chunks = d.virt_text or {}
      return row == 4
        and text(chunks) == icons.filetype("lua").glyph .. " lua"
        and has(chunks[1], icons.filetype("lua").hl)
        and has(chunks[2], "RenderMarkdownCodeInfo")
    end)
  )
  t.check(p .. "an open task is the open checkbox", icon_at(12, "mark.off"))
  t.check(p .. "a done task is the done checkbox", icon_at(13, "mark.on"))
  t.check(p .. "a list item has the bullet", icon_at(14, "markdown.bullet"))
  t.check(p .. "a quote has the quote mark", icon_at(16, "markdown.quote"))
  t.check(p .. "a link has the link icon", icon_at(18, "markdown.link"))
  t.check(
    p .. "the table's top line is a row of its own",
    find(function(row, _, d)
      return row == 8 and d.virt_lines_above and text(d.virt_lines[1]):find("^┌")
    end)
  )
  t.check(
    p .. "the table's lines in the frame line colour, head and body",
    t.hex("RenderMarkdownTableHead") == t.hex("NimbleFrameBorder")
      and t.hex("RenderMarkdownTableRow") == t.hex("NimbleFrameBorder"),
    vim.inspect({ t.hex("RenderMarkdownTableHead"), t.hex("RenderMarkdownTableRow") })
  )
  t.check(
    p .. "a price in a cell is a number",
    find(function(row, col, d)
      return row == 10 and d.hl_group == "Number" and col == 11 and d.end_col == 11 + #"£4.50"
    end)
  )
  -- With colour previews on, a code block is as wide as its text with the swatch before each
  -- colour value: "  --paper: #fbf8f1;" is 19 cells, the swatch 2 and the right padding 1.
  vim.cmd("NimbleOn ui.colorizer")
  local css = t.edit(sample("colours.md", { "# Colours", "", "```css", ":root {", "  --paper: #fbf8f1;", "}", "```" }))
  local edge
  t.wait(10000, function()
    for _, m in ipairs(vim.api.nvim_buf_get_extmarks(css, ns, { 4, 0 }, { 4, -1 }, { details = true })) do
      edge = m[4].virt_text_win_col or edge
    end
    return edge
  end)
  t.check(p .. "a code block counts the colour swatches in its width", edge == 22, edge)
  -- The current line band runs across a code block's row, over the block and past its edge.
  local function bg(lnum, at)
    vim.cmd.redraw({ bang = true })
    local pos = vim.fn.screenpos(0, lnum, 1)
    local cell = vim.api.nvim__inspect_cell(1, pos.row - 1, pos.col - 1 + at)
    return cell[2].background and ("#%06x"):format(cell[2].background)
  end
  vim.api.nvim_win_set_cursor(0, { 5, 0 })
  local palette = require("nimblevim.theme.palette")
  local band = { bg(5, 2), bg(5, 20), bg(5, 30) }
  t.check(
    p .. "the band runs across a code block's current row",
    vim.iter(band):all(function(c)
      return c == palette.band
    end),
    vim.inspect(band)
  )
  local block = { bg(4, 10), bg(4, 30) }
  t.check(
    p .. "the block's other rows keep its background, the editor colour past its edge",
    block[1] ~= palette.band and block[2] ~= palette.band and block[1] ~= block[2],
    vim.inspect(block)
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
  -- phpactor asks for text through input(), which a headless test cannot answer: right after
  -- phpactor's input functions load, it is replaced by one that notes what was asked.
  vim.g.nimble_asked = vim.NIL
  vim.api.nvim_create_autocmd("SourcePost", {
    pattern = "*/autoload/phpactor/input.vim",
    callback = function()
      vim.cmd([[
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
  local code = vim.api.nvim_get_current_win()
  vim.api.nvim_win_set_cursor(0, { 5, 6 })
  t.keys("<leader>pm")
  t.check(p .. (early and "<leader>pm loads phpactor" or "phpactor is loaded"), loaded("phpactor"))
  -- phpactor's menu is a list with one choice per row, each with its letter, inside the screen.
  local function menu()
    local win = vim.api.nvim_get_current_win()
    if vim.bo.filetype == "nimblepick" then
      return win, vim.api.nvim_buf_get_lines(0, 0, -1, false)
    end
  end
  local mwin, mlines = menu()
  t.check(p .. "<leader>pm opens the refactor menu in a list", mwin ~= nil, vim.inspect(messages))
  if mwin then
    t.check(p .. "titled with phpactor's question", mlines[1]:find('Class "Hello"', 1, true) ~= nil, mlines[1])
    local rows, letter = {}, {}
    for _, line in ipairs(mlines) do
      local key, name = line:match("^  (%S) +(%l[%l ]*%l)$")
      if key then
        rows[#rows + 1], letter[name] = name, key
      end
    end
    t.check(p .. "one choice per row, each with a letter", #rows > 3, vim.inspect(mlines))
    t.check(p .. "import on p, as the README says", letter["import"] == "p", vim.inspect(letter))
    local r = t.outer(mwin)
    t.check(
      p .. "the list fits inside the screen",
      r.col >= 0 and r.col + r.width <= vim.o.columns and r.row + r.height <= vim.o.lines,
      vim.inspect(r)
    )
    -- The letter goes to phpactor's handler for the question; here one that notes it.
    vim.cmd([[
      function! NimbleTestChose(name)
        let g:nimble_chose = a:name
      endfunction
      let g:NimblePhpactorChoice = function('NimbleTestChose')
    ]])
    t.keys("p")
    t.check(p .. "a letter picks its choice", vim.g.nimble_chose == "import", vim.inspect(vim.g.nimble_chose))
    t.check(p .. "back in the file", vim.api.nvim_get_current_win() == code)
  end
  vim.g.nimble_chose = nil
  t.keys("<leader>pm")
  t.check(p .. "<leader>pm again opens it again", menu() ~= nil)
  t.keys("<Esc>")
  t.check(
    p .. "Esc cancels",
    vim.api.nvim_get_current_win() == code and menu() == nil and vim.g.nimble_chose == nil,
    vim.inspect({ vim.api.nvim_get_current_win(), code, vim.bo.filetype, vim.g.nimble_chose })
  )
  vim.g.nimble_asked = vim.NIL
  t.keys("<leader>pn")
  local asked, chooser = vim.g.nimble_asked, menu()
  t.check(
    p .. "<leader>pn starts a new class (phpactor asks its first question)",
    chooser ~= nil or type(asked) == "table" and type(asked.label) == "string" and asked.label ~= "",
    vim.inspect(asked) .. " " .. vim.inspect(messages)
  )
  if chooser then
    t.keys("<Esc>")
  end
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
    local shared = require("nimblevim.ui.frame").border
    t.check(p .. "with the frame's border", vim.deep_equal(vim.api.nvim_win_get_config(f.win).border, shared))
    local icon, name = t.cell(25, 13), t.cell(25, 15)
    t.check(
      p .. "the title's muted icon 3 cells in, the title after it",
      icon.char == require("nimblevim.ui.icons").get("ui.test_output").glyph
        and icon.fg == t.hex("NimbleIconMuted")
        and name.char == "T"
        and name.fg == t.hex("NimbleFrameTitle"),
      vim.inspect({ icon, name })
    )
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
          and info.width == 74
          and top:find("FAILED", 1, true)
          and text:find("Failed asserting that 1 is identical to 2.", 1, true)
          and text:find("Tests:    1 failed, 1 passed", 1, true)
      end),
      top
    )
    local fail = require("nimblevim.ui.icons").get("diagnostic.error")
    t.check(
      p .. "Pest's FAILED badge is the fail icon and FAILED, the test two cells on",
      top and vim.startswith(top, fail.glyph .. " FAILED  Tests\\"),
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
  t.check(p .. "no neotest marks in the gutter", #signs == 0, vim.inspect(signs))
  local icons = require("nimblevim.ui.icons")
  local pass, fail = icons.get("diagnostic.ok"), icons.get("diagnostic.error")
  local function mark(lnum)
    local g = t.gutter(lnum)
    return g.text, g.at(0)
  end
  t.check(
    p .. "pass and fail icons on each test's first line, in the gutter's first cell",
    t.wait(5000, function()
      local a, ah = mark(3)
      local b, bh = mark(7)
      return a:sub(1, #pass.glyph) == pass.glyph
        -- off the band, on the gutter's shade (ui/gutter.lua)
        and ah == require("nimblevim.ui.gutter").hl(pass.hl)
        and b:sub(1, #fail.glyph) == fail.glyph
        and bh == require("nimblevim.ui.gutter").hl(fail.hl)
        and vim.fn.strdisplaywidth(a) == 10
        and not mark(4):find(pass.glyph, 1, true)
    end),
    vim.inspect({ mark(3), mark(7) })
  )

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
    return vim.trim(screen(row, 95)) == "", screen(row, 95)
  end
  local function left_of(w)
    return vim.api.nvim_win_call(w, function()
      return vim.fn.win_getid(vim.fn.winnr("h"))
    end)
  end
  vim.api.nvim_win_set_cursor(0, { 8, 4 })
  t.keys("<leader>ts")
  local side = tests.win()
  t.check(
    p .. "space ts opens the test sidebar on the right, 55 wide",
    side and vim.api.nvim_win_get_width(side) == 55 and vim.fn.win_screenpos(side)[2] == 96,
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
      return vim.api.nvim_get_current_line():find("fails$") ~= nil
    end),
    vim.api.nvim_get_current_line()
  )
  local function g(name)
    return icons.get(name).glyph .. " "
  end
  local open, folder = g("chevron.open"), g("folder.open")
  local rows = {
    g("ui.test") .. "Tests",
    open .. folder .. "tests",
    "  " .. open .. folder .. "Unit",
    "    " .. open .. g("file.php") .. "ExampleTest.php",
    "        " .. g("diagnostic.ok") .. "adds",
    "        " .. g("diagnostic.error") .. "fails",
  }
  t.check(
    p .. "the tree of tests, folders and the file open",
    t.wait(5000, function()
      return vim.deep_equal(vim.api.nvim_buf_get_lines(0, 0, -1, false), rows)
    end),
    vim.inspect(vim.api.nvim_buf_get_lines(0, 0, -1, false))
  )
  t.check(p .. "row 1 is blank", blank(1))
  t.check(p .. "the title on row 2, its icon 3 cells in", at(2, g("ui.test") .. "Tests", 98))
  t.check(p .. "the counts at its right, 3 cells from the edge", at(2, "1 passed  1 failed   ", 129))
  t.check(p .. "row 3 is blank", blank(3))
  t.check(p .. "folders from row 4", at(4, rows[2], 98))
  t.check(p .. "the file's status at the right", at(6, vim.trim(rows[4]), 102) and at(6, "failed   ", 141))
  t.check(
    p .. "each test's icon and status",
    at(7, vim.trim(rows[5]), 106) and at(7, "passed   ", 141) and at(8, "failed   ", 141)
  )
  t.check(p .. "a blank row, then the last run", blank(9) and at(10, g("ui.recent") .. "Last run", 98))
  t.check(p .. "how many tests and how long", screen(10):match("2 tests in %d+%.%d%ds   $") ~= nil, screen(10))
  local title = t.cell(2, 100)
  t.check(
    p .. "the title bold and bright on the deep background",
    title.char == "T" and title.bold and title.fg == t.hex("NimbleListTitle") and title.bg == t.hex("NimbleList", "bg"),
    vim.inspect(title)
  )
  -- Buffer cells: line, and cell from the text's start (3 cells in).
  local cells = {
    { 1, 0, "NimbleIconMuted", "the title's icon" },
    { 2, 0, "NimbleIconMuted", "a chevron" },
    { 2, 2, "NimbleIconBright", "an open folder" },
    { 2, 4, "NeotestDir", "a folder's name" },
    { 4, 6, "NimbleIconPurple", "the php file's icon" },
    { 4, 8, "NimbleList", "the file's name" },
    { 5, 8, "NimbleIconLeaf", "a passed test's icon" },
    { 6, 8, "NimbleIconRed", "a failed test's icon" },
  }
  for _, c in ipairs(cells) do
    local cell = t.text_cell(side, c[1], c[2])
    t.check(p .. c[4] .. " in its colour", cell.fg == t.hex(c[3]), vim.inspect(cell))
  end
  local last
  for _, m in ipairs(vim.api.nvim_buf_get_extmarks(vim.api.nvim_win_get_buf(side), -1, 0, -1, { details = true })) do
    local l = m[4].virt_lines
    last = l and l[2] or last
  end
  t.check(
    p .. "the last run's muted icon and bright title",
    last and last[1][1] == g("ui.recent") and last[1][2] == "NimbleIconMuted" and last[2][2] == "NimbleListTitle",
    vim.inspect(last)
  )
  t.check(
    p .. "drawn 55 wide on its background, the separator beside it in the editor colour",
    t.cell(2, 95).bg == t.hex("NimbleList", "bg")
      and t.wait(2000, function()
        return vim.wo[left_of(side)].winhighlight:find("WinSeparator:NimbleOpenEdge", 1, true) ~= nil
      end)
      and t.hex("NimbleOpenEdge", "bg") == require("nimblevim.theme.palette").bg,
    vim.inspect({
      cell = t.cell(2, 95),
      left = vim.wo[left_of(side)].winhighlight,
      edge = t.hex("NimbleOpenEdge", "bg"),
    })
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
  t.keys("o")
  t.check(
    p .. "o again goes into the output, and the Tests key row stays",
    t.wait(2000, function()
      local _, out = tests.output_frame()
      return vim.api.nvim_get_current_win() == out and sidebar.current() == "tests"
    end),
    sidebar.current()
  )
  vim.api.nvim_set_current_win(side)
  t.wait(2000, function()
    return tests.output_frame() == nil
  end)
  t.keys("o")
  t.wait(5000, function()
    return tests.output_frame() ~= nil
  end)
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
