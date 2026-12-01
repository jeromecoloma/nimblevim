local M = {}

M.version = "0.0.1"

---@class nimblevim.Config
local defaults = {}

---@type nimblevim.Config
M.config = defaults

-- Runs lua/user/<name>.lua from the config folder, if there is one, and returns what it returns.
local function user_file(name)
  local path = vim.api.nvim_get_runtime_file("lua/user/" .. name .. ".lua", false)[1]
  if not path then
    return
  end
  local chunk, err = loadfile(path)
  local ok, result = chunk ~= nil, err
  if chunk then
    ok, result = pcall(chunk)
  end
  if not ok then
    vim.notify(("Nimble Vim: %s failed: %s"):format(path, result), vim.log.levels.WARN)
    return
  end
  return result
end

-- lazy.nvim has tried to install what is missing by the time this runs. Without the network it only
-- lists each plugin, so say once what happened and what to do.
local function report_missing()
  local Config = package.loaded["lazy.core.config"]
  if not (Config and Config.plugins) then
    return
  end
  local missing = 0
  for _, plugin in pairs(Config.plugins) do
    if not plugin._.installed and plugin._.cond ~= false then
      missing = missing + 1
    end
  end
  if missing > 0 then
    vim.notify(
      ("Nimble Vim: %d plugin%s could not be downloaded (no network?). Run :Lazy install when you are online."):format(
        missing,
        missing == 1 and "" or "s"
      ),
      vim.log.levels.WARN
    )
  end
end

-- Runs fn in a normal window. On a first start lazy.nvim's install window is the current one, and
-- options set there would miss the window and buffer of the file being opened.
local function in_normal_win(fn)
  local win = vim.api.nvim_get_current_win()
  if vim.api.nvim_win_get_config(win).relative ~= "" then
    for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
      if vim.api.nvim_win_get_config(w).relative == "" then
        return vim.api.nvim_win_call(w, fn)
      end
    end
  end
  return fn()
end

-- lazy.nvim builds no help tags for a plugin it loads from a folder (dir =), so :help nimblevim
-- would fail. Build them when doc/tags is missing or older than the help file.
local function helptags()
  local doc = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h") .. "/doc"
  local txt, tags = vim.uv.fs_stat(doc .. "/nimblevim.txt"), vim.uv.fs_stat(doc .. "/tags")
  if txt and (not tags or tags.mtime.sec < txt.mtime.sec) then
    pcall(vim.cmd.helptags, vim.fn.fnameescape(doc))
  end
end

---@param opts? nimblevim.Config
function M.setup(opts)
  M.config = vim.tbl_deep_extend("force", defaults, opts or {})
  report_missing()
  helptags()

  in_normal_win(require("nimblevim.config.options").setup)
  require("nimblevim.config.autocmds").setup()
  require("nimblevim.ui.input").install()
  require("nimblevim.ui.pick").install()

  local modules = require("nimblevim.modules")
  local keys = require("nimblevim.keys")
  modules.finish_pending()
  require("nimblevim.panel.restart").setup()
  require("nimblevim.ui.bar").setup()
  require("nimblevim.ui.managers").setup()

  if vim.g.mapleader == nil then
    vim.g.mapleader = " "
  end
  keys.declare("core", require("nimblevim.keys.core"))
  for _, mod in ipairs(modules.all()) do
    keys.declare(mod.id, mod.keys or {})
  end
  keys.apply("core")
  for _, mod in ipairs(modules.enabled()) do
    keys.apply(mod.id)
  end

  in_normal_win(function()
    user_file("options")
  end)
  local user_keys = user_file("keys")
  if type(user_keys) == "table" then
    keys.declare("user", user_keys)
    keys.apply("user")
  end

  vim.api.nvim_create_user_command("NimbleKeys", function()
    local lines = {}
    for _, k in ipairs(keys.list()) do
      local by = type(k.builtin) == "string" and k.builtin or "Neovim"
      local status = k.set and "" or (k.builtin and "  (" .. by .. ")" or "  (not set)")
      lines[#lines + 1] = ("%-22s %s  %-14s %s%s"):format(k.owner, k.mode, k.lhs, k.desc, status)
    end
    -- In a split: as a message, ui.messages would show only the last lines, for a few seconds.
    vim.cmd("botright new")
    local buf = vim.api.nvim_get_current_buf()
    vim.bo[buf].buftype, vim.bo[buf].bufhidden, vim.bo[buf].swapfile = "nofile", "wipe", false
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
    vim.bo[buf].modifiable = false
    vim.keymap.set("n", "q", "<cmd>close<cr>", { buffer = buf, nowait = true, desc = "Close the key list" })
  end, { desc = "List Nimble Vim keys" })

  local function ids(lead)
    local out = {}
    for _, mod in ipairs(modules.all()) do
      if vim.startswith(mod.id, lead) then
        out[#out + 1] = mod.id
      end
    end
    return out
  end
  local function report(message, ok)
    vim.notify("Nimble Vim: " .. message, ok and vim.log.levels.INFO or vim.log.levels.WARN)
  end
  vim.api.nvim_create_user_command("NimbleOn", function(cmd)
    local r = modules.enable(cmd.args)
    require("nimblevim.panel.restart").record(cmd.args, r)
    report(r.message, r.ok and r.live)
  end, { nargs = 1, complete = ids, desc = "Switch a Nimble Vim module on now" })
  vim.api.nvim_create_user_command("NimbleOff", function(cmd)
    local id = cmd.args
    if not modules.get(id) then
      return report("unknown module " .. id, false)
    end
    local needed_by = modules.needed_by(id)
    if #needed_by > 0 then
      return report(id .. " stays on: needed by " .. table.concat(needed_by, ", "), false)
    end
    local was_on = modules.is_on(id)
    if not modules.disable(id) then
      return report(id .. (was_on and " could not be saved as off" or " is already off"), not was_on)
    end
    report(id .. " is off after a restart", true)
  end, { nargs = 1, complete = ids, desc = "Switch a Nimble Vim module off at the next start" })

  vim.api.nvim_create_user_command("Nimble", function(cmd)
    local tab = cmd.args ~= "" and cmd.args:lower() or "modules"
    require("nimblevim.panel").open(tab)
  end, {
    nargs = "?",
    complete = function(lead)
      return vim.tbl_filter(function(tab)
        return vim.startswith(tab, lead:lower())
      end, require("nimblevim.panel").tabs)
    end,
    desc = "Open the Nimble panel, on a tab",
  })
end

return M
