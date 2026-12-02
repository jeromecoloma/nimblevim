-- The Presets tab in a real session, driven by typed keys. panel_presets.json starts with git
-- commands on and the outline off, so Minimal has one module to switch on and one extra to switch off.
local t = require("e2e.helper")

t.check("lazy.nvim has nothing left to install", t.wait_lazy(300000))
vim.o.swapfile = false
local modules = require("nimblevim.modules")
local panel = require("nimblevim.panel")
local state = require("nimblevim.state")
local icons = require("nimblevim.ui.icons")
local ON, OFF = vim.pesc(icons.get("mark.on").glyph), vim.pesc(icons.get("mark.off").glyph)
local LANG = vim.pesc(icons.get("file.php").glyph)
local minimal

for _, p in ipairs(require("nimblevim.presets")) do
  if p.name == "Minimal" then
    minimal = vim.deepcopy(p.off)
  end
end
table.sort(minimal)

local function find(pattern)
  for i, line in ipairs(panel.lines()) do
    if line:find(pattern) then
      return i, line
    end
  end
end
local function message()
  return (panel.info() or {}).message or ""
end
local function details()
  return table.concat(panel.details(), "\n")
end
-- nimble.json as the next start leaves it, the way modules.finish_pending does it.
local function after_restart()
  local data = vim.deepcopy(state.read())
  data.modules = data.modules or {}
  for _, id in ipairs(data.off_after_restart or {}) do
    if modules.get(id).default then
      data.modules[id] = false
    else
      data.modules[id] = nil
    end
  end
  data.off_after_restart = nil
  if vim.tbl_isempty(data.modules) then
    data.modules = nil
  end
  return data
end

t.keys(",m")
t.keys("4")
t.check("4 shows Presets", panel.is_open() and panel.info().tab == "presets")
local _, row = find("^    Minimal ")
t.check("Minimal counts 1 on, 21 off", row and row:match("%s1 on, 21 off$") ~= nil, row)
_, row = find("^    Defaults ")
t.check("Defaults counts 1 on, 1 off", row and row:match("%s1 on, 1 off$") ~= nil, row)

t.keys("/minimal<CR>")
t.check("the filter finds Minimal", #panel.lines() == 2, vim.inspect(panel.lines()))
t.keys("<CR>")
t.check("Enter asks first", details():find("Apply Minimal? enter yes, esc no", 1, true) ~= nil, details())
t.check("and lists the outline to switch on", details():find("\n%s*" .. ON .. " Outline sidebar\n") ~= nil, details())
t.check(
  "nothing saved yet",
  vim.deep_equal(state.read().modules, { ["editor.outline"] = false, ["git.fugitive"] = true })
)
t.keys("<CR>")
t.check("the report", message() == "Minimal: 1 on now, 21 off after restart", message())
local want = vim.deepcopy(minimal)
want[#want + 1] = "git.fugitive"
table.sort(want)
t.check(
  "nimble.json: outline back to its default, the rest off after restart",
  vim.deep_equal(state.read(), { modules = { ["git.fugitive"] = true }, off_after_restart = want }),
  vim.inspect(state.read())
)
local expect = {}
for _, id in ipairs(minimal) do
  expect[id] = false
end
t.check("after a restart, only Minimal's switch-offs are saved", vim.deep_equal(after_restart(), { modules = expect }))
t.check("the outline is running now", modules.running("editor.outline") and vim.fn.maparg(" o", "n") ~= "")
t.check("nothing is torn down", modules.running("lang.php"))
_, row = find("^    Minimal ")
t.check("Minimal reads in use", row and row:match("%sin use$") ~= nil, row)

t.keys("1")
t.keys("/blade<CR>")
_, row = find("PHP / Laravel / Blade")
t.check(
  "the Modules tab agrees",
  row
    and row:match("^  " .. OFF .. " " .. LANG .. " PHP / Laravel / Blade%s+restart$") ~= nil
    and require("nimblevim.panel.restart").module_state("lang.php") == "off after restart",
  row
)

t.keys("4")
t.keys("/defaults<CR>")
t.keys("<CR>")
t.check(
  "Defaults lists 20 to switch on",
  #vim.tbl_filter(function(l)
    return l:find("^%s*" .. ON .. " ") and not l:find(" · ", 1, true)
  end, panel.details()) == 20,
  details()
)
t.keys("<CR>")
t.check("the report", message() == "Defaults: 20 on now, 0 off after restart", message())
t.check(
  "only git commands wait to go",
  vim.deep_equal(state.read(), { modules = { ["git.fugitive"] = true }, off_after_restart = { "git.fugitive" } }),
  vim.inspect(state.read())
)
t.check("nimble.json is {} once the pending switch-off is counted", vim.deep_equal(after_restart(), {}))
t.keys("<Esc>")
_, row = find("^    Defaults ")
t.check("Defaults reads in use", row and row:match("%sin use$") ~= nil, row)
t.keys("q")
t.check("q closes", not panel.is_open())
