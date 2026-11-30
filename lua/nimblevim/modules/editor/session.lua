-- Neovim's own :mksession in place of persistence.nvim, which it wrapped: on quit, the open files
-- of this folder (and git branch) are saved; the start screen offers them back, as does :NimbleSession.
local M = {
  id = "editor.session",
  name = "Restore last session",
  group = "Editor",
  default = true,
}

local SKIP = { gitcommit = true, gitrebase = true, jj = true }

local function dir()
  return vim.fs.joinpath(vim.fn.stdpath("state"), "sessions")
end

local function branch()
  if vim.uv.fs_stat(".git") then
    local out = vim.fn.systemlist({ "git", "branch", "--show-current" })[1]
    return vim.v.shell_error == 0 and out ~= "" and out or nil
  end
end

-- One file per folder, and per git branch other than main or master.
function M.file(with_branch)
  local name = vim.fn.getcwd():gsub("[\\/:]+", "%%")
  local b = with_branch ~= false and branch()
  if b and b ~= "main" and b ~= "master" then
    name = name .. "%%" .. b:gsub("[\\/:]+", "%%")
  end
  return vim.fs.joinpath(dir(), name .. ".vim")
end

-- The saved session of this folder: the branch's own, else the folder's.
function M.saved()
  for _, path in ipairs({ M.file(), M.file(false) }) do
    if vim.fn.filereadable(path) == 1 then
      return path
    end
  end
end

local function has_files()
  return vim.iter(vim.api.nvim_list_bufs()):any(function(b)
    return vim.bo[b].buflisted
      and vim.bo[b].buftype == ""
      and not SKIP[vim.bo[b].filetype]
      and vim.api.nvim_buf_get_name(b) ~= ""
  end)
end

function M.save()
  if not has_files() then
    return false
  end
  vim.fn.mkdir(dir(), "p")
  local ssop = vim.o.sessionoptions
  vim.o.sessionoptions = "buffers,curdir,folds,help,tabpages,winsize"
  local ok = pcall(vim.cmd, "mksession! " .. vim.fn.fnameescape(M.file()))
  vim.o.sessionoptions = ssop
  return ok
end

function M.restore()
  local path = M.saved()
  if not path then
    vim.notify("Nimble Vim: no saved session for " .. vim.fn.fnamemodify(vim.fn.getcwd(), ":~"), vim.log.levels.INFO)
    return false
  end
  vim.cmd("silent! source " .. vim.fn.fnameescape(path))
  return true
end

local function setup()
  vim.api.nvim_create_autocmd("VimLeavePre", {
    group = vim.api.nvim_create_augroup("nimblevim.session", { clear = true }),
    desc = "Save the session of this folder",
    callback = function()
      if vim.v.dying == 0 then
        M.save()
      end
    end,
  })
  vim.api.nvim_create_user_command("NimbleSession", function()
    M.restore()
  end, { desc = "Open the files of the last session in this folder" })
end

-- No plugin to install: lazy.nvim runs setup at startup, or at once when switched on live.
function M.plugins()
  return { { "nimblevim-session", virtual = true, lazy = false, config = setup } }
end

return M
