-- Run with: make test
-- The windows under the line from util/lsp.lua: the docs as the hover and details boxes show them,
-- and the error popup with its keys, under nvim --clean.
local root = vim.fn.getcwd()
vim.opt.rtp:prepend(root)
vim.g.mapleader = " "

local function check(name, ok, detail)
  if not ok then
    io.stderr:write("FAIL " .. name .. (detail and (": " .. tostring(detail)) or "") .. "\n")
    os.exit(1)
  end
  io.stdout:write("ok   " .. name .. "\n")
end

local lsp = require("nimblevim.util.lsp")
vim.cmd.colorscheme("nimble")

local function text(lines)
  return vim.tbl_map(function(chunks)
    return table.concat(vim.tbl_map(function(c)
      return c[1]
    end, chunks))
  end, lines)
end
local function same(a, b)
  return vim.deep_equal(a, b), vim.inspect(a)
end

-- Intelephense's docs for a property, as a completion item carries them.
local property = {
  "__App\\\\Models\\\\Product::$price__",
  "",
  "```php",
  "<?php",
  "public int $price;",
  "```",
  "",
  "_@var_ `int $price`",
}
local docs = lsp.docs(property)
check(
  "details: title without its namespace, code without <?php or ;, the tag",
  same(text(docs), { "Product::$price", "", "public int $price", "", "@var  int  $price" })
)
check("the title is bright and bold", docs[1][1][2] == "NimbleFrameTitle")
check(
  "the tag is a keyword, then type and name",
  same(
    vim.tbl_map(function(c)
      return c[2]
    end, docs[5]),
    { "@keyword", nil, "@type", nil, "@variable.parameter" }
  )
)

-- A function's hover: no title, the signature without "{ }", the text, tags in aligned columns.
local fn = {
  "__redirect__",
  "",
  "```php",
  "<?php",
  "function redirect($to = null, $status = 302) { }",
  "```",
  "",
  "Get an *instance* of the `redirector`.",
  "",
  "_@param_ `string|null $to`",
  "",
  "_@param_ `int $status`",
  "",
  "_@return_ `\\Illuminate\\Routing\\Redirector`",
}
check(
  "hover: signature, text, then the tags in columns",
  same(text(lsp.docs(fn, { title = false })), {
    "function redirect($to = null, $status = 302)",
    "",
    "Get an instance of the redirector.",
    "",
    "@param  string|null  $to",
    "@param  int          $status",
    "@return  \\Illuminate\\Routing\\Redirector",
  })
)
check("prose is bright", lsp.docs(fn, { title = false })[3][1][2] == "NimbleFrameText")

local buf = vim.api.nvim_create_buf(false, true)
local ns = vim.api.nvim_create_namespace("test")
local width = lsp.put_docs(buf, ns, docs, 2)
check("put_docs pads each line and returns the text width", width == 17, width)
check("the padded line", vim.api.nvim_buf_get_lines(buf, 2, 3, false)[1] == "  public int $price")

-- The error popup: under the line, its text under the problem, header, message and key row.
vim.o.columns, vim.o.lines = 150, 42
local file = vim.api.nvim_get_current_buf()
vim.api.nvim_buf_set_lines(file, 0, -1, false, {
  "one",
  "        'subtotal' => Money::format(1),",
  "three",
  "four",
})
local dns = vim.api.nvim_create_namespace("test.diagnostics")
vim.diagnostic.set(dns, file, {
  {
    lnum = 1,
    col = 22,
    end_col = 27,
    message = "Undefined type 'App\\Http\\Controllers\\Money'.",
    severity = vim.diagnostic.severity.ERROR,
    source = "intelephense",
    code = "P1009",
  },
  { lnum = 3, col = 0, message = "a warning", severity = vim.diagnostic.severity.WARN },
})
vim.api.nvim_win_set_cursor(0, { 2, 0 })

-- The popup, not the one-cell joins on its border.
local function popup()
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    local c = vim.api.nvim_win_get_config(win)
    if c.relative ~= "" and c.width > 1 then
      return win, vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(win), 0, -1, false)
    end
  end
end

lsp.diagnostic_popup()
local win, lines = popup()
check("space d opens the popup", win ~= nil)
local pos = vim.api.nvim_win_get_position(win)
local text_col = vim.fn.screenpos(0, 2, 23).col - 1
check("under the line", pos[1] == vim.fn.screenpos(0, 2, 1).row, vim.inspect(pos))
check("its text lined up with the problem", pos[2] + 3 == text_col, pos[2] .. " " .. text_col)
local icons = require("nimblevim.ui.icons")
local error_icon = icons.get("diagnostic.error")
check(
  "header: severity's icon and name left, source and code right",
  vim.startswith(lines[1], "  " .. error_icon.glyph .. " Error")
    and lines[1]:sub(#error_icon.glyph + 4):match("^Error%s+intelephense P1009%s*$") ~= nil,
  lines[1]
)
local function hl_at(w, row, byte)
  for _, m in ipairs(vim.api.nvim_buf_get_extmarks(vim.api.nvim_win_get_buf(w), -1, { row, 0 }, { row, -1 }, {
    details = true,
  })) do
    if m[3] <= byte and byte < (m[4].end_col or m[3]) and m[4].hl_group then
      return m[4].hl_group
    end
  end
end
check("the icon in the error colour", hl_at(win, 0, 2) == "NimbleIconRed", hl_at(win, 0, 2))
check("the name in the error colour, bold", hl_at(win, 0, #error_icon.glyph + 3) == "NimbleFrameError")
check("a blank row, then the message", lines[2] == "" and lines[3]:find("Undefined type", 1, true) == 3, lines[3])
check("width: the message, the padding and the drawn room", vim.api.nvim_win_get_width(win) == 44 + 4 + 3)
check("a rule above the keys", lines[4] ~= "" and lines[4]:gsub("─", "") == "", lines[4])
check(
  "keys: next and previous, esc close at the right",
  lines[5]:match("^  %]d next    %[d previous%s+esc close%s*$") ~= nil,
  lines[5]
)
check("Esc on the file closes it", vim.fn.maparg("<Esc>", "n", false, true).buffer == 1)
vim.fn.maparg("<Esc>", "n", false, true).callback()
check("closed", popup() == nil)
check("and Esc is the file's own again", vim.fn.maparg("<Esc>", "n", false, true).buffer ~= 1)

vim.api.nvim_win_set_cursor(0, { 2, 22 })
lsp.diagnostic_jump(1)
win, lines = popup()
check("]d goes to the next one", vim.api.nvim_win_get_cursor(0)[1] == 4)
check(
  "and opens its popup, with the warning icon",
  lines and vim.startswith(lines[1], "  " .. icons.get("diagnostic.warning").glyph .. " Warning"),
  lines and lines[1]
)
check("in the warning colour", hl_at(win, 0, 2) == "NimbleIconAmber", hl_at(win, 0, 2))
lsp.diagnostic_popup()
check("again: go into it", vim.api.nvim_get_current_win() == win)
lsp.diagnostic_jump(-1)
win, lines = popup()
check("[d from inside goes back to the file and the previous one", vim.api.nvim_get_current_win() ~= win)
check(
  "its popup",
  lines and vim.startswith(lines[1], "  " .. error_icon.glyph .. " Error") and vim.api.nvim_win_get_cursor(0)[2] == 22
)
