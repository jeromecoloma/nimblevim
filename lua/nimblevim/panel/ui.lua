-- Small helpers the panel's tabs share: text width, padding, rows, headings, key and mode names,
-- highlight groups.
local icons = require("nimblevim.ui.icons")

local M = {}

-- Each links to a standard group, so the panel follows any colour scheme. The Nimble scheme gives
-- them the drawn colours (theme/nimble.lua). Linked on every open, because :colorscheme clears
-- groups that are not its own.
M.groups = {
  NimblePanelNormal = "NormalFloat",
  NimblePanelBorder = "FloatBorder",
  NimblePanelRule = "NimbleRule",
  NimblePanelBackdrop = "Normal",
  NimblePanelTitle = "FloatTitle",
  NimblePanelTab = "NormalFloat",
  NimblePanelTabActive = "PmenuSel",
  NimblePanelCursorLine = "Visual",
  NimblePanelSel = "NimbleKeyTitle",
  NimblePanelSelPlain = "NormalFloat",
  NimblePanelSelKey = "Special",
  NimblePanelHeading = "Title",
  NimblePanelField = "Normal",
  NimblePanelKey = "Special",
  NimblePanelDim = "NimbleKeyLabel",
  NimblePanelOn = "DiagnosticOk",
  NimblePanelLive = "DiagnosticInfo",
  NimblePanelPending = "DiagnosticWarn",
  NimblePanelOff = "NimbleKeyLabel",
  NimblePanelValue = "Number",
  NimblePanelChosen = "Function",
  NimblePanelPlus = "DiagnosticOk",
  NimblePanelMinus = "DiagnosticWarn",
  NimblePanelOpen = "CursorLine",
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

-- The checkbox that leads a row, with its space cell: checked in leaf when on, empty and muted when
-- off.
function M.check(on)
  return icons.chunk(on and "mark.on" or "mark.off")
end

-- An icon and its space cell as a piece: a role, a role's name, or nil for nothing.
function M.icon(role)
  role = type(role) == "string" and icons.get(role) or role
  return role and icons.chunk(role) or { "" }
end

local function pieces_of(detail, w)
  if type(detail) == "function" then
    detail = detail(w)
  end
  return type(detail) == "table" and detail or { { detail or "" } }
end

-- The widths of the columns for rows shown together: the state at the right edge, the names as
-- wide as the longest name, the detail the rest, or less when no detail needs it all. The detail
-- is the least important: cut first, and dropped when next to nothing is left, before a name is
-- cut.
function M.columns(width, rows)
  local c = { lead = 0, name = 1, state = 0 }
  local detail_need = 0
  for _, r in ipairs(rows) do
    c.lead = math.max(c.lead, M.width((r.lead or { "" })[1]))
    c.state = math.max(c.state, M.width(r.state or ""))
    local name = M.width(r.name or "")
    c.name = math.max(c.name, r.name_w and math.min(name, r.name_w) or name)
    local need = 0
    for _, piece in ipairs(pieces_of(r.detail, math.huge)) do
      need = need + M.width(piece[1] or "")
    end
    detail_need = math.max(detail_need, need)
  end
  c.state = math.min(c.state, math.max(0, width - c.lead - 6))
  local room = math.max(1, width - c.lead - (c.state > 0 and c.state + 2 or 0))
  c.name = math.min(c.name, room)
  c.detail = room - c.name - 2
  if c.detail < 4 or detail_need == 0 then
    c.name, c.detail = room, 0
  end
  c.detail = math.min(c.detail, detail_need)
  return c
end

---One item row, laid out the same in every tab: lead name "  " detail, and the state at the
---right edge. The frame adds the padding on both sides.
---r = { lead = { text, hl, sel? }?, name, name_hl?, name_w? (the most the name gets), detail = text,
---{ { text, hl? }, ... } or function(w) returning those pieces for w cells, state?, state_hl?, item,
---search }. cols: M.columns() of the rows shown with it (default: this row alone). The detail is
---cut to the room left; a row without a state lets the detail run into the state's room.
function M.row(width, r, cols)
  cols = cols or M.columns(width, { r })
  local lead = r.lead or { "" }
  local state = r.state or ""
  local name_w, detail_w = cols.name, cols.detail
  if state == "" and detail_w > 0 then
    detail_w = width - cols.lead - name_w - 2
  end
  local name = detail_w > 0 and M.pad(r.name or "", name_w) or M.trunc(r.name or "", name_w)
  local line = { { M.pad(lead[1], cols.lead), lead[2], lead[3] }, { name, r.name_hl } }
  local used = 0
  if detail_w > 0 then
    line[#line + 1] = { "  " }
    for i, piece in ipairs(pieces_of(r.detail, detail_w)) do
      local left = detail_w - used
      -- A later piece with no room for a word is left out rather than shown as a lone "…".
      local text = (i == 1 or left >= 4 or M.width(piece[1] or "") <= left) and M.trunc(piece[1] or "", left) or ""
      if text ~= "" then
        line[#line + 1] = { text, piece[2] }
        used = used + M.width(text)
      end
    end
  end
  if state ~= "" and cols.state > 0 then
    line.right = { { M.trunc(state, cols.state), r.state_hl } }
  end
  line.item, line.search = r.item, r.search
  return line
end

---Lays out together the rows in lines given as { row = r } (r as for M.row), so their columns line
---up; other lines are kept as they are.
function M.rows(width, lines)
  local specs = {}
  for _, line in ipairs(lines) do
    if type(line) == "table" and line.row then
      specs[#specs + 1] = line.row
    end
  end
  local cols = M.columns(width, specs)
  for i, line in ipairs(lines) do
    if type(line) == "table" and line.row then
      lines[i] = M.row(width, line.row, cols)
    end
  end
  return lines
end

-- A heading's muted icon: role (a role or its name) when given, else the one the kit gives text.
local function heading_icon(text, role)
  role = type(role) == "string" and icons.get(role) or role
  if role then
    role = vim.tbl_extend("force", role, { hl = "NimbleIconMuted" })
  end
  return role or icons.heading(text)
end

---A group heading, the same in every tab: its muted icon, "TITLE  summary". role: the icon, when
---the title's own (icons.heading) is not the one. A title with neither, such as a group of the
---user's own modules, takes the module icon.
function M.heading(title, summary, width, role)
  local icon = M.icon(heading_icon(title, role) or heading_icon(nil, "ui.module"))
  title = title:upper()
  local rest = summary and summary ~= "" and ("  " .. summary) or ""
  return {
    icon,
    { title, "NimblePanelHeading" },
    { M.trunc(rest, (width or 200) - M.width(title) - M.width(icon[1])), "NimblePanelDim" },
    heading = true,
  }
end

---Adds a heading to lines, with a blank line above it unless it is the first.
function M.section(lines, title, summary, width, role)
  if #lines > 0 then
    lines[#lines + 1] = { "", heading = true }
  end
  lines[#lines + 1] = M.heading(title, summary, width, role)
end

---A details row: the label's muted icon, the bold label w cells wide, then the value ({ text, hl }
---pieces or a string). A row without a label (one more value) keeps the icon's cells blank.
function M.field(label, w, value, hl)
  local icon = label ~= "" and heading_icon(label)
  local line = { icon and icons.chunk(icon) or { "  " }, { M.pad(label, w), "NimblePanelHeading" } }
  if type(value) == "table" then
    vim.list_extend(line, value)
  else
    line[#line + 1] = { value or "", hl }
  end
  return line
end

---A details title: its muted icon, bold text, then a muted count two cells on ("Keys  7").
function M.title(text, count, role)
  return {
    M.icon(heading_icon(text, role)),
    { text, "NimblePanelHeading" },
    { count and ("  " .. count) or "", "NimblePanelDim" },
  }
end

-- The cells a details row under a heading starts after: under the heading's text, past its icon.
M.INDENT = "  "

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

-- A key's label and description as the panel shows them. An Option-key twin is declared as the
-- character macOS types for it ("Ï"), with the chord at the end of its desc ("... (Shift+Option+F)"):
-- its label is the chord ("Shift-Option-F") and the desc goes without it.
function M.key(lhs, desc)
  desc = desc or ""
  if vim.fn.strchars(lhs) == 1 and lhs:byte(1) >= 0x80 then
    local text, chord = desc:match("^(.-)%s*%(([^()]*Option[^()]*)%)$")
    if chord then
      return (vim.trim(chord):gsub("%s*%+%s*", "-")), text
    end
  end
  return M.label(lhs), desc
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
