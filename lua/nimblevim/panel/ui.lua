-- Small helpers the panel's tabs share: text width, padding, key and mode names, highlight groups.
local M = {}

-- Each links to a standard group, so the panel follows the colour scheme. Defined on every open,
-- because :colorscheme clears groups that are not its own.
M.groups = {
  NimblePanelNormal = "NormalFloat",
  NimblePanelBorder = "FloatBorder",
  NimblePanelTitle = "FloatTitle",
  NimblePanelFooter = "FloatFooter",
  NimblePanelBar = "NormalFloat",
  NimblePanelTab = "Comment",
  NimblePanelCursorLine = "Visual",
  NimblePanelHeading = "Title",
  NimblePanelKey = "Special",
  NimblePanelDim = "Comment",
  NimblePanelOn = "DiagnosticOk",
  NimblePanelLive = "DiagnosticInfo",
  NimblePanelPending = "DiagnosticWarn",
  NimblePanelOff = "Comment",
  NimblePanelFilter = "Question",
  NimblePanelMessage = "MoreMsg",
  NimblePanelWarn = "WarningMsg",
}

function M.highlights()
  for name, link in pairs(M.groups) do
    vim.api.nvim_set_hl(0, name, { link = link, default = true })
  end
end

function M.width(s)
  return vim.api.nvim_strwidth(s)
end

-- Cuts s to at most w cells, ending in "…" when something was cut.
function M.trunc(s, w)
  if w <= 0 then
    return ""
  end
  if M.width(s) <= w then
    return s
  end
  local out, used = {}, 0
  for _, ch in ipairs(vim.fn.split(s, "\\zs")) do
    local cw = M.width(ch)
    if used + cw > w - 1 then
      break
    end
    out[#out + 1] = ch
    used = used + cw
  end
  return table.concat(out) .. "…"
end

-- Exactly w cells: cut or padded with spaces.
function M.pad(s, w)
  s = M.trunc(s, w)
  return s .. string.rep(" ", math.max(0, w - M.width(s)))
end

-- The right column of every tab: a module's state, a key's, a setting's, a preset's, a check's.
M.STATE_W = 17

---One item row, laid out the same in every tab: " " lead name "  " detail "  " state " ".
---r = { lead = { text, hl }?, name, name_hl?, name_w? (the most the name gets), detail = text or
---{ { text, hl? }, ... }, state?, state_hl?, item, search }. The detail is cut to the room left; a
---row without a state lets the detail run into the state column.
function M.row(width, r)
  local lead = r.lead or { "  " }
  local lead_w = M.width(lead[1])
  local state = r.state or ""
  local state_w = math.min(M.STATE_W, math.max(0, width - 2 - lead_w - 6))
  local room = math.max(1, width - 2 - lead_w - (state_w > 0 and state_w + 2 or 0))
  local name_w = math.min(r.name_w or 30, math.max(1, math.floor(room * 0.5)))
  if state == "" then
    room = math.max(1, width - 2 - lead_w)
  end
  local detail_w = room - name_w - 2
  local pieces = type(r.detail) == "table" and r.detail or { { r.detail or "" } }
  if detail_w < 4 then
    name_w, detail_w = room, 0
  end
  local line = { { " " }, { lead[1], lead[2] }, { M.pad(r.name or "", name_w), r.name_hl } }
  local used = 0
  if detail_w > 0 then
    line[#line + 1] = { "  " }
    for i, piece in ipairs(pieces) do
      local left = detail_w - used
      -- A later piece with no room for a word is left out rather than shown as a lone "…".
      local text = (i == 1 or left >= 4 or M.width(piece[1] or "") <= left) and M.trunc(piece[1] or "", left) or ""
      if text ~= "" then
        line[#line + 1] = { text, piece[2] }
        used = used + M.width(text)
      end
    end
  end
  if state ~= "" and state_w > 0 then
    line[#line + 1] = { string.rep(" ", math.max(0, detail_w - used)) .. "  " }
    line[#line + 1] = { M.trunc(state, state_w), r.state_hl }
  end
  line.item, line.search = r.item, r.search
  return line
end

---A group heading, the same in every tab: " TITLE   summary".
function M.heading(title, summary, width)
  title = " " .. title:upper()
  local rest = summary and summary ~= "" and ("   " .. summary) or ""
  return {
    { title, "NimblePanelHeading" },
    { M.trunc(rest, (width or 200) - M.width(title)), "NimblePanelDim" },
    heading = true,
  }
end

---Adds a heading to lines, with a blank line above it unless it is the first.
function M.section(lines, title, summary, width)
  if #lines > 0 then
    lines[#lines + 1] = { "", heading = true }
  end
  lines[#lines + 1] = M.heading(title, summary, width)
end

local NAMED = {
  space = "space",
  cr = "enter",
  enter = "enter",
  ["return"] = "enter",
  esc = "esc",
  tab = "tab",
  bs = "backspace",
  del = "delete",
  up = "up",
  down = "down",
  left = "left",
  right = "right",
  lt = "<",
  bar = "|",
  bslash = "\\",
}

local MODS = { c = "Ctrl", s = "Shift", m = "Alt", a = "Alt", d = "Cmd" }

local function named(inner)
  local lower = inner:lower()
  if lower == "leader" or lower == "localleader" then
    local leader = (lower == "leader" and vim.g.mapleader or vim.g.maplocalleader) or "\\"
    return leader == " " and "space" or leader, leader ~= " "
  end
  if NAMED[lower] then
    return NAMED[lower]
  end
  local mods, key = inner:match("^(.*%-)(.+)$")
  if mods and mods:gsub("%a%-", "") == "" then
    local words = {}
    for m in mods:gmatch("(%a)%-") do
      local word = MODS[m:lower()]
      if word == "Alt" and vim.fn.has("mac") == 1 then
        word = "Option"
      end
      words[#words + 1] = word or m
    end
    words[#words + 1] = NAMED[key:lower()] or key
    return table.concat(words, "-")
  end
  return lower
end

-- "<leader>pm" -> "space pm", "<C-p>" -> "Ctrl-p", "<CR>" -> "enter", ",m" -> ",m".
function M.label(lhs)
  local words, word = {}, ""
  local function add(text, joins)
    if joins then
      word = word .. text
      return
    end
    if word ~= "" then
      words[#words + 1] = word
      word = ""
    end
    words[#words + 1] = text
  end
  local i = 1
  while i <= #lhs do
    local tok, inner
    if lhs:sub(i, i) == "<" then
      local j = lhs:find(">", i + 1, true)
      if j and j > i + 1 and not lhs:sub(i + 1, j - 1):find("[<%s]") then
        tok, inner = lhs:sub(i, j), lhs:sub(i + 1, j - 1)
      end
    end
    if inner then
      add(named(inner))
    else
      tok = vim.fn.strcharpart(lhs:sub(i), 0, 1)
      if tok == "" then
        tok = lhs:sub(i, i)
      end
      if tok == " " then
        add("space")
      else
        add(tok, true)
      end
    end
    i = i + #tok
  end
  if word ~= "" then
    words[#words + 1] = word
  end
  return table.concat(words, " ")
end

local MODE = {
  n = { "normal" },
  i = { "insert" },
  x = { "visual" },
  v = { "visual", "select" },
  s = { "select" },
  o = { "operator" },
  c = { "command" },
  t = { "terminal" },
  [""] = { "normal", "visual", "select", "operator" },
  ["!"] = { "insert", "command" },
}

-- Mode letters as words: { "n", "x" } -> "normal, visual".
function M.modes(list)
  local out = {}
  for _, m in ipairs(list) do
    for _, word in ipairs(MODE[m] or { m }) do
      if not vim.list_contains(out, word) then
        out[#out + 1] = word
      end
    end
  end
  return table.concat(out, ", ")
end

return M
