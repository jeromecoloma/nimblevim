-- The outline sidebar: the symbols of the file in the editor, from its language server (Markdown
-- headings from the file itself), in a column on the right. Each symbol has its kind's icon, and its
-- kind as a word on the right. The symbol under the editor's cursor carries the leaf bar.
local M = {
  id = "editor.outline",
  name = "Outline sidebar",
  group = "Editor",
  default = true,
  keys = {
    { "n", "<leader>o", "<cmd>Outline<cr>", desc = "Outline sidebar" },
  },
}

M.width = 40
M.filetype = "Outline"
local PAD = 3

local ns = vim.api.nvim_create_namespace("nimblevim.outline")
local here_ns = vim.api.nvim_create_namespace("nimblevim.outline.here")
local group = vim.api.nvim_create_augroup("nimblevim.outline", { clear = true })

-- One outline per tab page: { win, buf, source, source_win, rows, symbols (nil while asked, false
-- when nothing can tell them), folded = { [buf] = { [key] = true } } }
local tabs = {}

-- Symbols that only group others: drawn as a heading, their children at the left edge.
local HEADING = { Namespace = true, Module = true, Package = true }
-- Kinds whose local variables are left out.
local BODY = { Function = true, Method = true, Constructor = true }

-- Type names keep the type colour; other names are plain, their icon carries the kind's colour.
local NAME_HL = {
  Class = "NimbleOutlineType",
  Interface = "NimbleOutlineType",
  Struct = "NimbleOutlineType",
  Enum = "NimbleOutlineType",
  TypeParameter = "NimbleOutlineType",
}

local icons = require("nimblevim.ui.icons")

-- A symbol kind's icon; Markdown headings ("h2") take the heading icons, the deeper ones level 3's.
local function kind_icon(kind)
  local level = tonumber(kind:match("^h(%d)$"))
  if level then
    return icons.get("markdown.heading_" .. math.min(level, 3))
  end
  return icons.kind(kind)
end

local KEYROW = {
  { "<CR>", "go to" },
  { "o", "peek" },
  { "<Tab>", "fold" },
  { "q", "close" },
  { "?", "all keys", right = true },
}
-- While the outline shows and another window has focus, as drawn: its main keys.
local OPEN_KEYROW = {
  { "<CR>", "jump" },
  { "<Tab>", "fold" },
  { "?", "all keys", right = true },
}

local function state()
  local tab = vim.api.nvim_get_current_tabpage()
  tabs[tab] = tabs[tab] or { folded = {} }
  return tabs[tab]
end

local function valid(win)
  return win and vim.api.nvim_win_is_valid(win)
end

local function is_outline(buf)
  return vim.bo[buf].filetype == M.filetype
end

-- A window that can be outlined: a normal window on a file.
local function is_source(win)
  local buf = vim.api.nvim_win_get_buf(win)
  return vim.api.nvim_win_get_config(win).relative == ""
    and vim.bo[buf].buftype == ""
    and not is_outline(buf)
    and vim.bo[buf].filetype ~= "neo-tree"
end

local function kind_name(kind)
  return type(kind) == "string" and kind or vim.lsp.protocol.SymbolKind[kind] or "Symbol"
end

-- "TypeParameter" -> "type parameter"
local function kind_word(kind)
  return (kind:gsub("(%l)(%u)", "%1 %2"):lower())
end

-- Symbols -------------------------------------------------------------------------------------

-- A symbol: { name, kind, range = { srow, scol, erow, ecol }, at = { row, col }, children },
-- rows and byte columns 0-based.
local function position(buf, pos, encoding)
  local line = vim.api.nvim_buf_get_lines(buf, pos.line, pos.line + 1, false)[1]
  if not line then
    return pos.line, 0
  end
  local ok, col = pcall(vim.str_byteindex, line, encoding or "utf-16", pos.character, false)
  return pos.line, ok and col or math.min(pos.character, #line)
end

local function make(buf, item, range, at, encoding)
  local srow, scol = position(buf, range.start, encoding)
  local erow, ecol = position(buf, range["end"], encoding)
  local arow, acol = position(buf, at.start, encoding)
  return {
    name = (item.name or ""):gsub("\n.*", ""),
    kind = kind_name(item.kind),
    range = { srow, scol, erow, ecol },
    at = { arow, acol },
    children = {},
  }
end

local function before(a, b)
  return a[1] < b[1] or (a[1] == b[1] and a[2] <= b[2])
end

local function contains(outer, inner)
  return before({ outer.range[1], outer.range[2] }, { inner.range[1], inner.range[2] })
    and before({ inner.range[3], inner.range[4] }, { outer.range[3], outer.range[4] })
end

local function sort(list)
  table.sort(list, function(a, b)
    return a.range[1] < b.range[1] or (a.range[1] == b.range[1] and a.range[2] < b.range[2])
  end)
  for _, s in ipairs(list) do
    sort(s.children)
  end
  return list
end

-- DocumentSymbol trees as they come; SymbolInformation lists nested by range.
local function normalize(buf, result, encoding)
  local out = {}
  if type(result) ~= "table" or #result == 0 then
    return out
  end
  if result[1].location then
    local flat = {}
    for _, item in ipairs(result) do
      flat[#flat + 1] = make(buf, item, item.location.range, item.location.range, encoding)
    end
    sort(flat)
    local stack = {}
    for _, s in ipairs(flat) do
      while #stack > 0 and not contains(stack[#stack], s) do
        stack[#stack] = nil
      end
      table.insert(#stack > 0 and stack[#stack].children or out, s)
      stack[#stack + 1] = s
    end
    return out
  end
  local function walk(items, into)
    for _, item in ipairs(items) do
      local s = make(buf, item, item.range, item.selectionRange or item.range, encoding)
      into[#into + 1] = s
      walk(item.children or {}, s.children)
    end
  end
  walk(result, out)
  return sort(out)
end

-- The local variables of functions are not part of the outline.
local function drop_locals(list, parent)
  return vim.tbl_filter(function(s)
    s.children = drop_locals(s.children, s)
    return not (parent and BODY[parent.kind] and s.kind == "Variable")
  end, list)
end

-- Markdown headings, outside fenced code, nested by level.
local function headings(buf)
  local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
  local out, stack, fence = {}, {}, nil
  for i, line in ipairs(lines) do
    local mark = line:match("^%s*(```+)") or line:match("^%s*(~~~+)")
    if mark then
      if not fence then
        fence = mark:sub(1, 1)
      elseif mark:sub(1, 1) == fence then
        fence = nil
      end
    elseif not fence then
      local hashes, text = line:match("^(#+)%s+(.-)%s*#*%s*$")
      if hashes and #hashes <= 6 then
        local level = #hashes
        local s = {
          name = text,
          kind = "h" .. level,
          level = level,
          range = { i - 1, 0, #lines - 1, 0 },
          at = { i - 1, 0 },
          children = {},
        }
        while #stack > 0 and stack[#stack].level >= level do
          stack[#stack].range[3] = i - 2
          stack[#stack] = nil
        end
        table.insert(#stack > 0 and stack[#stack].children or out, s)
        stack[#stack + 1] = s
      end
    end
  end
  return out
end

-- Calls done(symbols) with the buffer's symbols, or done(nil) when nothing can tell them.
local function fetch(buf, done)
  if vim.bo[buf].filetype == "markdown" then
    return done(headings(buf))
  end
  local clients = vim.lsp.get_clients({ bufnr = buf, method = "textDocument/documentSymbol" })
  if #clients == 0 then
    return done(nil)
  end
  local params = { textDocument = vim.lsp.util.make_text_document_params(buf) }
  vim.lsp.buf_request_all(buf, "textDocument/documentSymbol", params, function(results)
    for _, client in ipairs(clients) do
      local res = results[client.id]
      if res and not res.err and type(res.result) == "table" and #res.result > 0 then
        return done(drop_locals(normalize(buf, res.result, client.offset_encoding)))
      end
    end
    done({})
  end)
end

-- Drawing -------------------------------------------------------------------------------------

local function key_of(path)
  return table.concat(path, "\0")
end

-- The visible rows, in order: { symbol, depth, heading, parent (row), key }.
local function rows_of(st, symbols)
  local rows = {}
  local folded = st.folded[st.source] or {}
  local function add(list, depth, path, parent)
    for _, s in ipairs(list) do
      local p = vim.list_extend(vim.deepcopy(path), { s.name })
      local heading = depth == 0 and HEADING[s.kind] or false
      local row = { symbol = s, depth = depth, heading = heading, parent = parent, key = key_of(p) }
      rows[#rows + 1] = row
      if heading then
        add(s.children, depth, p, row)
      elseif not folded[row.key] then
        add(s.children, depth + 1, p, row)
      end
    end
  end
  add(symbols or {}, 0, {}, nil)
  return rows
end

local function set_lines(buf, lines)
  vim.bo[buf].modifiable = true
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].modifiable = false
end

-- The first buffer line of the symbol rows.
local FIRST = 1

local function mark_here(st)
  if not (st.buf and vim.api.nvim_buf_is_valid(st.buf)) then
    return
  end
  vim.api.nvim_buf_clear_namespace(st.buf, here_ns, 0, -1)
  st.here = nil
  local src = st.source_win
  if not (st.rows and valid(src) and vim.api.nvim_win_get_buf(src) == st.source) then
    return
  end
  local cur = vim.api.nvim_win_get_cursor(src)
  local pos = { cur[1] - 1, cur[2] }
  local index
  for i, row in ipairs(st.rows) do
    local r = row.symbol.range
    if not row.heading and before({ r[1], r[2] }, pos) and before(pos, { r[3], r[4] }) then
      index = i
    end
  end
  local place = st.place and st.symbols ~= nil
  if st.symbols ~= nil then
    st.place = nil
  end
  if not index then
    -- No symbol holds the cursor: the outline's cursor goes to the nearest one after it, or the
    -- first, rather than the title row.
    if valid(st.win) and #st.rows > 0 and (place or vim.api.nvim_get_current_win() ~= st.win) then
      local near
      for i, row in ipairs(st.rows) do
        local r = row.symbol.range
        if before(pos, r) and (not near or not before(st.rows[near].symbol.range, r)) then
          near = i
        end
      end
      vim.api.nvim_win_set_cursor(st.win, { FIRST + (near or 1), 0 })
    end
    return
  end
  st.here = index
  local row = st.rows[index]
  local lnum = FIRST + index - 1
  local focused = vim.api.nvim_get_current_win() == st.win
  if not focused then
    vim.api.nvim_buf_set_extmark(st.buf, here_ns, lnum, 0, {
      end_row = lnum + 1,
      hl_group = "NimbleHereLine",
      hl_eol = true,
      priority = 10,
    })
  end
  vim.api.nvim_buf_set_extmark(st.buf, here_ns, lnum, row.name_col, {
    end_col = row.name_end,
    hl_group = "NimbleHereName",
    priority = 300,
  })
  vim.api.nvim_buf_set_extmark(st.buf, here_ns, lnum, 0, {
    virt_text = { { "▎", "NimbleHere" } },
    virt_text_pos = "overlay",
    virt_text_win_col = 0,
    hl_mode = "combine",
    priority = 10000,
  })
  -- Just opened, the cursor starts on that row too, even with focus in the outline.
  if valid(st.win) and (place or not focused) then
    vim.api.nvim_win_set_cursor(st.win, { lnum + 1, 0 })
  end
end

local function render(st)
  local buf = st.buf
  if not (buf and vim.api.nvim_buf_is_valid(buf)) then
    return
  end
  local name = st.source and vim.api.nvim_buf_is_valid(st.source) and vim.api.nvim_buf_get_name(st.source) or ""
  local title_icon = icons.chunk("ui.outline")
  local lines = { (" "):rep(PAD) .. title_icon[1] .. "Outline" }
  local marks = { { 0, PAD, PAD + #title_icon[1], title_icon[2] } }
  st.rows = st.symbols and rows_of(st, st.symbols) or nil
  for _, row in ipairs(st.rows or {}) do
    local s = row.symbol
    local lead = (" "):rep(PAD + 2 * row.depth)
    local text
    if row.heading then
      text = lead
    elseif #s.children > 0 then
      local open = not (st.folded[st.source] or {})[row.key]
      local chevron = icons.chunk(open and "chevron.open" or "chevron.closed")
      marks[#marks + 1] = { #lines, #lead, #lead + #chevron[1], chevron[2] }
      text = lead .. chevron[1]
    else
      text = lead .. "  "
    end
    local icon = icons.chunk(kind_icon(s.kind))
    marks[#marks + 1] = { #lines, #text, #text + #icon[1], icon[2] }
    text = text .. icon[1]
    row.name_col, row.name_end = #text, #text + #s.name
    marks[#marks + 1] = {
      #lines,
      row.name_col,
      row.name_end,
      row.heading and "NimbleOutlineName" or (NAME_HL[s.kind] or "NimbleOutlineName"),
    }
    lines[#lines + 1] = text .. s.name
  end
  if st.symbols == false then
    lines[#lines + 1] = (" "):rep(PAD) .. "No symbols for this file"
    marks[#marks + 1] = { #lines - 1, PAD, #lines[#lines], "NimbleListMeta" }
  end
  set_lines(buf, lines)
  vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
  local title_col = PAD + #title_icon[1]
  vim.api.nvim_buf_set_extmark(buf, ns, 0, title_col, { end_col = title_col + #"Outline", hl_group = "NimbleListTitle" })
  vim.api.nvim_buf_set_extmark(buf, ns, 0, 0, {
    virt_text = { { vim.fn.fnamemodify(name, ":t"), "NimbleListMeta" }, { (" "):rep(PAD) } },
    virt_text_pos = "right_align",
    hl_mode = "combine",
    virt_lines = { { { "", "NimbleList" } } },
  })
  for _, m in ipairs(marks) do
    vim.api.nvim_buf_set_extmark(buf, ns, m[1], m[2], { end_col = m[3], hl_group = m[4], priority = 200 })
  end
  for i, row in ipairs(st.rows or {}) do
    vim.api.nvim_buf_set_extmark(buf, ns, FIRST + i - 1, 0, {
      virt_text = { { kind_word(row.symbol.kind), "NimbleListMeta" }, { (" "):rep(PAD) } },
      virt_text_pos = "right_align",
      hl_mode = "combine",
      virt_lines = row.heading and { { { "", "NimbleList" } } } or nil,
    })
  end
  mark_here(st)
end

local function update(st)
  local buf = st.source
  if not (buf and vim.api.nvim_buf_is_valid(buf)) then
    st.symbols = nil
    return render(st)
  end
  fetch(buf, function(symbols)
    if st.source ~= buf or not vim.api.nvim_buf_is_valid(buf) then
      return
    end
    st.symbols = symbols or false
    render(st)
  end)
end

local function later(st, delay)
  if st.timer then
    st.timer:stop()
  else
    st.timer = vim.uv.new_timer()
  end
  st.timer:start(
    delay or 200,
    0,
    vim.schedule_wrap(function()
      if valid(st.win) then
        update(st)
      end
    end)
  )
end

-- Keys ----------------------------------------------------------------------------------------

local function row_at_cursor(st)
  local lnum = vim.api.nvim_win_get_cursor(st.win)[1] - 1
  return st.rows and st.rows[lnum - FIRST + 1], lnum
end

local function go(stay)
  local st = state()
  local row = row_at_cursor(st)
  if not (row and valid(st.source_win)) then
    return
  end
  local at = row.symbol.at
  vim.api.nvim_win_set_cursor(st.source_win, { at[1] + 1, at[2] })
  vim.api.nvim_win_call(st.source_win, function()
    vim.cmd("normal! zvzz")
  end)
  if not stay then
    vim.api.nvim_set_current_win(st.source_win)
  end
  mark_here(st)
end

local function fold()
  local st = state()
  local row = row_at_cursor(st)
  if not row then
    return
  end
  if #row.symbol.children == 0 or row.heading then
    row = row.parent
  end
  if not row or row.heading then
    return
  end
  st.folded[st.source] = st.folded[st.source] or {}
  local folded = st.folded[st.source]
  folded[row.key] = not folded[row.key] or nil
  render(st)
  for i, r in ipairs(st.rows or {}) do
    if r.key == row.key then
      vim.api.nvim_win_set_cursor(st.win, { FIRST + i, 0 })
    end
  end
end

local function all_keys()
  local frame = require("nimblevim.ui.frame")
  local label = require("nimblevim.panel.ui").label
  local body = {}
  for _, k in ipairs({
    { "<CR>", "go to the symbol" },
    { "o", "show the symbol, stay here" },
    { "<Tab>", "fold or unfold" },
    { "za", "fold or unfold" },
    { "q", "close" },
  }) do
    local key = label(k[1])
    body[#body + 1] =
      { { key, "NimbleKey" }, { (" "):rep(8 - vim.fn.strdisplaywidth(key)) }, { k[2], "NimbleKeyLabel" } }
  end
  local f = frame.open({ width = 40, body_height = #body, title = "Outline keys", body = body, enter = true })
  f:map("q", function()
    f:close()
  end)
  f:map("<Esc>", function()
    f:close()
  end)
end

-- Window --------------------------------------------------------------------------------------

local WINHL = table.concat({
  "Normal:NimbleList",
  "NormalNC:NimbleList",
  "EndOfBuffer:NimbleList",
  "WinBar:NimbleList",
  "WinBarNC:NimbleList",
  "WinSeparator:NimbleList",
  "CursorLine:Visual",
}, ",")

local function new_buffer()
  local buf = vim.api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = "wipe"
  vim.bo[buf].swapfile = false
  vim.bo[buf].modifiable = false
  vim.b[buf].miniindentscope_disable = true
  vim.bo[buf].filetype = M.filetype
  local function map(lhs, fn)
    vim.keymap.set("n", lhs, fn, { buffer = buf, nowait = true, silent = true })
  end
  map("<CR>", function()
    go(false)
  end)
  map("o", function()
    go(true)
  end)
  map("<Tab>", fold)
  map("za", fold)
  map("q", M.close)
  map("<Esc>", M.close)
  map("?", all_keys)
  return buf
end

function M.is_open()
  return valid(state().win)
end

function M.win()
  return M.is_open() and state().win or nil
end

-- Opens the outline of the current window's file; focus moves into it unless stay is true.
function M.open(stay)
  local st = state()
  if valid(st.win) then
    if not stay then
      vim.api.nvim_set_current_win(st.win)
    end
    return
  end
  local cur = vim.api.nvim_get_current_win()
  if is_source(cur) then
    st.source_win, st.source = cur, vim.api.nvim_get_current_buf()
  end
  st.buf = new_buffer()
  st.symbols = nil
  st.place = true
  st.win = vim.api.nvim_open_win(st.buf, not stay, { split = "right", win = -1, width = M.width })
  local wo = vim.wo[st.win]
  wo.number = false
  wo.relativenumber = false
  wo.signcolumn = "no"
  wo.foldcolumn = "0"
  wo.statuscolumn = ""
  wo.cursorline = not stay
  wo.list = false
  wo.wrap = false
  wo.spell = false
  wo.colorcolumn = ""
  wo.winfixwidth = true
  wo.winfixbuf = true
  wo.fillchars = "eob: "
  wo.winbar = " "
  wo.winhighlight = WINHL
  -- Its mark sits in its first column, right after the file window's separator (ui/separator.lua).
  vim.w[st.win].nimble_open_edge = true
  render(st)
  update(st)
end

function M.close()
  local st = state()
  if valid(st.win) then
    local others = vim.tbl_filter(function(w)
      return w ~= st.win and vim.api.nvim_win_get_config(w).relative == ""
    end, vim.api.nvim_tabpage_list_wins(0))
    if #others == 0 then
      return vim.cmd.quit()
    end
    vim.api.nvim_win_close(st.win, true)
  end
  st.win, st.buf, st.rows = nil, nil, nil
end

function M.toggle()
  if M.is_open() then
    M.close()
  else
    M.open()
  end
end

local function setup()
  vim.api.nvim_create_user_command("Outline", M.toggle, { desc = "Open or close the outline sidebar" })
  vim.api.nvim_create_user_command("OutlineClose", M.close, { desc = "Close the outline sidebar" })

  -- The outline follows the file in the window last entered.
  vim.api.nvim_create_autocmd({ "BufEnter", "WinEnter" }, {
    group = group,
    callback = function()
      local st = state()
      if not valid(st.win) then
        return
      end
      local win = vim.api.nvim_get_current_win()
      vim.wo[st.win].cursorline = win == st.win
      if is_source(win) then
        local buf = vim.api.nvim_win_get_buf(win)
        local changed = buf ~= st.source
        st.source_win, st.source = win, buf
        if changed then
          st.symbols = nil
          render(st)
          update(st)
          return
        end
      end
      mark_here(st)
    end,
  })
  vim.api.nvim_create_autocmd({ "BufWritePost", "InsertLeave", "TextChanged", "LspAttach" }, {
    group = group,
    callback = function(args)
      local st = state()
      if valid(st.win) and args.buf == st.source then
        later(st, args.event == "LspAttach" and 500 or 200)
      end
    end,
  })
  vim.api.nvim_create_autocmd("CursorMoved", {
    group = group,
    callback = function(args)
      local st = state()
      if valid(st.win) and args.buf == st.source then
        mark_here(st)
      end
    end,
  })
  -- Quitting the last file window does not leave the outline alone on screen.
  vim.api.nvim_create_autocmd("QuitPre", {
    group = group,
    callback = function()
      local st = state()
      local cur = vim.api.nvim_get_current_win()
      if not valid(st.win) or cur == st.win then
        return
      end
      for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
        if w ~= cur and w ~= st.win and vim.api.nvim_win_get_config(w).relative == "" then
          return
        end
      end
      vim.api.nvim_win_close(st.win, true)
    end,
  })
  vim.api.nvim_create_autocmd("TabClosed", {
    group = group,
    callback = function()
      for tab in pairs(tabs) do
        if not vim.api.nvim_tabpage_is_valid(tab) then
          tabs[tab] = nil
        end
      end
    end,
  })
  local sidebar = require("nimblevim.ui.sidebar")
  sidebar.watch("outline-open", { filetype = M.filetype, when = "visible", title = "Outline", keys = OPEN_KEYROW })
  sidebar.watch("outline", { filetype = M.filetype, title = "Outline", keys = KEYROW, hide_cursor = true })
end

-- No plugin to install: lazy.nvim runs setup at startup, or at once when switched on live.
function M.plugins()
  return { { "nimblevim-outline", virtual = true, lazy = false, config = setup } }
end

return M
