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

open("<C-p>", "Find Files")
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
picker():set_prompt("secret")
vim.wait(500)
t.check("file search skips ignored files", #entries() == 0, names("value"))

open("<leader>F", "All Files")
t.check(
  "all files finds ignored files",
  find("secret", function(e)
    return e.value == "ignored/secret.txt"
  end),
  names("value")
)

open("<leader>g", "Live Grep (Args)")
t.check(
  "text search finds a known string",
  find("needle_text_4217", function(e)
    return e.filename and e.filename:find("README.md$") ~= nil and e.lnum == 3
  end),
  names("value")
)

open("<leader>b", "Buffers")
t.check(
  "buffers lists the open file",
  t.wait(3000, function()
    return vim.iter(entries()):any(function(e)
      return e.bufnr == source
    end)
  end)
)

open("<leader>h", "History")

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

open("<leader>s", "LSP Document Symbols")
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
