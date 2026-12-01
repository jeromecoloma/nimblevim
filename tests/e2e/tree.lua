local t = require("e2e.helper")

local ok, pending = t.wait_lazy()
t.check("plugins installed", ok, pending)

local project = vim.fn.stdpath("cache") .. "/tree-test"
vim.fn.delete(project, "rf")
for path, lines in pairs({
  ["src/alpha.lua"] = { "return 1" },
  ["README.md"] = { "# Project" },
  [".env"] = { "KEY=1" },
  [".git/HEAD"] = { "ref: refs/heads/main" },
}) do
  vim.fn.mkdir(vim.fs.dirname(project .. "/" .. path), "p")
  vim.fn.writefile(lines, project .. "/" .. path)
end
vim.cmd.cd(vim.fn.fnameescape(project))
local file = t.edit(project .. "/src/alpha.lua")

local function tree_win()
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if vim.bo[vim.api.nvim_win_get_buf(win)].filetype == "neo-tree" then
      return win
    end
  end
end

local function tree_text()
  local win = tree_win()
  return win and table.concat(vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(win), 0, -1, false), "\n") or ""
end

for _, key in ipairs({ "<leader>e", ",e" }) do
  vim.api.nvim_set_current_win(vim.fn.bufwinid(file))
  t.keys(key)
  t.check(
    key .. " opens the tree",
    t.wait(5000, function()
      return tree_win() ~= nil and tree_text():find("alpha.lua", 1, true) ~= nil
    end),
    tree_text()
  )
  local win = tree_win()
  t.check(
    key .. " reveals the current file",
    t.wait(3000, function()
      local line =
        vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(win), vim.api.nvim_win_get_cursor(win)[1] - 1, -1, false)[1]
      return line:find("alpha.lua", 1, true) ~= nil
    end)
  )
  local text = tree_text()
  t.check("dotfiles are shown", text:find(".env", 1, true) ~= nil, text)
  t.check(".git is hidden", text:find(".git", 1, true) == nil, text)
  vim.api.nvim_set_current_win(vim.fn.bufwinid(file))
  t.keys(key)
  t.check(
    key .. " closes the tree again",
    t.wait(3000, function()
      return tree_win() == nil
    end)
  )
end

-- Enter opens a file in a window picked by its letter (F, J, D... from the left) when more than one
-- window could take it, and straight away when only one can.
local function floats()
  return vim.tbl_filter(function(w)
    return vim.wo[w].winhighlight:find("NimbleWindowPick", 1, true) ~= nil
  end, vim.api.nvim_tabpage_list_wins(0))
end
local function name_in(w)
  return vim.fn.fnamemodify(vim.api.nvim_buf_get_name(vim.api.nvim_win_get_buf(w)), ":t")
end
local function enter_on(name, keys)
  if not tree_win() then
    t.keys("<leader>e")
    t.wait(5000, function()
      return tree_win() ~= nil and tree_text():find(name, 1, true) ~= nil
    end)
  end
  local win = tree_win()
  vim.api.nvim_set_current_win(win)
  local rows = vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(win), 0, -1, false)
  for i, line in ipairs(rows) do
    if line:find(name, 1, true) then
      vim.api.nvim_win_set_cursor(win, { i, 0 })
    end
  end
  t.keys("<CR>" .. (keys or ""))
end

vim.cmd("silent! only")
local left = vim.api.nvim_get_current_win()
t.keys("<leader>e")
t.wait(5000, function()
  return tree_win() ~= nil and tree_text():find("README.md", 1, true) ~= nil
end)
enter_on("README.md")
t.check("with one file window, Enter opens there", name_in(left) == "README.md", name_in(left))
t.check("without asking", #floats() == 0, #floats())
t.check(
  "the tree closes once the file is open",
  t.wait(10000, function()
    return tree_win() == nil
  end)
)
t.check("and the file has the cursor", vim.api.nvim_get_current_win() == left)

vim.api.nvim_set_current_win(left)
vim.cmd.edit(vim.fn.fnameescape(project .. "/src/alpha.lua"))
vim.cmd("rightbelow vsplit")
local right = vim.api.nvim_get_current_win()
vim.cmd.edit(vim.fn.fnameescape(project .. "/.env"))
local getcharstr, letters = vim.fn.getcharstr, nil
vim.fn.getcharstr = function()
  letters = {}
  for _, w in ipairs(floats()) do
    local over = vim.api.nvim_win_get_config(w).win
    letters[vim.trim(vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(w), 0, 1, false)[1])] = over
  end
  return "J"
end
enter_on("README.md")
vim.fn.getcharstr = getcharstr
t.check(
  "each file window shows its letter, from the left",
  vim.deep_equal(letters, { F = left, J = right }),
  vim.inspect(letters)
)
t.check("with two, J picks the second window", name_in(right) == "README.md", name_in(right))
t.check("the first keeps its file", name_in(left) == "alpha.lua", name_in(left))
t.check("the picked window has the cursor", vim.api.nvim_get_current_win() == right)
t.check("the letters are gone", #floats() == 0, #floats())
t.check(
  "the tree closes after a picked window too",
  t.wait(10000, function()
    return tree_win() == nil
  end)
)
enter_on(".env", "f")
t.check("f, in lower case, picks the first", name_in(left) == ".env", name_in(left))
t.wait(10000, function()
  return tree_win() == nil
end)
enter_on("README.md", "<Esc>")
t.check("Esc opens nothing", name_in(left) == ".env" and name_in(right) == "README.md")
t.check("and leaves no letters", #floats() == 0, #floats())
vim.wait(300)
t.check("a cancelled pick leaves the tree open", tree_win() ~= nil)
