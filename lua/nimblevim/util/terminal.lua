-- The floating terminal: one shell in a frame, the shell inside a deep box. Hiding closes the
-- windows and keeps the shell running, so the next toggle() shows it as it was; when the shell
-- exits, the frame closes and the next toggle() starts a new one.
local M = {}

local frame = require("nimblevim.ui.frame")

-- The drawn 122 x 32 at 150 x 42, kept as a share of the screen.
M.width = 0.8134
M.height = 0.762
-- The box's padding around the shell: rows above and below, cells left and right.
M.box_rows = 1
M.box_cols = 3

local KEYS = { { "<C-/>", "hide" } }

local term = {} -- buf, frame, win, origin

local function shown()
  return term.frame ~= nil and term.frame:valid()
end

-- The body: the box on NimbleTerm, then the blank row over the rule.
local function body(l)
  local rows = {}
  local fill = { { string.rep(" ", math.max(0, l.body.width - 2 * l.pad)), "NimbleTerm" } }
  for i = 1, l.body.height - 1 do
    rows[i] = fill
  end
  rows[#rows + 1] = ""
  return rows
end

-- The shell's window: inside the box, M.box_rows and M.box_cols in from its edges.
local function place(l)
  return {
    relative = "editor",
    row = l.body.row + M.box_rows,
    col = l.body.col + l.pad + M.box_cols,
    width = math.max(1, l.body.width - 2 * (l.pad + M.box_cols)),
    height = math.max(1, l.body.height - 1 - 2 * M.box_rows),
  }
end

local function start(buf)
  vim.api.nvim_buf_call(buf, function()
    vim.fn.jobstart(vim.o.shell, {
      term = true,
      on_exit = function()
        vim.schedule(function()
          if term.buf == buf then
            term.buf = nil
            if shown() then
              M.hide()
            end
          end
          pcall(vim.api.nvim_buf_delete, buf, { force = true })
        end)
      end,
    })
  end)
end

function M.open()
  if shown() then
    vim.api.nvim_set_current_win(term.win)
    vim.cmd.startinsert()
    return
  end
  term.origin = vim.api.nvim_get_current_win()
  local f = frame.open({
    width = M.width,
    height = M.height,
    title = "Terminal",
    icon = "ui.terminal",
    count = "1 of 1",
    keys = KEYS,
    filetype = "nimbleterminal",
    on_close = function(f)
      if term.frame == f then
        term.frame, term.win = nil, nil
      end
    end,
    on_resize = function(f)
      f:set_body(body(f.layout))
      if term.win and vim.api.nvim_win_is_valid(term.win) then
        vim.api.nvim_win_set_config(term.win, place(f.layout))
      end
    end,
  })
  f:set_body(body(f.layout))
  term.frame = f

  local fresh = not (term.buf and vim.api.nvim_buf_is_valid(term.buf))
  if fresh then
    local buf = vim.api.nvim_create_buf(false, true)
    term.buf = buf
    vim.b[buf].miniindentscope_disable = true
    -- Deleted by hand: the frame goes with it, before the shell's on_exit.
    vim.api.nvim_create_autocmd("BufUnload", {
      buffer = buf,
      once = true,
      callback = function()
        if term.buf == buf then
          term.buf = nil
          M.hide()
        end
      end,
    })
  end
  local win = vim.api.nvim_open_win(
    term.buf,
    false,
    vim.tbl_extend("force", place(f.layout), { style = "minimal", zindex = 51, noautocmd = true })
  )
  vim.wo[win].winhighlight = "Normal:NimbleTerm,NormalNC:NimbleTerm,NormalFloat:NimbleTerm"
  term.win = win
  f:attach(win)
  vim.api.nvim_set_current_win(win)
  if fresh then
    start(term.buf)
  end
  vim.cmd.startinsert()
end

-- Closes the windows; the shell keeps running.
function M.hide()
  if not shown() then
    return
  end
  local origin = term.origin
  term.frame:close()
  if origin and vim.api.nvim_win_is_valid(origin) then
    vim.api.nvim_set_current_win(origin)
  end
end

function M.toggle()
  if shown() then
    M.hide()
  else
    M.open()
  end
end

-- For tests: the shell's window while shown, its buffer while it runs, and the frame.
function M.win()
  return shown() and term.win or nil
end

function M.buf()
  return term.buf
end

function M.frame()
  return shown() and term.frame or nil
end

return M
