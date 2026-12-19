-- The Option-key twins run what their space or comma partner runs, while its module is running.
local function twin(owner, util, fn, ...)
  local args = { ... }
  return function()
    if require("nimblevim.modules").running(owner) then
      require(util)[fn](unpack(args))
    else
      vim.notify("Nimble Vim: this key needs " .. owner .. ", which is off", vim.log.levels.WARN)
    end
  end
end

local function find(fn)
  return twin("editor.finder", "nimblevim.util.finder", fn)
end

local function buffers(fn, ...)
  return twin("editor.buffers", "nimblevim.util.buffers", fn, ...)
end

-- A Mac types these characters, also into a Neovim it reaches over SSH. Elsewhere no key types them,
-- and some are typed as text ("£", "§"): nothing is mapped.
local function set(name)
  return (vim.env[name] or "") ~= ""
end
local mac = vim.fn.has("mac") == 1 or set("SSH_CONNECTION") or set("SSH_CLIENT") or set("SSH_TTY")

return {
  id = "keys.mac-option",
  name = "Option-key shortcuts (Mac)",
  group = "Editor",
  default = true,
  desc = not mac and "Mac or SSH from a Mac only: maps nothing on this system" or nil,
  keys = mac and {
    { "n", "Ï", find("grep"), desc = "Search text in files (Shift+Option+F)" },
    { "n", "∏", find("buffers"), desc = "List open buffers (Shift+Option+P)" },
    { "n", "¨", find("recent"), desc = "Recent files (Shift+Option+U)" },
    { "n", "€", find("functions"), desc = "Functions in this file (Shift+Option+2)" },
    { { "n", "x", "i" }, "¡", buffers("go_to", 1), desc = "Go to buffer 1 (Option+1)" },
    { { "n", "x", "i" }, "™", buffers("go_to", 2), desc = "Go to buffer 2 (Option+2)" },
    { { "n", "x", "i" }, "£", buffers("go_to", 3), desc = "Go to buffer 3 (Option+3)" },
    { { "n", "x", "i" }, "¢", buffers("go_to", 4), desc = "Go to buffer 4 (Option+4)" },
    { { "n", "x", "i" }, "∞", buffers("go_to", 5), desc = "Go to buffer 5 (Option+5)" },
    { { "n", "x", "i" }, "§", buffers("go_to", 6), desc = "Go to buffer 6 (Option+6)" },
    { { "n", "x", "i" }, "¶", buffers("go_to", 7), desc = "Go to buffer 7 (Option+7)" },
    { { "n", "x", "i" }, "•", buffers("go_to", 8), desc = "Go to buffer 8 (Option+8)" },
    { { "n", "x", "i" }, "ª", buffers("go_to", 9), desc = "Go to buffer 9 (Option+9)" },
    { { "n", "x", "i" }, "º", buffers("last"), desc = "Go to the last buffer (Option+0)" },
    { "n", "”", buffers("prev"), desc = "Previous buffer (Shift+Option+[)" },
    { "n", "’", buffers("next"), desc = "Next buffer (Shift+Option+])" },
  } or {},
}
