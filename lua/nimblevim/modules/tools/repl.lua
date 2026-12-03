-- iron.nvim, set up as the old config had it: ipython when it is installed, else python3. The REPL
-- is a split on the right in the sidebar look, with a key row while it shows. Each key loads iron
-- on first use.

-- Drawn 74 cells wide at 150 columns, separator included: the file keeps the other half.
local PANEL = 74

local function python()
  if vim.fn.executable("ipython") == 1 then
    return { "ipython", "--no-autoindent" }
  end
  return { "python3" }
end

local function running()
  local ok, meta = pcall(require("iron.state").get_repl, vim.bo.filetype)
  if ok and meta and vim.api.nvim_buf_is_loaded(meta.bufnr) then
    return meta
  end
end

local actions = {
  toggle = function()
    vim.cmd("IronRepl")
  end,
  start = function(core)
    local meta = running()
    if not (meta and vim.fn.bufwinid(meta.bufnr) ~= -1) then
      core.repl_for(vim.bo.filetype)
    end
  end,
  restart = function(core)
    if running() then
      core.repl_restart()
    else
      core.repl_for(vim.bo.filetype)
    end
  end,
  line = function(core)
    core.send_line()
  end,
  file = function(core)
    core.send_file()
  end,
  motion = function(core)
    core.run_motion("send_motion")
  end,
  selection = function(core)
    core.visual_send()
  end,
  paragraph = function(core)
    core.send_paragraph()
  end,
  block = function(core)
    core.send_code_block(false)
  end,
  block_move = function(core)
    core.send_code_block(true)
  end,
  clear = function(core)
    core.send(nil, string.char(12))
  end,
}

-- Colours of the transcript: prompts, continuation and traceback lines, errors and results.
local MATCHES = {
  { "NimbleReplPrompt", [[^>>>]] },
  { "NimbleReplPrompt", [[^In \[\d\+\]:]] },
  { "NimbleReplMuted", [[^\.\.\.]] },
  { "NimbleReplMuted", [[^\s*\.\.\.:]] },
  { "NimbleReplMuted", [[^Traceback .*]] },
  { "NimbleReplMuted", [[^  File .*]] },
  { "NimbleReplMuted", [[^\s*[\^~]\+\s*$]] },
  { "NimbleReplError", [[^\w*\%(Error\|Exception\|Interrupt\)\>.*]] },
  {
    "NimbleReplOutput",
    [[^\%(>>>\|\.\.\.\|In \[\|\s*\.\.\.:\|Traceback \|  File \|\w*\%(Error\|Exception\|Interrupt\)\>\)\@!.\+]],
    5,
  },
}

local function colours()
  local links = {
    NimbleReplPrompt = "NimblePrompt",
    NimbleReplMuted = "Comment",
    NimbleReplError = "ErrorMsg",
    NimbleReplOutput = "Normal",
  }
  for name, link in pairs(links) do
    vim.api.nvim_set_hl(0, name, { link = link, default = true })
  end
  require("nimblevim.theme").add(function(p)
    return {
      NimbleReplPrompt = { fg = p.leaf, bold = true },
      NimbleReplMuted = { fg = p.muted },
      NimbleReplError = { fg = p.error },
      NimbleReplOutput = { fg = p.fg_bright },
    }
  end)
end

local function transcript(win)
  vim.api.nvim_win_call(win, function()
    for _, m in ipairs(vim.fn.getmatches()) do
      if vim.startswith(m.group, "NimbleRepl") then
        vim.fn.matchdelete(m.id)
      end
    end
    for _, m in ipairs(MATCHES) do
      vim.fn.matchadd(m[1], m[2], m[3] or 10)
    end
  end)
end

-- iron's repl_open_cmd: the REPL's window, right of every other, with its title row.
local function open(bufnr)
  local side = require("nimblevim.ui.termside")
  local ft = vim.bo.filetype
  local win = vim.api.nvim_open_win(bufnr, false, { split = "right", win = -1, width = side.width(PANEL) })
  vim.api.nvim_set_option_value("cursorline", false, { win = win })
  side.dress(win, {
    title = ft == "python" and "Python REPL" or "REPL",
    icon = "ui.repl",
    meta = ft == "python" and python()[1] or ft,
    meta_icon = ft == "python" and "file.python" or nil,
    panel = PANEL,
    margin = 1,
  })
  transcript(win)
  return win
end

-- An error such as "no REPL for this filetype" comes back as one short message, not a traceback.
local function iron(name)
  return function()
    local ok, err = pcall(actions[name], require("iron.core"))
    if not ok then
      vim.notify("REPL: " .. tostring(err):gsub("^.-:%d+: ", ""), vim.log.levels.WARN)
    end
  end
end

return {
  id = "tools.repl",
  name = "Python REPL",
  group = "Tools",
  default = false,
  keys = {
    { "n", "<leader>rr", iron("toggle"), desc = "REPL: show or hide" },
    { "n", "<leader>rR", iron("restart"), desc = "REPL: restart" },
    { "n", "<leader>rs", iron("start"), desc = "REPL: start" },
    { "n", "<leader>rl", iron("line"), desc = "REPL: send line" },
    { "n", "<leader>rf", iron("file"), desc = "REPL: send file" },
    { "n", "<leader>rc", iron("motion"), desc = "REPL: send a motion" },
    { "x", "<leader>rc", iron("selection"), desc = "REPL: send selection" },
    { "n", "<leader>rp", iron("paragraph"), desc = "REPL: send paragraph" },
    { "n", "<leader>rb", iron("block"), desc = "REPL: send block" },
    { "n", "<leader>rj", iron("block_move"), desc = "REPL: send block and move on" },
    { "n", "<leader>rx", iron("clear"), desc = "REPL: clear" },
  },
  plugins = function()
    return {
      {
        "Vigemus/iron.nvim",
        cmd = {
          "IronRepl",
          "IronReplHere",
          "IronRestart",
          "IronFocus",
          "IronHide",
          "IronSend",
          "IronAttach",
          "IronWatch",
        },
        config = function()
          colours()
          require("iron.core").setup({
            config = {
              scratch_repl = true,
              repl_definition = {
                python = {
                  command = python,
                  format = require("iron.fts.common").bracketed_paste_python,
                  block_dividers = { "# %%", "#%%" },
                  -- Python 3.13 and later need the basic REPL for pasted code. Its own colours are
                  -- off: the transcript gets Nimble's.
                  env = { PYTHON_BASIC_REPL = "1", PYTHON_COLORS = "0" },
                },
              },
              repl_open_cmd = open,
              ignore_blank_lines = true,
              -- The lines sent keep their look: no mark on them, as drawn.
              highlight_last = false,
            },
          })
          require("nimblevim.ui.sidebar").watch("repl", {
            filetype = "iron",
            when = "visible",
            title = "Python REPL",
            keys = {
              { "<leader>rl", "send line" },
              { "<leader>rp", "send paragraph" },
              { "<leader>rc", "send selection" },
              { "<leader>rf", "send file" },
              { "<leader>rr", "hide", right = true },
            },
          })
        end,
      },
    }
  end,
}
