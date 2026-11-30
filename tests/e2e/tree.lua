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
  local enter = vim.api.nvim_buf_call(vim.api.nvim_win_get_buf(win), function()
    return vim.fn.maparg("<CR>", "n", false, true).desc or ""
  end)
  t.check("Enter opens with the window picker", enter:find("open_with_window_picker", 1, true) ~= nil, enter)
  vim.api.nvim_set_current_win(vim.fn.bufwinid(file))
  t.keys(key)
  t.check(
    key .. " closes the tree again",
    t.wait(3000, function()
      return tree_win() == nil
    end)
  )
end
