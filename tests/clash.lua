-- Run with: nvim --headless --clean -l tests/clash.lua
-- Every module, on or off, plus the core keys: no clashes, and the plan's key map is all there.
vim.opt.rtp:prepend(vim.fn.getcwd())
vim.g.mapleader = " "

local function check(name, ok, detail)
  if not ok then
    io.stderr:write("FAIL " .. name .. (detail and (": " .. tostring(detail)) or "") .. "\n")
    os.exit(1)
  end
  io.stdout:write("ok   " .. name .. "\n")
end

local dir = vim.fn.tempname()
vim.fn.mkdir(dir, "p")
vim.g.nimblevim_state_path = dir .. "/nimble.json"

local notes = {}
vim.notify = function(msg)
  notes[#notes + 1] = msg
end

-- The plan's MODS list: id and default.
local MANIFEST = {
  ["editor.finder"] = true,
  ["editor.tree"] = true,
  ["editor.syntax"] = true,
  ["editor.lsp"] = true,
  ["editor.format"] = true,
  ["editor.completion"] = true,
  ["editor.editing"] = true,
  ["editor.jump"] = true,
  ["editor.multicursor"] = true,
  ["editor.buffers"] = true,
  ["editor.session"] = true,
  ["editor.terminal"] = true,
  ["editor.outline"] = true,
  ["editor.remote-copy"] = true,
  ["keys.mac-option"] = true,
  ["lang.php"] = true,
  ["lang.web"] = true,
  ["lang.python"] = true,
  ["lang.dart"] = true,
  ["lang.rust"] = true,
  ["lang.markdown"] = true,
  ["lang.data"] = true,
  ["lang.shell"] = true,
  ["lang.lua"] = true,
  ["git.signs"] = true,
  ["git.fugitive"] = false,
  ["git.diffview"] = false,
  ["ui.statusline"] = true,
  ["ui.dashboard"] = true,
  ["ui.indent"] = true,
  ["ui.messages"] = true,
  ["ui.breadcrumbs"] = true,
  ["ui.scrollbar"] = true,
  ["ui.colorizer"] = true,
  ["ui.rainbow"] = true,
  ["ui.illuminate"] = true,
  ["tools.repl"] = false,
  ["tools.test"] = false,
  ["tools.php-refactor"] = true,
  ["tools.diagnostics-list"] = false,
  ["tools.markdown-render"] = true,
  ["tools.tag-jump"] = true,
  ["ai.sidekick"] = false,
  ["ai.copilot"] = false,
  ["ai.claudecode"] = false,
}

-- The plan's KEYMAP, by hand: { mode, lhs }. Option keys are what a US Mac layout types.
-- The panel keys ,m and ,k come from the plan's open questions.
local KEYMAP = {
  -- Find
  { "n", "<C-p>" },
  { "n", "<leader>F" },
  { "n", "<leader>g" },
  { "n", "Ï" },
  { "n", "<leader>b" },
  { "n", "∏" },
  { "n", "<leader>h" },
  { "n", "¨" },
  { "n", "<leader>s" },
  { "n", ",f" },
  { "n", "€" },
  { "n", "<leader>e" },
  { "n", ",e" },
  { "n", "<leader>o" },
  { "n", "s" },
  { "n", "S" },
  -- Buffers
  { "n", "<leader>1" },
  { "n", "<leader>2" },
  { "n", "<leader>3" },
  { "n", "<leader>4" },
  { "n", "<leader>5" },
  { "n", "<leader>6" },
  { "n", "<leader>7" },
  { "n", "<leader>8" },
  { "n", "<leader>9" },
  { "n", "¡" },
  { "n", "™" },
  { "n", "£" },
  { "n", "¢" },
  { "n", "∞" },
  { "n", "§" },
  { "n", "¶" },
  { "n", "•" },
  { "n", "ª" },
  { "n", "<leader>0" },
  { "n", "º" },
  { "n", "[b" },
  { "n", "]b" },
  { "n", "”" },
  { "n", "’" },
  { "n", "<leader>q" },
  { "n", "<leader>Q" },
  -- Code
  { "n", "gd" },
  { "n", "grr" },
  { "n", "gri" },
  { "n", "gra" },
  { "n", "<leader>rn" },
  { "n", "grn" },
  { "n", "grt" },
  { "n", "K" },
  { "n", "<leader>d" },
  { "n", "[d" },
  { "n", "]d" },
  { "n", "<leader>f" },
  { "n", "<leader>lr" },
  { "n", "gi" },
  { "n", "ga" },
  { "n", "gJ" },
  -- Git
  { "n", "]h" },
  { "n", "[h" },
  { "n", "gp" },
  { "n", "gb" },
  -- Editing
  { "i", ";;" },
  { "i", ",," },
  { "n", ",v" },
  { "x", ",v" },
  { "n", ",,a" },
  { "n", ",,y" },
  { "n", ",2" },
  { "n", ",4" },
  { "n", "<C-/><C-/>" },
  { "n", "<C-/>s" },
  { "n", "<C-/>f" },
  { "n", "gS" },
  { "n", "<leader>>" },
  { "n", "<leader><" },
  { "n", "<C-e>" },
  { "n", "<C-n>" },
  { "x", "<C-f>" },
  { "n", "<leader>y" },
  { "n", "<leader>yy" },
  { "n", "<leader>cp" },
  { "n", "<leader>x" },
  { "n", "H" },
  -- Text objects and jumps
  { "o", "ii" },
  { "o", "ai" },
  { "o", "io" },
  { "o", "ao" },
  { "o", "if" },
  { "o", "af" },
  { "o", "ic" },
  { "o", "ac" },
  { "o", "im" },
  { "o", "am" },
  { "o", "an" },
  { "o", "ia" },
  { "o", "aa" },
  { "o", "il" },
  { "o", "al" },
  { "o", "a/" },
  { "o", "it" },
  { "o", "at" },
  { "o", "ix" },
  { "o", "ax" },
  { "n", "]f" },
  { "n", "[f" },
  { "n", "]m" },
  { "n", "[m" },
  { "n", "]]" },
  { "n", "[[" },
  -- Terminal and messages
  { "n", "<leader>/" },
  { "t", "<C-/>" },
  { "n", "<leader>nl" },
  { "n", "<leader>nh" },
  { "n", "<leader>na" },
  { "n", "<leader>nd" },
  -- Only when the module is on
  { "n", "<leader>rr" },
  { "n", "<leader>rR" },
  { "n", "<leader>rs" },
  { "n", "<leader>rl" },
  { "n", "<leader>rf" },
  { "n", "<leader>rc" },
  { "n", "<leader>rp" },
  { "n", "<leader>rb" },
  { "n", "<leader>rj" },
  { "n", "<leader>rx" },
  { "n", "<leader>aa" },
  { "n", "<leader>ac" },
  { "n", "<leader>as" },
  { "n", "<leader>at" },
  { "n", "<leader>af" },
  { "x", "<leader>av" },
  { "n", "<leader>ap" },
  { "n", "<leader>tn" },
  { "n", "<leader>tf" },
  { "n", "<leader>ts" },
  { "n", "<leader>pm" },
  { "n", "<leader>pn" },
  { "n", "<leader>jp" },
  { "n", "<leader>js" },
  { "n", "<leader>jS" },
  { "n", "<leader>jc" },
  -- Panel
  { "n", ",m" },
  { "n", ",k" },
}

-- keys.mac-option maps its keys on a Mac or over SSH, and says so elsewhere.
local SSH = { "SSH_CONNECTION", "SSH_CLIENT", "SSH_TTY" }
local function mac_option(mac, env)
  local has, saved = vim.fn.has, {}
  vim.fn.has = function(feature)
    if feature == "mac" then
      return mac and 1 or 0
    end
    return has(feature)
  end
  for _, name in ipairs(SSH) do
    saved[name] = vim.env[name]
    vim.env[name] = (env or {})[name]
  end
  local mod = dofile(vim.fn.getcwd() .. "/lua/nimblevim/modules/keys/mac-option.lua")
  vim.fn.has = has
  for _, name in ipairs(SSH) do
    vim.env[name] = saved[name]
  end
  return mod
end
check("on a Mac the Option keys are mapped", #mac_option(true).keys == 16 and mac_option(true).desc == nil)
local elsewhere = mac_option(false)
check(
  "elsewhere they are not, and the module says so",
  #elsewhere.keys == 0 and elsewhere.desc == "Mac or SSH from a Mac only: maps nothing on this system",
  elsewhere.desc
)
for _, name in ipairs(SSH) do
  local over = mac_option(false, { [name] = "x" })
  check("over SSH (" .. name .. ") they are mapped", #over.keys == 16 and over.desc == nil, over.desc)
end
check("an empty SSH variable is not SSH", #mac_option(false, { SSH_TTY = "" }).keys == 0)
-- The rest checks the Option keys too, wherever it runs.
vim.env.SSH_TTY = "/dev/ttys000"

local modules = require("nimblevim.modules")
local keys = require("nimblevim.keys")

local all = modules.all()
check("no module file skipped", #notes == 0, table.concat(notes, "\n"))
check("exactly 45 modules", #all == 45, #all)

local missing, wrong = {}, {}
for id, default in pairs(MANIFEST) do
  local mod = modules.get(id)
  if not mod then
    missing[#missing + 1] = id
  elseif mod.default ~= default then
    wrong[#wrong + 1] = ("%s default is %s, plan says %s"):format(id, tostring(mod.default), tostring(default))
  end
end
check("every plan module exists", #missing == 0, table.concat(missing, ", "))
check("module defaults match the plan", #wrong == 0, table.concat(wrong, "; "))
-- The plan's "Message popups (noice, notify)": nvim-notify is gone.
local messages_name = modules.get("ui.messages").name
check("ui.messages is named Message popups", messages_name == "Message popups", messages_name)
local extra = vim.tbl_filter(function(mod)
  return MANIFEST[mod.id] == nil
end, all)
check(
  "no module outside the plan",
  #extra == 0,
  table.concat(
    vim.tbl_map(function(m)
      return m.id
    end, extra),
    ", "
  )
)

keys.declare("core", require("nimblevim.keys.core"))
for _, mod in ipairs(all) do
  keys.declare(mod.id, mod.keys or {})
end
check("every key entry is well formed", #notes == 0, table.concat(notes, "\n"))

local problems = keys.clashes()
local lines = vim.tbl_map(function(p)
  return ("  %s in mode %s: %s (%s) and %s (%s)"):format(p.kind, p.mode, p.lhs, p.owners[1], p.other_lhs, p.owners[2])
end, problems)
check("no clashes on the full key map", #problems == 0, #problems .. " clashes\n" .. table.concat(lines, "\n"))

local function norm(lhs)
  return vim.keycode((lhs:gsub("<[Ll][Ee][Aa][Dd][Ee][Rr]>", " ")))
end
local owners_of = {}
for _, row in ipairs(keys.list()) do
  local id = row.mode .. "\0" .. norm(row.lhs)
  owners_of[id] = owners_of[id] or {}
  owners_of[id][row.owner] = true
end
local bad = {}
for _, k in ipairs(KEYMAP) do
  local found = vim.tbl_keys(owners_of[k[1] .. "\0" .. norm(k[2])] or {})
  if #found ~= 1 then
    table.sort(found)
    bad[#bad + 1] = ("  %s %s: %s"):format(k[1], k[2], #found == 0 and "not declared" or table.concat(found, ", "))
  end
end
check("every plan key is declared by exactly one owner", #bad == 0, "\n" .. table.concat(bad, "\n"))

-- Every module is built: every key anywhere does something, or is Neovim's own (builtin = true) or
-- a plugin's own (builtin = "<plugin>").
local owners = { core = require("nimblevim.keys.core") }
for _, mod in ipairs(all) do
  owners[mod.id] = mod.keys or {}
end
local unset, neovims = {}, {}
for owner, list in pairs(owners) do
  for _, key in ipairs(list) do
    if key[3] == nil and not key.builtin then
      unset[#unset + 1] = ("  %s: %s %s"):format(owner, vim.inspect(key[1]), key[2])
    end
    if owner ~= "core" and key.builtin == true then
      neovims[#neovims + 1] = ("  %s: %s"):format(owner, key[2])
    end
  end
end
table.sort(unset)
check("every declared key has an rhs or is builtin", #unset == 0, "\n" .. table.concat(unset, "\n"))
table.sort(neovims)
check("a module's builtin key names the plugin that sets it", #neovims == 0, "\n" .. table.concat(neovims, "\n"))
