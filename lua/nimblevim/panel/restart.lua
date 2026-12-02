-- What changed since this session started, and restarting into the same files.
-- Neovim 0.11 has no :restart. bin/nv sets NIMBLEVIM_RESTART to an exit code and starts nvim again,
-- with NIMBLEVIM_RESUME=1, whenever nvim exits with it. Before exiting, the open files are saved as
-- a session in stdpath("state"), which the new nvim opens at VimEnter.
local modules = require("nimblevim.modules")
local state = require("nimblevim.state")

local M = {}

local started ---@type table<string, true>?
local code ---@type integer?
local waiting = {} -- saved as on this session, plugins not loaded until a restart
local marked = {} -- other changes that wait for a restart, by key

function M.session_path()
  return vim.fs.joinpath(vim.fn.stdpath("state"), "nimble-restart.vim")
end

local function running_ids()
  local out = {}
  for _, mod in ipairs(modules.enabled()) do
    out[mod.id] = true
  end
  return out
end

-- Called once by nimblevim.setup(): what this session started with, and how it was started.
function M.setup()
  if started then
    return
  end
  started = running_ids()
  code = tonumber(vim.env.NIMBLEVIM_RESTART or "")
  vim.env.NIMBLEVIM_RESTART = nil
  if vim.env.NIMBLEVIM_RESUME then
    vim.env.NIMBLEVIM_RESUME = nil
    -- For a start screen or a session plugin: this start reopens the files of the last one.
    vim.g.nimblevim_resuming = vim.fn.filereadable(M.session_path()) == 1
    -- Outside the VimEnter callback: sourced inside it, the reopened files get no filetype.
    vim.api.nvim_create_autocmd("VimEnter", {
      once = true,
      callback = function()
        vim.schedule(M.resume)
      end,
    })
  end
end

function M.resume()
  local path = M.session_path()
  if vim.fn.filereadable(path) == 0 then
    return
  end
  local ok, err = pcall(vim.cmd, "silent source " .. vim.fn.fnameescape(path))
  vim.fn.delete(path)
  if not ok then
    vim.notify("Nimble Vim: could not reopen your files: " .. tostring(err), vim.log.levels.WARN)
  end
end

function M.started()
  if not started then
    started = running_ids()
  end
  return started
end

-- Record what modules.enable() returned, so a module that could not load now shows as waiting.
function M.record(id, result)
  waiting[id] = (result and result.ok and not result.live) or nil
end

-- Another change that waits for a restart (a setting, a preset). text = nil removes it.
function M.mark(key, text)
  marked[key] = text
end

-- One read of nimble.json and the module list, for many module_state() calls.
function M.snapshot()
  local data = state.read()
  local off = type(data.off_after_restart) == "table" and data.off_after_restart or {}
  return { running = running_ids(), started = M.started(), off = off }
end

-- "on", "on, live", "on, needed", "on after restart", "off", "off after restart".
function M.module_state(id, snap)
  snap = snap or M.snapshot()
  local run, was = snap.running[id], snap.started[id]
  if vim.list_contains(snap.off, id) or (was and not run) then
    return "off after restart"
  elseif run and waiting[id] then
    return "on after restart"
  elseif run and not was then
    return "on, live"
  elseif run then
    return modules.is_on(id) and "on" or "on, needed"
  end
  return "off"
end

-- Everything that waits for a restart, as plain lines.
function M.pending()
  local snap = M.snapshot()
  local out = {}
  for _, mod in ipairs(modules.all()) do
    local s = M.module_state(mod.id, snap)
    if s == "off after restart" or s == "on after restart" then
      out[#out + 1] = mod.name .. ": " .. s
    end
  end
  local keys = vim.tbl_keys(marked)
  table.sort(keys)
  for _, key in ipairs(keys) do
    out[#out + 1] = marked[key]
  end
  return out
end

-- Buffers with changes that are not written to a file.
function M.unsaved()
  local out = {}
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    local bt = vim.bo[buf].buftype
    if vim.bo[buf].modified and (bt == "" or bt == "acwrite") then
      local name = vim.api.nvim_buf_get_name(buf)
      out[#out + 1] = name == "" and "a new file" or vim.fn.fnamemodify(name, ":t")
    end
  end
  return out
end

-- The programs still running in terminal buffers, which a restart ends.
function M.terminals()
  local out = {}
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    local job = vim.bo[buf].buftype == "terminal" and vim.b[buf].terminal_job_id
    if job and vim.fn.jobwait({ job }, 0)[1] == -1 then
      local argv = (vim.api.nvim_get_chan_info(job) or {}).argv or {}
      out[#out + 1] = argv[1] and vim.fn.fnamemodify(argv[1], ":t") or "a program"
    end
  end
  return out
end

-- Whether R can restart this session: only when it was started through bin/nv.
function M.can()
  return code ~= nil
end

-- How to finish what waits for a restart, for the end of a message.
function M.how()
  return code and "R restarts now" or "quit and start again"
end

-- nil when a restart can go ahead, else one line saying why not and what to do.
function M.blocked()
  if not code then
    return "Nimble Vim was not started with nv: quit and start it again to finish"
  end
  local unsaved = M.unsaved()
  if #unsaved > 0 then
    return "Not restarted: save or close " .. table.concat(unsaved, ", ") .. " first"
  end
end

-- Saves the open files as a session and exits with the code bin/nv restarts on.
-- Returns false and why when it does not exit.
function M.restart()
  local why = M.blocked()
  if why then
    return false, why
  end
  local path = M.session_path()
  vim.fn.mkdir(vim.fs.dirname(path), "p")
  local ssop = vim.o.sessionoptions
  vim.o.sessionoptions = "buffers,curdir,folds,help,tabpages,winsize"
  local ok, err = pcall(vim.cmd, "mksession! " .. vim.fn.fnameescape(path))
  vim.o.sessionoptions = ssop
  if not ok then
    return false, "Not restarted: could not save the open files (" .. tostring(err) .. ")"
  end
  vim.cmd("cquit " .. code)
  return true
end

-- The window over the panel that asks before a restart ends programs running in terminals: what
-- waits for the restart, which programs it ends, R to restart, esc back to the panel.
--
--   ┌────────────────────────────────────────────────────────────────────┐
--   │  * Restart                                              2 pending  │   * the restart icon
--   │                                                                    │
--   │  * Multi-cursor: off after restart                                 │   * pending, value in Value
--   │  * PHP version: 8.3                                                │
--   │                                                                    │
--   │  * zsh still running in a terminal: R again restarts and ends it   │   * warning, in its colour
--   │                                                                    │
--   ├────────────────────────────────────────────────────────────────────┤
--   │  R restart and end zsh                                  esc close  │
--   └────────────────────────────────────────────────────────────────────┘
M.width = 70

local dialog -- the open window's frame

-- Opens the window over the current one (the panel). jobs: M.terminals(). on_restart() runs on R,
-- after the window has closed. Esc, q and Ctrl-c close it and go back to the panel.
function M.ask(jobs, on_restart)
  local frame = require("nimblevim.ui.frame")
  local icons = require("nimblevim.ui.icons")
  if dialog then
    dialog:close()
  end
  local origin = vim.api.nvim_get_current_win()
  local zindex = require("nimblevim.ui.input").layer(origin)
  local names = table.concat(jobs, ", ")
  local pending = M.pending()
  local body, widest = {}, 0
  local function add(line, width)
    body[#body + 1] = line
    widest = math.max(widest, width)
  end
  local clock = icons.chunk("mark.pending")
  for _, text in ipairs(pending) do
    local label, value = text:match("^(.-: )(.+)$")
    local line = label and { clock, { label }, { value, "NimblePanelValue" } } or { clock, { text } }
    add(line, vim.api.nvim_strwidth(clock[1] .. text))
  end
  local warn = icons.get("diagnostic.warning")
  local warning = ("%s still running in a terminal: R again restarts and ends it"):format(names)
  add("", 0)
  add({ icons.chunk(warn), { warning, warn.hl } }, vim.api.nvim_strwidth(warn.glyph .. " " .. warning))
  add("", 0)

  local show_cursor, leaving
  local f = frame.open({
    width = math.max(M.width, widest + 2 * frame.pad + 2),
    title = "Restart",
    title_icon = "ui.restart",
    count = #pending .. " pending",
    body = body,
    body_height = #body,
    keys = { { "R", "restart and end " .. names }, { "<Esc>", "close", right = true } },
    zindex = zindex,
    enter = true,
    filetype = "nimblerestart",
    on_close = function()
      show_cursor()
      dialog = nil
      -- Focus gone elsewhere: the panel goes too, as when focus leaves the panel.
      vim.schedule(function()
        if leaving == nil and vim.api.nvim_get_current_win() ~= origin then
          require("nimblevim.panel").close()
        end
      end)
    end,
  })
  dialog = f
  show_cursor = require("nimblevim.ui.pick").hide_cursor()
  vim.w[f.win].nimble_over = origin

  local function back()
    leaving = "back"
    f:close()
    if vim.api.nvim_win_is_valid(origin) then
      vim.api.nvim_set_current_win(origin)
    end
  end
  for _, lhs in ipairs({ "<Esc>", "q", "<C-c>" }) do
    f:map(lhs, back)
  end
  f:map("R", function()
    leaving = "restart"
    f:close()
    on_restart()
  end)
  return f
end

-- For tests: the restart window's frame while it is open.
function M.dialog()
  return dialog
end

-- For tests: the exit code bin/nv would have given.
function M.set_code(c)
  code = c
end

return M
