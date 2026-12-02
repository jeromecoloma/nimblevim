-- Language servers on Neovim's own vim.lsp.config / vim.lsp.enable. A module adds one with
-- { "neovim/nvim-lspconfig", opts = { servers = { <name> = <vim.lsp.Config> } } }, which is merged
-- over nvim-lspconfig's lsp/<name>.lua. A server set to false is left out.
local M = {}

local enabled = {}

-- Runs fn(opts) again with the plugin's newly merged opts after lazy.nvim re-reads the spec, as it
-- does when a module is switched on live, once the plugin has loaded. lazy.nvim keeps the merged
-- opts of the old spec in plugin._.cache, so that is cleared first. Checked against lazy.nvim 85c7ff3.
function M.on_spec_change(name, fn)
  vim.api.nvim_create_autocmd("User", {
    group = vim.api.nvim_create_augroup("nimblevim.spec." .. name, { clear = true }),
    pattern = "LazyPlugins",
    callback = function()
      local plugin = require("lazy.core.config").plugins[name]
      if plugin and plugin._.loaded then
        plugin._.cache = nil
        fn(require("lazy.core.plugin").values(plugin, "opts", false))
      end
    end,
  })
end

local function apply(opts)
  if opts.capabilities then
    vim.lsp.config("*", { capabilities = opts.capabilities })
  end
  local new = {}
  for name, cfg in pairs(opts.servers or {}) do
    if type(cfg) == "table" and next(cfg) then
      vim.lsp.config(name, cfg)
    end
    if cfg ~= false and not enabled[name] then
      enabled[name] = true
      new[#new + 1] = name
    end
  end
  if #new > 0 then
    table.sort(new)
    vim.lsp.enable(new)
  end
end

-- Loaded by the BufNewFile of `:edit newfile.php`, vim.lsp.enable() fires FileType in every buffer,
-- and Neovim then skips detecting the new file's filetype. Detect it once that event is done.
local function detect_skipped()
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    local bo = vim.bo[buf]
    if vim.api.nvim_buf_is_loaded(buf) and bo.buftype == "" and bo.filetype == "" then
      if vim.api.nvim_buf_get_name(buf) ~= "" then
        vim.api.nvim_buf_call(buf, function()
          vim.cmd("filetype detect")
        end)
      end
    end
  end
end

function M.setup(opts)
  vim.diagnostic.config({ float = { source = true } })
  apply(opts)
  M.on_spec_change("nvim-lspconfig", apply)
  if vim.v.vim_did_enter == 1 then
    vim.schedule(detect_skipped)
  end
end

-- Starts the enabled servers on open buffers they were missing from, e.g. once Mason has installed one.
function M.reattach()
  local names = vim.tbl_keys(enabled)
  if #names > 0 then
    vim.lsp.enable(names)
  end
end

-- Windows over the editor keep three more blank cells at the right than the padding, as drawn.
local SLACK = 3
M.slack = SLACK

-- Code a server shows out of its context parses inside this (a PHP property outside its class).
local WRAP = { php_only = { "class _ {", "}" } }

-- Code lines of lang as chunks { { text, hl }, ... }, coloured by its tree-sitter highlights.
local function code_chunks(code, lang)
  local hls = {}
  local ok, query = pcall(vim.treesitter.query.get, lang, "highlights")
  local source, tree, top = table.concat(code, "\n"), nil, 0
  if ok and query then
    tree = vim.treesitter.get_string_parser(source, lang):parse()[1]
    if tree:root():has_error() and WRAP[lang] then
      local wrapped = WRAP[lang][1] .. "\n" .. source .. "\n" .. WRAP[lang][2]
      local again = vim.treesitter.get_string_parser(wrapped, lang):parse()[1]
      if not again:root():has_error() then
        source, tree, top = wrapped, again, 1
      end
    end
  end
  if tree then
    for id, node in query:iter_captures(tree:root(), source) do
      local name = query.captures[id]
      local sr, sc, er, ec = node:range()
      sr, er = sr - top, er - top
      if not name:match("^_") and name ~= "spell" and name ~= "nospell" and name ~= "conceal" then
        for r = math.max(sr, 0), math.min(er, #code - 1) do
          hls[r] = hls[r] or {}
          local from, to = r == sr and sc or 0, r == er and ec or #code[r + 1]
          for c = from, to - 1 do
            hls[r][c] = "@" .. name .. "." .. lang
          end
        end
      end
    end
  end
  local out = {}
  for r, line in ipairs(code) do
    local chunks, row = {}, hls[r - 1] or {}
    for c = 0, #line - 1 do
      local hl = row[c] or "NimbleFrame"
      local last = chunks[#chunks]
      if last and last[2] == hl then
        last[1] = last[1] .. line:sub(c + 1, c + 1)
      else
        chunks[#chunks + 1] = { line:sub(c + 1, c + 1), hl }
      end
    end
    out[r] = chunks
  end
  return out
end

-- A line of prose as chunks: **bold** and __bold__ as a title, `code` and _emphasis_ without
-- their marks, [links](url) as their text, escapes undone.
local function prose_chunks(line)
  local chunks, rest = {}, line
  while rest ~= "" do
    local s, e, mark = rest:find("([%*_`%[\\])")
    if not s then
      chunks[#chunks + 1] = { rest, "NimbleFrameText" }
      break
    end
    if s > 1 then
      chunks[#chunks + 1] = { rest:sub(1, s - 1), "NimbleFrameText" }
    end
    rest = rest:sub(s)
    local text, after, hl
    if mark == "\\" then
      text, after, hl = rest:sub(2, 2), rest:sub(3), "NimbleFrameText"
    elseif mark == "`" then
      text, after = rest:match("^`([^`]*)`(.*)$")
      hl = "@markup.raw"
    elseif mark == "[" then
      text, after = rest:match("^%[([^%]]*)%]%([^%)]*%)(.*)$")
      hl = "@markup.link.label"
    else
      local double = rest:match("^" .. vim.pesc(mark:rep(2)))
      if double then
        text, after = rest:match("^" .. vim.pesc(mark:rep(2)) .. "(.-)" .. vim.pesc(mark:rep(2)) .. "(.*)$")
        hl = "NimbleFrameTitle"
      else
        text, after = rest:match("^" .. vim.pesc(mark) .. "(.-)" .. vim.pesc(mark) .. "(.*)$")
        hl = "NimbleFrameText"
      end
      text = text and text:gsub("\\(.)", "%1")
    end
    if text then
      chunks[#chunks + 1] = { text, hl }
      rest = after
    else
      chunks[#chunks + 1] = { mark, "NimbleFrameText" }
      rest = rest:sub(2)
    end
  end
  return chunks
end

-- A server's markdown docs as the drawn windows show them, as lines of chunks { { text, hl } }:
-- the bold title without its namespace (opts.title = false: no title), code in its colours without
-- fences (PHP without its "<?php" line and the "{ }" after a signature), "_@param_ `type $name`"
-- tags in aligned columns, the rest as plain text.
function M.docs(lines, opts)
  opts = opts or {}
  local out, tags = {}, {}
  local function blank()
    if #out > 0 and #out[#out] > 0 then
      out[#out + 1] = {}
    end
  end
  local function flush()
    local w = 0
    for _, t in ipairs(tags) do
      if t[3] ~= "" then
        w = math.max(w, vim.api.nvim_strwidth(t[2]))
      end
    end
    for _, t in ipairs(tags) do
      local line = { { t[1], "@keyword" }, { "  " } }
      if t[3] ~= "" then
        vim.list_extend(line, { { t[2], "@type" }, { string.rep(" ", w - vim.api.nvim_strwidth(t[2]) + 2) } })
      end
      line[#line + 1] = { t[3] ~= "" and t[3] or t[2], t[3] ~= "" and "@variable.parameter" or "@type" }
      if t[4] ~= "" then
        vim.list_extend(line, prose_chunks(t[4]))
      end
      out[#out + 1] = line
    end
    tags = {}
  end
  local i = 1
  while i <= #lines do
    local line = lines[i]
    local tag, code, rest = line:match("^_(@%a+)_%s+`([^`]*)`(.*)$")
    local fence, lang = line:match("^(```+)%s*([%w_%-]*)")
    if tag then
      local typ, name = code:match("^(.-)%s*(%$[%w_]+)$")
      tags[#tags + 1] = { tag, vim.trim(typ or code), name or "", rest }
    elseif line:match("^%s*$") then
      if #tags == 0 or not (lines[i + 1] or ""):match("^_@%a+_") then
        flush()
        blank()
      end
    else
      flush()
      if fence then
        local body = {}
        i = i + 1
        while i <= #lines and not lines[i]:match("^" .. fence) do
          body[#body + 1] = lines[i]
          i = i + 1
        end
        lang = vim.treesitter.language.get_lang(lang ~= "" and lang or "text") or lang
        local cut = 0
        if lang == "php" and body[1] == "<?php" then
          table.remove(body, 1)
          lang = "php_only"
          -- The "{ }" or ";" at the end is cut after colouring: without it the code does not parse.
          local tail = (body[#body] or ""):match("%s*{%s*}%s*$") or (body[#body] or ""):match("%s*;%s*$")
          cut = tail and #tail or 0
        end
        local code = code_chunks(body, lang)
        local last = code[#code] or {}
        while cut > 0 and #last > 0 do
          local c = last[#last]
          local n = math.min(cut, #c[1])
          c[1], cut = c[1]:sub(1, #c[1] - n), cut - n
          if c[1] == "" then
            last[#last] = nil
          end
        end
        vim.list_extend(out, code)
      elseif line:match("^%-%-%-+%s*$") or line:match("^%*%*%*+%s*$") then
        blank()
      else
        local title = #out == 0 and (line:match("^__(.+)__$") or line:match("^%*%*(.+)%*%*$"))
        if title and opts.title == false then
          title = nil
        elseif title then
          title = title:gsub("\\(.)", "%1"):gsub("^[%w_\\]+\\([%w_]+::)", "%1")
          out[#out + 1] = { { title, "NimbleFrameTitle" } }
        else
          out[#out + 1] = prose_chunks(line)
        end
      end
    end
    i = i + 1
  end
  flush()
  while #out > 0 and #out[#out] == 0 do
    out[#out] = nil
  end
  return out
end

-- Writes chunk lines into buf, each after pad blank cells. Returns the widest line's width.
function M.put_docs(buf, ns, lines, pad)
  local text, marks, width = {}, {}, 0
  for r, chunks in ipairs(lines) do
    local parts, at = { string.rep(" ", pad) }, pad
    for _, c in ipairs(chunks) do
      parts[#parts + 1] = c[1]
      if c[2] then
        marks[#marks + 1] = { r - 1, at, at + #c[1], c[2] }
      end
      at = at + #c[1]
    end
    text[r] = table.concat(parts)
    width = math.max(width, vim.api.nvim_strwidth(text[r]))
  end
  vim.bo[buf].modifiable = true
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, text)
  vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
  for _, m in ipairs(marks) do
    vim.api.nvim_buf_set_extmark(buf, ns, m[1], m[2], { end_col = m[3], hl_group = m[4] })
  end
  return width - pad
end

-- The screen column (0-based) of byte col on line lnum (0-based) in win, nil when off screen.
local function screen_col(win, lnum, col)
  local pos = vim.fn.screenpos(win, lnum + 1, col + 1)
  return pos.col > 0 and pos.col - 1 or nil
end

-- The one window under the cursor's line (the hover box or the error popup).
local popup

local function close_popup()
  if popup then
    local f = popup.frame
    popup = nil
    f:close()
  end
end

-- Opens a frame (ui/frame.lua opts) under the cursor's line, its text lined up with screen
-- column col. It closes when the cursor moves or leaves the window, and on Esc from the file or
-- from inside it; Esc then works as before.
local function open_popup(kind, col, opts)
  local buf, win = vim.api.nvim_get_current_buf(), vim.api.nvim_get_current_win()
  local cursor = vim.api.nvim_win_get_cursor(win)
  close_popup()
  local row = vim.fn.screenpos(win, cursor[1], 1).row - 1
  local had = vim.fn.maparg("<Esc>", "n", false, true)
  local group = vim.api.nvim_create_augroup("nimblevim.lsp.popup", { clear = true })
  opts = vim.tbl_extend("force", opts, {
    at = { row = row, col = col },
    backdrop = false,
    focusable = true,
    on_close = function(f)
      pcall(vim.api.nvim_del_augroup_by_id, group)
      if vim.api.nvim_buf_is_valid(buf) then
        pcall(vim.keymap.del, "n", "<Esc>", { buffer = buf })
        if had.buffer == 1 then
          vim.fn.mapset("n", false, had)
        end
      end
      if popup and popup.frame == f then
        popup = nil
      end
    end,
  })
  local f = require("nimblevim.ui.frame").open(opts)
  popup = { frame = f, kind = kind, win = win, buf = buf, cursor = cursor }
  f:map("<Esc>", close_popup)
  f:map("q", close_popup)
  vim.keymap.set("n", "<Esc>", close_popup, { buffer = buf, nowait = true, desc = "Close the popup" })
  vim.api.nvim_create_autocmd({ "CursorMoved", "InsertEnter", "WinEnter", "BufEnter" }, {
    group = group,
    callback = function(ev)
      local cur = vim.api.nvim_get_current_win()
      if cur == f.win then
        return
      end
      if
        ev.event == "InsertEnter"
        or cur ~= win
        or vim.api.nvim_win_get_buf(win) ~= buf
        or not vim.deep_equal(vim.api.nvim_win_get_cursor(win), cursor)
      then
        close_popup()
      end
    end,
  })
  return f
end

-- The same kind of popup is open for this cursor: go into it and say so.
local function enter_popup(kind)
  local win = vim.api.nvim_get_current_win()
  if
    popup
    and popup.kind == kind
    and popup.frame:valid()
    and popup.win == win
    and vim.deep_equal(popup.cursor, vim.api.nvim_win_get_cursor(win))
  then
    vim.api.nvim_set_current_win(popup.frame.win)
    return true
  end
end

-- The same window for other features (the git change preview).
M.open_popup = open_popup
M.enter_popup = enter_popup

-- The kind of the popup that is open, if one is.
function M.popup_kind()
  return popup and popup.frame:valid() and popup.kind or nil
end

-- From inside the popup, back to the window it belongs to.
function M.leave_popup()
  if popup and popup.frame:valid() and vim.api.nvim_get_current_win() == popup.frame.win then
    vim.api.nvim_set_current_win(popup.win)
  end
end

local docs_ns = vim.api.nvim_create_namespace("nimblevim.lsp.docs")

-- K: the server's docs in a box under the line, the text lined up with the word; again: go into
-- it. Without a server for the buffer, Vim's own K.
function M.hover()
  local buf, win = vim.api.nvim_get_current_buf(), vim.api.nvim_get_current_win()
  if enter_popup("hover") then
    return
  end
  if #vim.lsp.get_clients({ bufnr = buf, method = "textDocument/hover" }) == 0 then
    return vim.cmd("normal! K")
  end
  vim.lsp.buf_request_all(buf, "textDocument/hover", function(client)
    return vim.lsp.util.make_position_params(win, client.offset_encoding)
  end, function(results)
    if vim.api.nvim_get_current_win() ~= win or vim.api.nvim_win_get_buf(win) ~= buf then
      return
    end
    local markdown, start = {}, nil
    for client_id, resp in pairs(results) do
      local result = resp.result
      if result and result.contents then
        if #markdown > 0 then
          markdown[#markdown + 1] = "---"
        end
        vim.list_extend(markdown, vim.lsp.util.convert_input_to_markdown_lines(result.contents))
        local client = vim.lsp.get_client_by_id(client_id)
        if result.range and client and not start then
          local r = result.range.start
          local text = vim.api.nvim_buf_get_lines(buf, r.line, r.line + 1, false)[1] or ""
          start = vim.str_byteindex(text, client.offset_encoding, r.character, false)
        end
      end
    end
    local lines = M.docs(markdown, { title = false })
    if #lines == 0 then
      return vim.notify("No information available", vim.log.levels.INFO)
    end
    local row, col = unpack(vim.api.nvim_win_get_cursor(win))
    if not start then
      start = vim.fn.match(vim.api.nvim_get_current_line():sub(1, col + 1), "\\k*$")
    end
    local widest = 0
    for _, chunks in ipairs(lines) do
      local w = 0
      for _, c in ipairs(chunks) do
        w = w + vim.api.nvim_strwidth(c[1])
      end
      widest = math.max(widest, w)
    end
    local frame = require("nimblevim.ui.frame")
    local width = math.min(widest, math.max(20, vim.o.columns - 2 - 2 * frame.pad - SLACK - 2))
    local height = 0
    for _, chunks in ipairs(lines) do
      local w = 0
      for _, c in ipairs(chunks) do
        w = w + vim.api.nvim_strwidth(c[1])
      end
      height = height + math.max(1, math.ceil(w / (width + SLACK + frame.pad)))
    end
    local function fill(f)
      M.put_docs(f.buf, docs_ns, lines, frame.pad)
      vim.bo[f.buf].modifiable = false
    end
    local f = open_popup("hover", screen_col(win, row - 1, math.min(start, col)) or 0, {
      body_width = width + SLACK,
      body_height = height,
      on_resize = fill,
    })
    vim.wo[f.win].wrap = true
    vim.wo[f.win].linebreak = true
    vim.wo[f.win].breakindent = true
    fill(f)
  end)
end

local SEVERITY = { "Error", "Warning", "Info", "Hint" }
local SEVERITY_HL = { "NimbleFrameError", "NimbleFrameWarn", "NimbleFrameInfo", "NimbleFrameHint" }

-- The diagnostic under the cursor, else the worst one on its line.
local function at_cursor(buf, win)
  local row, col = unpack(vim.api.nvim_win_get_cursor(win))
  local list = vim.diagnostic.get(buf, { lnum = row - 1 })
  table.sort(list, function(a, b)
    if a.severity ~= b.severity then
      return a.severity < b.severity
    end
    return a.col < b.col
  end)
  for _, d in ipairs(list) do
    local last = d.end_lnum == d.lnum and d.end_col or math.huge
    if d.col <= col and col < math.max(last, d.col + 1) then
      return d
    end
  end
  return list[1]
end

-- The error popup under the line, its text lined up with the start of the problem: a header
-- with the severity's icon and name and the source and code, the message, and a key row. Again
-- from the same place: go into it.
function M.diagnostic_popup(diag)
  local buf, win = vim.api.nvim_get_current_buf(), vim.api.nvim_get_current_win()
  if not diag and enter_popup("diagnostic") then
    return
  end
  diag = diag or at_cursor(buf, win)
  if not diag then
    return
  end
  vim.cmd.redraw()
  local cursor = vim.api.nvim_win_get_cursor(win)
  local col = screen_col(win, diag.lnum, diag.col) or screen_col(win, cursor[1] - 1, cursor[2]) or 0
  local lines, width = {}, 0
  for _, line in ipairs(vim.split(diag.message, "\n", { trimempty = true })) do
    lines[#lines + 1] = { { line, "NimbleFrameText" } }
    width = math.max(width, vim.api.nvim_strwidth(line))
  end
  local meta = vim.tbl_filter(function(v)
    return v ~= ""
  end, { diag.source or "", diag.code and tostring(diag.code) or "" })
  local f = open_popup("diagnostic", col, {
    icon = require("nimblevim.ui.icons").diagnostic(diag.severity),
    title = SEVERITY[diag.severity] or "Error",
    title_hl = SEVERITY_HL[diag.severity],
    count = table.concat(meta, " "),
    body = lines,
    body_width = width + SLACK,
    body_height = #lines,
    keys = { { "]d", "next" }, { "[d", "previous" }, { "<Esc>", "close", right = true } },
  })
  f:map("]d", function()
    M.diagnostic_jump(1)
  end)
  f:map("[d", function()
    M.diagnostic_jump(-1)
  end)
end

-- ]d and [d: to the next or previous diagnostic, with its popup open.
function M.diagnostic_jump(count)
  if popup and popup.frame:valid() and vim.api.nvim_get_current_win() == popup.frame.win then
    vim.api.nvim_set_current_win(popup.win)
  end
  local diag = vim.diagnostic.jump({ count = count })
  if diag then
    M.diagnostic_popup(diag)
  end
end

-- One definition: jump there. Several: a Telescope list when the finder module is on, else the quickfix list.
function M.definition()
  if #vim.lsp.get_clients({ bufnr = 0, method = "textDocument/definition" }) == 0 then
    return vim.cmd("normal! gd")
  end
  local ok, builtin = false, nil
  if require("nimblevim.modules").running("editor.finder") then
    ok, builtin = pcall(require, "telescope.builtin")
  end
  if ok then
    builtin.lsp_definitions()
  else
    vim.lsp.buf.definition()
  end
end

return M
