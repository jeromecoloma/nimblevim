-- editor.jump: s with flash. While it asks, the window's text is dimmed (the cursor's row on its
-- band), what was typed lights up in each match, labels sit on a peach block after it, and the
-- bottom row says what was typed and which keys go where. Every match has a label, so the cursor
-- stays until one is picked or esc. Then S, r and R, Visual S (surround's), and flash's f with ,
-- left to Nimble's keys.
local t = require("e2e.helper")
local p = require("nimblevim.theme.palette")

local ok, pending = t.wait_lazy(300000)
t.check("lazy.nvim has nothing left to install", ok, pending)
t.check(
  "flash.nvim is loaded at start, for its f and t",
  t.wait(3000, function()
    return package.loaded["flash"] ~= nil
  end)
)
vim.o.swapfile = false

local dir = vim.fn.stdpath("cache") .. "/jump"
vim.fn.delete(dir, "rf")
vim.fn.mkdir(dir, "p")
local path = dir .. "/cart.txt"
vim.fn.writefile({
  "class CartService",
  "    /** @var array<int, array{product: Product, quantity: int}> */",
  "    private array $lines = [];",
  "    public function add(Product $product, int $quantity = 1): void",
  "    public function count(): int",
  "        return array_sum(array_column($this->lines, 'quantity'));",
  "    public function subtotal(): int",
  "        $total = 0;",
  "        foreach ($this->lines as $line) {",
}, path)
local buf = t.edit(path)
local sidebar = require("nimblevim.ui.sidebar")
local win = vim.api.nvim_get_current_win()

-- flash's marks in the buffer: { lit = { {lnum, col} }, labels = { ["lnum:col"] = label }, backdrop }.
local function marks()
  local ns = vim.api.nvim_get_namespaces()["flash"]
  local out = { lit = {}, labels = {}, backdrop = 0 }
  for _, m in ipairs(ns and vim.api.nvim_buf_get_extmarks(buf, ns, 0, -1, { details = true }) or {}) do
    local d = m[4]
    if d.hl_group == "FlashBackdrop" then
      out.backdrop = out.backdrop + 1
    elseif d.hl_group == "FlashMatch" or d.hl_group == "FlashCurrent" then
      out.lit[#out.lit + 1] = { m[2] + 1, m[3] }
    elseif d.virt_text then
      out.labels[(m[2] + 1) .. ":" .. m[3]] = d.virt_text[1][1]
    end
  end
  table.sort(out.lit, function(a, b)
    return a[1] == b[1] and a[2] < b[2] or a[1] < b[1]
  end)
  return out
end

-- What shows when each key comes, while flash waits for it: the state the keys before it left.
local seen = {}
vim.on_key(function()
  if sidebar.current() == "jump" then
    local m = marks()
    seen[#seen + 1] = {
      bar = sidebar.text(),
      icon = t.cell(vim.o.lines - 1, 2),
      lit = m.lit,
      labels = m.labels,
      backdrop = m.backdrop,
      dim = t.text_cell(win, 1, 0),
      row = t.text_cell(win, 7, 4),
      typed = t.text_cell(win, 2, 19),
      label = t.text_cell(win, 2, 22),
    }
  end
end, vim.api.nvim_create_namespace("e2e.jump"))

local J = require("nimblevim.ui.icons").get("ui.jump").glyph
local function at(row, col)
  local pos = vim.api.nvim_win_get_cursor(0)
  return pos[1] == row and (col == nil or pos[2] == col), vim.inspect(pos)
end
local function line(n)
  return vim.api.nvim_buf_get_lines(0, n - 1, n, false)[1]
end

vim.api.nvim_win_set_cursor(0, { 7, 32 })
t.keys("sint<Esc>")
t.check("s asks with the bottom row", #seen == 4, #seen)
t.check(
  "first saying where it goes, after the jump icon",
  seen[1].bar:match("^  " .. J .. " Jump +esc stay here  $") ~= nil
    and vim.api.nvim_strwidth(seen[1].bar) == vim.o.columns,
  seen[1].bar
)
t.check(
  "the icon muted, in the third cell",
  seen[1].icon and seen[1].icon.char == J and seen[1].icon.fg == t.hex("NimbleIconMuted"),
  vim.inspect(seen[1].icon)
)
t.check("the window is dimmed from the start", seen[1].backdrop > 0, seen[1].backdrop)
t.check(
  "then what was typed, the matches and the labels of the nearest",
  seen[3].bar:match("^  " .. J .. " Jump  in +9 matches    %S %S %S jump there    esc stay here  $") ~= nil,
  seen[3].bar
)
local s = seen[4]
t.check(
  "a third character narrows the matches",
  s.bar:match("^  " .. J .. " Jump  int +5 matches    %S %S %S jump there    esc stay here  $") ~= nil,
  s.bar
)
t.check(
  "what was typed lights up in each match, both ways",
  vim.deep_equal(s.lit, { { 2, 19 }, { 2, 58 }, { 4, 42 }, { 5, 29 }, { 7, 32 } }),
  vim.inspect(s.lit)
)
local near = vim.split(s.bar:match("    (%S %S %S) jump there") or "", " ")
t.check(
  "the row names the labels of the nearest matches, not the one under the cursor",
  near[1] == s.labels["5:32"] and near[2] == s.labels["4:45"] and near[3] == s.labels["2:61"],
  vim.inspect({ near, s.labels })
)

-- The colours, as drawn.
local function hl(name)
  return vim.api.nvim_get_hl(0, { name = name, link = false })
end
local function hex(n)
  return n and ("#%06x"):format(n)
end
t.check("the text muted on the editor's background", s.dim.fg == p.muted and s.dim.bg == p.bg, vim.inspect(s.dim))
t.check("the cursor's row muted on its band", s.row.fg == p.muted and s.row.bg == p.band, vim.inspect(s.row))
t.check("what was typed bright and bold", s.typed.fg == p.fg_bright and s.typed.bold, vim.inspect(s.typed))
t.check(
  "labels dark on peach, bold",
  s.label.char == s.labels["2:22"] and s.label.fg == p.bg_deep and s.label.bg == p.param and s.label.bold,
  vim.inspect(s.label)
)
t.check("the dim hides any block under it", hl("FlashBackdrop").nocombine and hex(hl("FlashBackdrop").bg) == p.bg)
t.check(
  "the row's keys: labels peach, esc in the key colour",
  hex(hl("NimbleJumpLabel").fg) == p.param and hex(hl("NimbleKey").fg) == p.type
)

t.check("esc stays", at(7, 32))
t.check("and takes the row away", sidebar.current() ~= "jump", sidebar.current())
local ns = vim.api.nvim_get_namespaces()["nimblevim.jump"]
t.check("and the cursor's row", #vim.api.nvim_buf_get_extmarks(buf, ns, 0, -1, {}) == 0)
t.check("and the dim", marks().backdrop == 0)

t.keys("sint" .. s.labels["2:22"])
t.check("a label back up the screen jumps there", at(2, 19))
seen = {}
t.keys("sforeach<Esc>")
local label = seen[#seen].labels["9:15"]
t.check(
  "one match, with its label",
  label
    and seen[#seen].bar:match("^  " .. J .. " Jump  foreach +1 match    " .. label .. " jump there    esc stay here  $"),
  seen[#seen].bar
)
t.keys("sforeach" .. label)
t.check("and down the screen", at(9, 8))

-- After an operator s goes up to the match, its first character included.
vim.api.nvim_win_set_cursor(0, { 1, 0 })
seen = {}
t.keys("gUsrtS<Esc>")
label = seen[#seen].labels["1:11"]
t.keys("gUsrtS" .. label)
t.check("gU then s uppercases up to the match", line(1) == "CLASS CARtService", line(1))

-- r after an operator acts on text elsewhere, then comes back.
vim.api.nvim_win_set_cursor(0, { 8, 8 })
seen = {}
t.keys("yrsubt<Esc>")
t.check(
  "r asks with its own row",
  seen[#seen].bar:match("^  " .. J .. " Remote  subt +1 match    %S act there") ~= nil,
  seen[#seen].bar
)
label = seen[#seen].labels["7:24"]
-- flash takes the operator up again on a later turn, through nvim_input, which nothing reads while
-- the test runs: it is typed here, with the motion after it.
local input = vim.api.nvim_input
vim.api.nvim_input = function(keys)
  vim.api.nvim_input = input
  vim.api.nvim_feedkeys(keys .. "iw", "mx", false)
  return #keys
end
t.keys("yrsubt" .. label)
t.check(
  "y then r yanks the word there",
  t.wait(2000, function()
    return vim.fn.getreg('"') == "subtotal"
  end),
  vim.fn.getreg('"')
)
t.check(
  "and comes back",
  t.wait(2000, function()
    return at(8, 8)
  end),
  vim.inspect(vim.api.nvim_win_get_cursor(0))
)

-- R searches, then selects a syntax node around a match.
local lua = dir .. "/sum.lua"
vim.fn.writefile({ "local total = add(price, 1)" }, lua)
buf = t.edit(lua)
vim.api.nvim_win_set_cursor(0, { 1, 0 })
seen = {}
t.keys("vRpri<Esc>")
-- The label after the name: the other nodes around the match end further on.
label = seen[#seen].labels["1:23"]
t.check(
  "R asks with its own row",
  label and seen[#seen].bar:match("^  " .. J .. " Select  pri +1 match    %S %S %S select    esc stay here  $"),
  seen[#seen].bar
)
t.keys("vRpri" .. label .. "y")
t.check("Visual R selects a node around the match", vim.fn.getreg('"') == "price", vim.fn.getreg('"'))

-- S selects the syntax node under the cursor; enter takes the one it starts on.
vim.api.nvim_win_set_cursor(0, { 1, 18 })
t.keys("S<CR>y")
t.check("S selects a syntax node", vim.fn.getreg('"') == "price", vim.fn.getreg('"'))
vim.api.nvim_win_set_cursor(0, { 1, 18 })
t.keys("viwS'")
t.check("Visual S still surrounds", line(1) == "local total = add('price', 1)", line(1))

-- flash's f: the stops in the label colours, f again goes on. The waits let flash's own scheduled
-- resets run, as they do between keys typed by hand.
vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "a-b-c-d" })
vim.api.nvim_win_set_cursor(0, { 1, 0 })
vim.wait(100)
t.keys("f-")
t.check("f goes to the character", at(1, 1))
local stop = t.text_cell(vim.api.nvim_get_current_win(), 1, 5)
t.check("its other stops dark on peach", stop.fg == p.bg_deep and stop.bg == p.param, vim.inspect(stop))
vim.wait(100)
t.keys("f")
t.check("f again goes on", at(1, 3))
t.keys("<Esc>")

-- , stays Nimble's: nothing is set on , alone, and ,m opens the panel. ;; still adds a ;.
for _, mode in ipairs({ "n", "x", "o" }) do
  t.check(", is not mapped in mode " .. mode, vim.fn.maparg(",", mode) == "", vim.fn.maparg(",", mode))
end
local panel = require("nimblevim.panel")
t.keys(",m")
t.check(",m opens the panel at once", panel.is_open())
panel.close()
t.keys("A;;")
t.check("Insert ;; still adds ; at the end of the line", line(1) == "a-b-c-d;" and vim.fn.mode() == "n", line(1))
