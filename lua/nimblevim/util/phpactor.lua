-- phpactor's menus (the context menu and the choices it leads to) ask through confirm(), which puts
-- every choice on one line and cuts it at the screen's edge. M.install() sends them to a list
-- instead (ui/pick.lua), one choice per row, each with phpactor's letter for it.
local M = {}

local CHOICE = [[
function! phpactor#input#choice(label, choices, keyMap, ResultHandler) abort
  let g:NimblePhpactorChoice = a:ResultHandler
  call v:lua.require'nimblevim.util.phpactor'.choice(a:label, keys(a:choices), a:keyMap)
endfunction
]]

-- The letter for each choice: phpactor's own where it names one, else the first letter of the
-- name that no other choice has.
function M.letters(names, keymap)
  local keys, used = {}, {}
  for i, name in ipairs(names) do
    local want = type(keymap) == "table" and keymap[name]
    if type(want) == "string" and want ~= "" and not used[want:lower()] then
      keys[i] = want:lower()
      used[keys[i]] = true
    end
  end
  for i, name in ipairs(names) do
    if not keys[i] then
      for c in name:lower():gmatch("%a") do
        if not used[c] then
          keys[i], used[c] = c, true
          break
        end
      end
    end
  end
  return keys
end

-- The list for phpactor#input#choice: label is its question ('Class "Cart":'), names the choices,
-- keymap phpactor's letters by name. The choice picked goes to the handler phpactor gave; Esc
-- cancels, as confirm() does.
function M.choice(label, names, keymap)
  names = vim.deepcopy(names)
  table.sort(names)
  local title = vim.trim((label or ""):gsub("[:%s]+$", ""))
  require("nimblevim.ui.pick").open(names, {
    title = title ~= "" and title or "PHP refactor",
    keys = M.letters(names, keymap),
    format = function(name)
      return (name:gsub("_", " "))
    end,
  }, function(name)
    if name then
      vim.cmd("call g:NimblePhpactorChoice(" .. vim.fn.string(name) .. ")")
    end
  end)
end

-- Once phpactor has loaded: its own function is read first, so autoloading it later cannot put
-- it back over this one.
function M.install()
  if vim.g.nimble_phpactor_choice then
    return
  end
  vim.cmd("runtime autoload/phpactor/input.vim")
  vim.cmd(CHOICE)
  vim.g.nimble_phpactor_choice = true
end

return M
