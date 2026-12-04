local M = {}

M.prose = { "markdown", "text", "gitcommit" }
M.root_markers = { ".git", "composer.json" }
-- Tools and names a developer writes in prose, which the English word list marks as misspelt. A
-- name with capitals is good as written (and in all capitals); a lower-case one in any case.
M.words = {
  "Laravel", "Livewire", "Packagist", "PHPUnit", "PHPStan", "Intelephense", "Phpactor",
  "TypeScript", "npm", "pnpm", "Vite", "Vue", "jQuery", "webpack", "ESLint",
  "GitLab", "Bitbucket", "Neovim", "Lua", "LuaJIT", "Treesitter", "LSP",
  "Django", "Kubernetes", "MySQL", "PostgreSQL", "SQLite", "Redis", "Nginx",
  "macOS", "Homebrew", "tmux", "WezTerm", "Ghostty",
  "JSON", "YAML", "TOML", "SCSS", "OAuth", "AWS",
  "Vercel", "Netlify", "Supabase", "Cloudflare",
  "frontend", "backend", "config", "localhost",
}

-- Into the session's own word list (as zG does), so nothing is written to the user's spell file.
local words_added = false
local function add_words()
  if words_added then
    return
  end
  words_added = true
  for _, word in ipairs(M.words) do
    pcall(vim.cmd, "silent spellgood! " .. word)
  end
end

function M.setup()
  local group = vim.api.nvim_create_augroup("nimblevim", { clear = true })
  local autocmd = vim.api.nvim_create_autocmd

  autocmd("FileType", {
    group = group,
    pattern = M.prose,
    desc = "Spell check prose files",
    callback = function()
      add_words()
      vim.opt_local.spell = true
    end,
  })

  autocmd({ "BufEnter", "CursorHold", "CursorHoldI", "FocusGained" }, {
    group = group,
    desc = "Reload files changed outside Neovim",
    callback = function()
      if vim.fn.mode() ~= "c" and vim.fn.getcmdwintype() == "" then
        vim.cmd.checktime()
      end
    end,
  })

  autocmd("BufReadPost", {
    group = group,
    desc = "Reopen at the last cursor position",
    callback = function(args)
      if vim.tbl_contains({ "gitcommit", "gitrebase" }, vim.bo[args.buf].filetype) then
        return
      end
      local mark = vim.api.nvim_buf_get_mark(args.buf, '"')
      if mark[1] > 0 and mark[1] <= vim.api.nvim_buf_line_count(args.buf) then
        pcall(vim.api.nvim_win_set_cursor, 0, mark)
      end
    end,
  })

  local recent = require("nimblevim.util.recent")
  autocmd("BufEnter", {
    group = group,
    desc = "Note when each file was opened",
    callback = function(args)
      recent.entered(args.buf)
    end,
  })
  autocmd("VimLeavePre", {
    group = group,
    desc = "Save when each file was opened",
    callback = function()
      recent.save()
    end,
  })

  local before_yank
  autocmd("CursorMoved", {
    group = group,
    desc = "Remember the cursor for yanks",
    callback = function()
      before_yank = {
        win = vim.api.nvim_get_current_win(),
        buf = vim.api.nvim_get_current_buf(),
        pos = vim.api.nvim_win_get_cursor(0),
      }
    end,
  })
  autocmd("TextYankPost", {
    group = group,
    desc = "Keep the cursor in place after a yank",
    callback = function()
      local b = before_yank
      if
        vim.v.event.operator == "y"
        and b
        and b.win == vim.api.nvim_get_current_win()
        and b.buf == vim.api.nvim_get_current_buf()
      then
        pcall(vim.api.nvim_win_set_cursor, 0, b.pos)
      end
    end,
  })

  autocmd("VimEnter", {
    group = group,
    desc = "Change to the project root",
    callback = function()
      local root = vim.fs.root(0, M.root_markers)
      if root then
        vim.fn.chdir(root)
      end
    end,
  })

  require("nimblevim.ui.gap").setup()
  require("nimblevim.ui.separator").setup()
end

return M
