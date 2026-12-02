-- editor.jump: while leap asks for the pair and the label, the window's text is dimmed, the typed
-- pair lights up in each match, labels sit on a constant block after it, and the bottom row says
-- what was typed and which keys go where. Every match has a label, so the cursor stays until one is
-- picked or esc.
local t = require("e2e.helper")
local p = require("nimblevim.theme.palette")

local ok, pending = t.wait_lazy(300000)
t.check("lazy.nvim has nothing left to install", ok, pending)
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

-- What shows at each redraw while leap waits for a key; the last one before the label is the pair's.
-- Loaded first, so editor.jump's own handler runs before this one, and its colours (lazy.nvim's
-- LazyLoad comes on the next turn of the event loop) are set.
require("leap")
vim.wait(200)
local seen = {}
vim.api.nvim_create_autocmd("User", {
  pattern = "LeapRedraw",
  callback = function()
    local ns = vim.api.nvim_get_namespaces()["nimblevim.jump"]
    local marks = ns and vim.api.nvim_buf_get_extmarks(buf, ns, 0, -1, { details = true }) or {}
    local dim, lit = 0, {}
    for _, m in ipairs(marks) do
      if m[4].hl_group == "NimbleJumpDim" then
        dim = dim + 1
      elseif m[4].hl_group == "LeapMatch" then
        lit[#lit + 1] = { m[2] + 1, m[3] }
      end
    end
    local icon = t.cell(vim.o.lines - 1, 2)
    seen[#seen + 1] = { bar = sidebar.text(), owner = sidebar.current(), dim = dim, lit = lit, icon = icon }
  end,
})

vim.api.nvim_win_set_cursor(0, { 7, 32 })
t.keys("Sin<Esc>")
t.check("S asks with the bottom row", #seen > 0 and seen[1].owner == "jump", vim.inspect(seen[1]))
local jump_icon = require("nimblevim.ui.icons").get("ui.jump")
local J = jump_icon.glyph
t.check(
  "first saying where it goes, after the jump icon",
  seen[1].bar:match("^  " .. J .. " Jump back +esc stay here  $") ~= nil
    and vim.api.nvim_strwidth(seen[1].bar) == vim.o.columns,
  seen[1].bar
)
t.check(
  "the icon muted, in the third cell",
  seen[1].icon and seen[1].icon.char == J and seen[1].icon.fg == t.hex("NimbleIconMuted"),
  vim.inspect(seen[1].icon)
)
t.check("the window is dimmed from the start", seen[1].dim > 0, seen[1].dim)
local last = seen[#seen]
t.check(
  "then the pair, the matches and the labels of the nearest",
  last.bar:match("^  " .. J .. " Jump back  in +6 more matches    s f n jump there    esc stay here  $") ~= nil,
  last.bar
)
table.sort(last.lit, function(a, b)
  return a[1] == b[1] and a[2] < b[2] or a[1] < b[1]
end)
t.check(
  "the pair lights up in each match behind the cursor, and under it",
  vim.deep_equal(last.lit, { { 2, 19 }, { 2, 58 }, { 3, 20 }, { 4, 42 }, { 5, 29 }, { 6, 46 }, { 7, 32 } }),
  vim.inspect(last.lit)
)
local function at(row, col)
  local pos = vim.api.nvim_win_get_cursor(0)
  return pos[1] == row and (col == nil or pos[2] == col), vim.inspect(pos)
end
t.check("esc stays", at(7, 32))
t.check("and takes the row away", sidebar.current() ~= "jump", sidebar.current())
local ns = vim.api.nvim_get_namespaces()["nimblevim.jump"]
t.check("and the dim", #vim.api.nvim_buf_get_extmarks(buf, ns, 0, -1, {}) == 0)

t.keys("Sins")
t.check("s, the nearest label, jumps there", at(6, 46))
vim.api.nvim_win_set_cursor(0, { 7, 32 })
t.keys("Sin/")
t.check("/, the sixth, the furthest back", at(2, 19))
seen = {}
t.keys("sfo<Esc>")
t.check(
  "s says Jump, and one match",
  seen[#seen].bar:match("^  " .. J .. " Jump  fo +1 more match    s jump there    esc stay here  $") ~= nil,
  seen[#seen].bar
)
t.keys("sfos")
t.check("one match still takes its label", at(9))

-- The colours, as drawn.
local function hl(name)
  return vim.api.nvim_get_hl(0, { name = name, link = false })
end
local function hex(n)
  return n and ("#%06x"):format(n)
end
local label, match, dim = hl("LeapLabel"), hl("LeapMatch"), hl("NimbleJumpDim")
t.check("labels on the constant colour", hex(label.bg) == p.constant and hex(label.fg) == p.bg and label.bold)
t.check("the pair bright and bold", hex(match.fg) == p.fg_bright and match.bold)
t.check("the rest muted", hex(dim.fg) == p.muted and dim.nocombine)
t.check(
  "the row's keys: labels constant, esc in the key colour",
  hex(hl("NimbleJumpLabel").fg) == p.constant and hex(hl("NimbleKey").fg) == p.type
)
