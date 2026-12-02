local t = require("e2e.helper")

local ok, pending = t.wait_lazy()
t.check("plugins installed", ok, pending)

local base = vim.fn.stdpath("cache") .. "/finder-test"
vim.fn.delete(base, "rf")
local project = base .. "/project"
local function write(path, lines)
  vim.fn.mkdir(vim.fs.dirname(path), "p")
  vim.fn.writefile(lines, path)
end
write(project .. "/src/alpha.c", {
  "int count = 1;",
  "static int helper(void) { return count; }",
  "int greet(void) { return helper(); }",
})
write(project .. "/README.md", { "# Project", "", "needle_text_4217 lives here" })
write(project .. "/.ignore", { "ignored/" })
write(project .. "/ignored/secret.txt", { "hidden away" })
write(project .. "/notes.nimbletest", { "helper", "greet", "count" })
-- A locals query for C, as nvim-treesitter ships, so the treesitter fallback has something to read.
write(base .. "/rtp/queries/c/locals.scm", {
  "(function_definition declarator: (function_declarator declarator: (identifier) @local.definition.function))",
  "(declaration declarator: (init_declarator declarator: (identifier) @local.definition.var))",
})
vim.opt.rtp:prepend(base .. "/rtp")
vim.cmd.cd(vim.fn.fnameescape(project))
-- The drawings' screen, so cells can be checked where they are drawn.
vim.o.columns, vim.o.lines = 150, 42
local pal = require("nimblevim.theme.palette")

local function prompt_buf()
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    local buf = vim.api.nvim_win_get_buf(win)
    if vim.bo[buf].filetype == "TelescopePrompt" then
      return buf
    end
  end
end

local function picker()
  local buf = prompt_buf()
  return buf and require("telescope.actions.state").get_current_picker(buf)
end

local function entries()
  local p, out = picker(), {}
  if p and p.manager then
    for entry in p.manager:iter() do
      out[#out + 1] = entry
    end
  end
  return out
end

local function close()
  local buf = prompt_buf()
  if buf then
    require("telescope.actions").close(buf)
  end
  t.wait(2000, function()
    return prompt_buf() == nil
  end)
end

-- Types keys, then waits for a picker with that title.
local function open(keys, title)
  close()
  t.keys(keys)
  local opened = t.wait(5000, function()
    return picker() and picker().prompt_title == title
  end)
  local p = picker()
  t.check(keys .. " opens " .. title, opened, p and p.prompt_title or "no picker")
  -- A picker opened from a callback queues its startinsert; headless runs it on the next key, so take it now.
  t.keys("<Ignore>")
end

-- The picker's windows in the shared frame (ui/picker.lua).
local function framed()
  local p = picker()
  return p and p.layout and p.layout.nimble
end

-- Line n (1-based) of the frame's own buffer: the header is line 1.
local function frame_line(n)
  local s = framed()
  return s and vim.api.nvim_buf_get_lines(s.frame.buf, n - 1, n, false)[1] or ""
end

local function block_line(n)
  local s = framed()
  return s and s.block_buf and vim.api.nvim_buf_get_lines(s.block_buf, n - 1, n, false)[1] or ""
end

local function find(prompt, pred)
  picker():set_prompt(prompt)
  return t.wait(5000, function()
    return vim.iter(entries()):any(pred)
  end)
end

local function names(field)
  return vim
    .iter(entries())
    :map(function(e)
      return e[field]
    end)
    :totable()
end

local function has(list, name)
  return vim.list_contains(list, name)
end

local source = t.edit(project .. "/src/alpha.c")

open("<C-p>", "Find files")
t.check(
  "file search finds a known file",
  find("alpha", function(e)
    return e.value == "src/alpha.c"
  end),
  names("value")
)
t.check(
  "file search finds dotfiles",
  find(".ignore", function(e)
    return e.value == ".ignore"
  end),
  names("value")
)

-- IconFinder: the frame at cols 12-137, rows 6-35, title and count on the header, the field with
-- the search icon, the list with file-type icons and the selected row on the left, the path with
-- folder and file-type icons over the preview on the right, rule and keys.
local icons = require("nimblevim.ui.icons")
find("alpha", function(e)
  return e.value == "src/alpha.c"
end)
t.wait(3000, function()
  return frame_line(1):find("1 of %d+%s*$") ~= nil
    and block_line(1):find("alpha.c", 1, true) ~= nil
    and #vim.api.nvim_buf_get_extmarks(picker().results_bufnr, require("nimblevim.ui.picker").sel_ns, 0, -1, {}) > 0
end)
t.check("Find files opens in the frame", framed() ~= nil and framed().frame:valid())
local c = t.cell(6, 12)
t.check("the frame's corner is drawn at col 12, row 6", c.char == "┌" and c.fg == pal.border, vim.inspect(c))
local fl = framed().frame.layout
t.check("126 wide, 30 high", fl.outer.width == 126 and fl.outer.height == 30, vim.inspect(fl.outer))
t.check(
  "its border on its fill, joined to the divider and the key row's rule",
  t.border(t.outer(framed().frame.win), pal.border, pal.bg, { { row = fl.rule.row } }, { fl.divider })
)
c = t.cell(fl.rule.row, fl.divider)
t.check("the divider at col 67, ┤ at the rule", fl.divider == 67 and c.char == "┤" and c.fg == pal.rule, vim.inspect(c))
c = t.cell(12, 67)
t.check("a rule colour line down the frame", c.char == "│" and c.fg == pal.rule and c.bg == pal.bg, vim.inspect(c))
c = t.cell(7, 15)
t.check("the title on the header, with no icon", c.char == "F" and c.fg == pal.fg_bright and c.bold, vim.inspect(c))
t.check(
  "the count on the header, 3 cells before the preview",
  t.cell(7, 64).char:match("%d") and t.cell(7, 65).char == " " and t.cell(7, 64).fg == pal.muted,
  frame_line(1)
)
local search = icons.get("ui.search")
c = t.cell(9, 17)
t.check(
  "the field: the muted search icon on the deep background",
  c.char == search.glyph and c.fg == t.hex(search.hl) and c.bg == pal.bg_deep and not c.bold and t.cell(9, 15).bg == pal.bg_deep,
  vim.inspect(c)
)
t.check("the typed text from col 19", t.cell(9, 19).char == "a" and t.cell(9, 64).bg == pal.bg_deep and t.cell(9, 65).bg == pal.bg)
c = t.cell(11, 13)
t.check("the selected row: a leaf bar", c.char == "▎" and c.fg == pal.leaf and c.bg == pal.selection, vim.inspect(c))
local text_icon = icons.file("alpha.c")
c = t.cell(11, 15)
t.check(
  "the file-type icon in its colour, not bold, on the selection",
  c.char == text_icon.glyph and c.fg == t.hex(text_icon.hl) and not c.bold and c.bg == pal.selection,
  vim.inspect(c)
)
c = t.cell(11, 17)
t.check("the match in the name", c.char == "a" and c.fg == pal.number and c.bold, vim.inspect(c))
c = t.cell(11, 22)
t.check("the rest of the name bright and bold", c.char == "." and c.fg == pal.fg_bright and c.bold, vim.inspect(c))
c = t.cell(11, 26)
t.check("the folder after two spaces, bright on the selection", c.char == "s" and c.fg == pal.fg_bright and c.bg == pal.selection, vim.inspect(c))
local list = framed().results
t.check(
  "the list (and its selected row) runs to the divider",
  vim.api.nvim_win_get_position(list)[2] == 13
    and vim.api.nvim_win_get_width(list) == 54
    and t.cell(11, 68).bg == pal.bg
)
local folder = icons.folder()
t.check(
  "the path over the preview, 2 cells in, with a folder and a file-type icon",
  block_line(1) == "  " .. folder.glyph .. " src › " .. text_icon.glyph .. " alpha.c",
  block_line(1)
)
c = t.cell(7, 70)
t.check("the folder icon muted", c.char == folder.glyph and c.fg == t.hex(folder.hl) and c.bg == pal.bg, vim.inspect(c))
c = t.cell(7, 72)
t.check("the path's folders are dimmed", c.char == "s" and c.fg == pal.muted and c.bg == pal.bg, vim.inspect(c))
c = t.cell(7, 78)
t.check("the file-type icon in its colour", c.char == text_icon.glyph and c.fg == t.hex(text_icon.hl), vim.inspect(c))
c = t.cell(7, 80)
t.check("the name plain", c.char == "a" and c.fg == pal.fg, vim.inspect(c))
t.wait(3000, function()
  return t.cell(9, 70).char == "i"
end)
t.check("the code from row 9, col 70", t.cell(9, 70).char == "i" and t.cell(9, 69).char == " ", vim.inspect(t.cell(9, 70)))
t.check(
  "on the editor's background",
  vim.wo[framed().preview].winhighlight:find("Normal:TelescopePreviewNormal", 1, true)
    and t.hex("TelescopePreviewNormal", "bg") == pal.bg
)
c = t.cell(33, 66)
t.check("the rule spans the list pane", c.char == "─" and c.fg == pal.rule and t.cell(33, 13).char == "─", vim.inspect(c))
t.check("the key row", frame_line(28):find("^  enter open    Ctrl%-v split%s+esc close  $") ~= nil, frame_line(28))

picker():set_prompt("secret")
vim.wait(500)
t.check("file search skips ignored files", #entries() == 0, names("value"))
t.wait(2000, function()
  return frame_line(1):find("0 of %d+%s*$") ~= nil
end)
t.check("no match: the count says so", frame_line(1):find("0 of %d+%s*$") ~= nil, frame_line(1))
t.check("and the path and preview go", block_line(1) == "" and vim.api.nvim_win_get_config(framed().preview).hide)

open("<leader>F", "Find all files")
t.check(
  "all files finds ignored files",
  find("secret", function(e)
    return e.value == "ignored/secret.txt"
  end),
  names("value")
)

open("<leader>g", "Search text in files")
t.check(
  "text search finds a known string",
  find("needle_text_4217", function(e)
    return e.filename and e.filename:find("README.md$") ~= nil and e.lnum == 3
  end),
  names("value")
)


-- Grep: the list over the preview, file name, line number and the line with the matches marked.
local grep = framed()
t.check("Search text opens stacked", grep and grep.shape == "stacked")
local row = vim.api.nvim_buf_get_lines(picker().results_bufnr, 0, 1, false)[1]
local md = icons.file("README.md")
t.check(
  "a result row: file-type icon, name, line number, line",
  row:find(md.glyph .. " README.md%s+3  needle_text_4217 lives here") ~= nil,
  row
)
t.wait(2000, function()
  return frame_line(1):find("1 of 1%s*$") ~= nil
end)
t.check("the count on the header", frame_line(1):find("1 of 1%s*$") ~= nil, frame_line(1))
local sel_ns = require("nimblevim.ui.picker").sel_ns
t.wait(3000, function()
  return #vim.api.nvim_buf_get_extmarks(picker().results_bufnr, sel_ns, 0, -1, {}) > 0
end)
c = t.cell(9, 17)
t.check(
  "the file-type icon in its colour on the selected row",
  c.char == md.glyph and c.fg == t.hex(md.hl) and not c.bold and c.bg == pal.selection,
  vim.inspect(c)
)
c = t.cell(9, 19)
t.check("the name after it", c.char == "R" and c.fg == pal.fg_bright and c.bold, vim.inspect(c))
c = t.cell(9, 45)
t.check("the match is marked in the line", c.char == "n" and c.fg == pal.number and c.bold, vim.inspect(c))
c = t.cell(9, 42)
t.check("the line number, bright on the selected row", c.char == "3" and c.fg == pal.fg_bright and c.bold, vim.inspect(c))
c = t.cell(9, 62)
t.check("the line's text bright on the selected row", c.char == "l" and c.fg == pal.fg_bright, vim.inspect(c))
c = t.cell(grep.places.rule, 14)
t.check(
  "a rule between the list and the preview, joined to the border",
  c.char == "├" and t.cell(grep.places.rule, 15).char == "─" and t.cell(grep.places.rule, 135).char == "┤",
  vim.inspect(c)
)
t.check("the path row over the preview", block_line(1) == "  " .. md.glyph .. " README.md", block_line(1))
t.wait(3000, function()
  return vim.api.nvim_win_get_cursor(grep.preview)[1] == 3
end)
local gutter = t.gutter(3, grep.preview)
t.check(
  "the preview: the frame's 2 cells of padding, line numbers in 4 cells, 3 blank",
  gutter.text == "     3   ",
  gutter.text
)
t.check("the frame's keys", frame_line(32):find("Ctrl%-q to the quickfix list    Ctrl%-k quote, to add search flags") ~= nil, frame_line(32))

picker():set_prompt("no_such_text_9071")
t.wait(5000, function()
  return frame_line(1):find("0 of 0%s*$") ~= nil
end)
t.check("nothing found: 0 of 0", frame_line(1):find("0 of 0%s*$") ~= nil, frame_line(1))
local empty = vim.api.nvim_buf_get_extmarks(picker().results_bufnr, require("nimblevim.ui.picker").ns, 0, -1, { details = true })
local said = empty[1] and empty[1][4]
local none = icons.get("mark.none")
t.check(
  "the list says so, after the muted none icon",
  said
    and said.virt_text[1][1] == "  "
    and vim.deep_equal(said.virt_text[2], { none.glyph .. " ", none.hl })
    and said.virt_text[3][1] == "No matches",
  vim.inspect(said)
)
t.check("the hint under the words", said and said.virt_lines and said.virt_lines[1][1][1] == "    ", vim.inspect(said))
t.check(
  "with the hint to search ignored files",
  said and said.virt_lines and said.virt_lines[1][2][1] == "Ctrl-k" and said.virt_lines[1][3][1]:find("--no-ignore", 1, true),
  vim.inspect(said and said.virt_lines)
)
t.check("and an empty preview", vim.api.nvim_win_get_config(grep.preview).hide and block_line(1) == "")

open("<leader>b", "Open buffers")
t.check(
  "buffers lists the open file",
  t.wait(3000, function()
    return vim.iter(entries()):any(function(e)
      return e.bufnr == source
    end)
  end)
)

open("<leader>h", "Recent files")

t.check("no server on the C buffer", #vim.lsp.get_clients({ bufnr = source }) == 0)
open("<leader>s", "Symbols")
t.wait(3000, function()
  return #entries() >= 3
end)
local symbols = names("text")
t.check("symbols without a server come from treesitter", has(symbols, "count") and has(symbols, "greet"), symbols)

open(",f", "Functions")
t.wait(3000, function()
  return #entries() >= 2
end)
local fns = names("text")
t.check("functions without a server: functions only", #fns == 2 and has(fns, "helper") and has(fns, "greet"), fns)
close()

-- A language server in this process, giving document symbols for a file type no real server takes.
local function range(line)
  return { start = { line = line, character = 0 }, ["end"] = { line = line, character = 4 } }
end
local SYMBOLS = {
  {
    name = "Greeter",
    kind = 5,
    range = range(0),
    selectionRange = range(0),
    children = { { name = "greet", kind = 6, range = range(1), selectionRange = range(1) } },
  },
  { name = "helper", kind = 12, range = range(0), selectionRange = range(0) },
  { name = "count", kind = 13, range = range(2), selectionRange = range(2) },
}
local function fake_server(dispatchers)
  local closing, id = false, 0
  return {
    request = function(method, _, callback)
      id = id + 1
      local result = ({
        initialize = { capabilities = { documentSymbolProvider = true } },
        ["textDocument/documentSymbol"] = SYMBOLS,
      })[method]
      vim.schedule(function()
        callback(nil, result)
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

local notes = t.edit(project .. "/notes.nimbletest")
vim.bo[notes].filetype = "nimbletest"
vim.lsp.start({ name = "nimble-fake", cmd = fake_server, root_dir = project }, { bufnr = notes })
t.check(
  "fake server attached",
  t.wait(5000, function()
    return #vim.lsp.get_clients({ bufnr = notes, method = "textDocument/documentSymbol" }) > 0
  end)
)

open("<leader>s", "Symbols")
t.wait(3000, function()
  return #entries() >= 4
end)
local lsp_symbols = names("symbol_name")
t.check("symbols with a server come from it", #lsp_symbols == 4 and has(lsp_symbols, "count"), lsp_symbols)

open(",f", "Functions")
t.wait(3000, function()
  return #entries() >= 2
end)
local lsp_fns = names("symbol_name")
t.check(
  "functions with a server: functions and methods only",
  #lsp_fns == 2 and has(lsp_fns, "helper") and has(lsp_fns, "greet"),
  lsp_fns
)
close()

local leader_s = vim.keycode("<leader>s")
local longer = {}
for _, map in ipairs(vim.list_extend(vim.api.nvim_get_keymap("n"), vim.api.nvim_buf_get_keymap(0, "n"))) do
  local lhs = vim.keycode(map.lhs)
  if #lhs > #leader_s and vim.startswith(lhs, leader_s) then
    longer[#longer + 1] = map.lhs
  end
end
t.check("<leader>s fires at once: no longer key starts with it", #longer == 0, table.concat(longer, ", "))
