-- iron.nvim, set up as the old config had it: ipython when it is installed, else python3, in a float
-- along the bottom. Each key loads iron on first use.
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
          require("iron.core").setup({
            config = {
              scratch_repl = true,
              repl_definition = {
                python = {
                  command = python,
                  format = require("iron.fts.common").bracketed_paste_python,
                  block_dividers = { "# %%", "#%%" },
                  -- Python 3.13 and later need the basic REPL for pasted code.
                  env = { PYTHON_BASIC_REPL = "1" },
                },
              },
              repl_open_cmd = require("iron.view").bottom("%40"),
              ignore_blank_lines = true,
            },
            highlight = { italic = true },
          })
        end,
      },
    }
  end,
}
