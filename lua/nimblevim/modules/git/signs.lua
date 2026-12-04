-- The change preview: the change under the cursor in a window under its line, "Change 1 of 2"
-- with its icon and its lines at the top, the removed and added lines without the indent they
-- share, a blank row, and the keys under a rule. ]h and [h move it along while it is open; gp
-- again goes into it.
local SLACK = 2
local KEYS = { { "]h", "next change" }, { "[h", "previous" }, { "gb", "blame this line", right = true } }
local ns = vim.api.nvim_create_namespace("nimblevim.git.preview")

-- The hunk (gitsigns.get_hunks) on line lnum and its place in the list.
local function hunk_at(hunks, lnum, line_count)
  for i, h in ipairs(hunks) do
    local first = h.added.start
    local last = first + math.max(h.added.count - 1, 0)
    if
      (first <= lnum and last >= lnum)
      or (lnum == 1 and first == 0)
      or (lnum == line_count and first == line_count + 1)
    then
      return h, i
    end
  end
end

local function expand(line, ts)
  local lead = line:match("^%s*")
  local width = 0
  for c in lead:gmatch(".") do
    width = c == "\t" and (math.floor(width / ts) + 1) * ts or width + 1
  end
  return string.rep(" ", width) .. line:sub(#lead + 1)
end

-- The hunk's lines with "- " or "+ ", without the indent they all share, and that indent.
local function hunk_lines(h, ts)
  local all = {}
  for _, line in ipairs(h.removed.lines) do
    all[#all + 1] = { "- ", expand(line, ts) }
  end
  for _, line in ipairs(h.added.lines) do
    all[#all + 1] = { "+ ", expand(line, ts) }
  end
  local indent
  for _, l in ipairs(all) do
    if l[2]:find("%S") then
      local n = #l[2]:match("^ *")
      indent = math.min(indent or n, n)
    end
  end
  indent = indent or 0
  local out = {}
  for _, l in ipairs(all) do
    out[#out + 1] = l[1] .. l[2]:sub(indent + 1)
  end
  return out, indent
end

local function range(h)
  local first = math.max(h.added.start, 1)
  if h.added.count <= 1 then
    return ("line %d"):format(first)
  end
  return ("lines %d to %d"):format(first, first + h.added.count - 1)
end

local nav

local blame_ns = vim.api.nvim_create_namespace("nimblevim.git.blame")

-- While the preview f is open, who last changed the cursor's line, after it behind the commit
-- icon. gitsigns works that out once the cursor rests and draws nothing itself:
-- b:gitsigns_blame_line_dict is set for the cursor's line and cleared when the cursor moves,
-- b:gitsigns_blame_line is the text.
local function show_blame(buf, win, f)
  local row = vim.api.nvim_win_get_cursor(win)[1] - 1
  local tries = 0
  local function draw()
    if not f:valid() or not vim.api.nvim_buf_is_valid(buf) then
      return
    end
    if vim.b[buf].gitsigns_blame_line_dict == nil then
      tries = tries + 1
      if tries < 50 then
        vim.defer_fn(draw, 100)
      end
      return
    end
    local lead, text = vim.b[buf].gitsigns_blame_line:match("^(%s*)(.*)$")
    -- The blame goes first: the cursor line's problem after it gets the room that is left.
    local line_end = require("nimblevim.ui.line_end")
    local problems = require("nimblevim.ui.diagnostic_line")
    local skip = problems.namespaces(buf)
    skip[blame_ns] = true
    local chunks = line_end.fit({
      { lead, "GitSignsCurrentLineBlame" },
      require("nimblevim.ui.icons").chunk("git.commit"),
      { text, "GitSignsCurrentLineBlame" },
    }, vim.api.nvim_win_is_valid(win) and line_end.room(win, buf, row, skip) or 0)
    if not chunks then
      return
    end
    vim.api.nvim_buf_set_extmark(buf, blame_ns, row, 0, {
      virt_text = chunks,
      virt_text_pos = "eol",
      hl_mode = "combine",
      priority = 1,
    })
    problems.redraw(buf)
  end
  vim.api.nvim_create_autocmd("WinClosed", {
    pattern = tostring(f.win),
    once = true,
    callback = function()
      if vim.api.nvim_buf_is_valid(buf) then
        vim.api.nvim_buf_clear_namespace(buf, blame_ns, 0, -1)
        require("nimblevim.ui.diagnostic_line").redraw(buf)
      end
    end,
  })
  draw()
end

-- The porcelain output of git blame for one line -> { sha, author, time, summary }.
local function parse_blame(out)
  local sha = out:match("^(%x+) ")
  if not sha then
    return nil
  end
  local info = { sha = sha }
  for line in out:gmatch("[^\n]+") do
    local key, value = line:match("^([%w-]+) (.*)$")
    if key == "author" or key == "summary" then
      info[key] = value
    elseif key == "author-time" then
      info.time = tonumber(value)
    end
  end
  return info
end

-- gb: who last changed the cursor's line, in a window under it lined up with its text: the author
-- behind the commit icon and the time in the header, the commit and its subject under them. git
-- reads the buffer as it is, so the line is the one on screen even with unsaved changes. Again
-- from the same place: go into it.
local function blame()
  local lsp = require("nimblevim.util.lsp")
  if lsp.enter_popup("blame") then
    return
  end
  local buf, win = vim.api.nvim_get_current_buf(), vim.api.nvim_get_current_win()
  local file = vim.api.nvim_buf_get_name(buf)
  if vim.bo[buf].buftype ~= "" or file == "" then
    return
  end
  local cursor = vim.api.nvim_win_get_cursor(win)
  local text = table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n") .. "\n"
  local cmd = { "git", "-C", vim.fs.dirname(file), "blame", "--porcelain", "-L", cursor[1] .. ",+1" }
  vim.list_extend(cmd, { "--contents", "-", "--", vim.fs.basename(file) })
  vim.system(cmd, { stdin = text, text = true }, function(r)
    vim.schedule(function()
      if
        vim.api.nvim_get_current_win() ~= win
        or vim.api.nvim_win_get_buf(win) ~= buf
        or not vim.deep_equal(vim.api.nvim_win_get_cursor(win), cursor)
      then
        return
      end
      local info = r.code == 0 and parse_blame(r.stdout)
      if not info then
        local why = vim.split(vim.trim(r.stderr or ""), "\n")[1]
        return vim.notify("Blame: " .. (why ~= "" and why or "git has no blame for this line"), vim.log.levels.WARN)
      end
      local title, count, body = info.author or "", info.time and os.date("%Y-%m-%d %H:%M", info.time) or "", {}
      if info.sha:match("^0+$") then
        title, count = "You", "not committed yet"
      else
        body[1] = { { info.sha:sub(1, 8), "NimbleFrameCount" }, { "  " }, { info.summary or "", "NimbleFrameText" } }
      end
      local width = 0
      for _, line in ipairs(body) do
        local w = 0
        for _, chunk in ipairs(line) do
          w = w + vim.api.nvim_strwidth(chunk[1])
        end
        width = math.max(width, w)
      end
      local wininfo = vim.fn.getwininfo(win)[1]
      local col = wininfo.wincol - 1 + wininfo.textoff + vim.fn.indent(cursor[1]) - vim.fn.winsaveview().leftcol
      lsp.open_popup("blame", col, {
        icon = "git.commit",
        title = title,
        count = count,
        body = body,
        body_width = width + SLACK,
        body_height = #body,
      })
    end)
  end)
end

local function preview()
  local buf, win = vim.api.nvim_get_current_buf(), vim.api.nvim_get_current_win()
  local lsp = require("nimblevim.util.lsp")
  if lsp.enter_popup("git") then
    return
  end
  local hunks = require("gitsigns").get_hunks(buf) or {}
  local h, index = hunk_at(hunks, vim.api.nvim_win_get_cursor(win)[1], vim.api.nvim_buf_line_count(buf))
  if not h then
    return
  end
  local lines, indent = hunk_lines(h, vim.bo[buf].tabstop)
  local width = 0
  for _, line in ipairs(lines) do
    width = math.max(width, vim.api.nvim_strwidth(line))
  end
  -- The signs line up with the code: the window's text starts at the shared indent's column.
  vim.cmd.redraw()
  local info = vim.fn.getwininfo(win)[1]
  local col = info.wincol - 1 + info.textoff + indent - vim.fn.winsaveview().leftcol
  local f
  local function paint()
    local top = f.layout.body.row - f.layout.inner.row
    vim.api.nvim_buf_clear_namespace(f.buf, ns, 0, -1)
    for i, line in ipairs(lines) do
      if i > f.layout.body.height then
        break
      end
      vim.api.nvim_buf_set_extmark(f.buf, ns, top + i - 1, 0, {
        end_row = top + i,
        hl_group = vim.startswith(line, "-") and "NimbleHunkDelete" or "NimbleHunkAdd",
        hl_eol = true,
      })
    end
  end
  local title = ("Change %d of %d"):format(index, #hunks)
  f = lsp.open_popup("git", col, {
    icon = require("nimblevim.ui.icons").heading(title),
    title = title,
    count = range(h),
    body = lines,
    body_width = width + SLACK,
    body_height = #lines + 1,
    keys = KEYS,
    on_resize = paint,
  })
  paint()
  show_blame(buf, win, f)
  f:map("]h", function()
    nav("next")
  end)
  f:map("[h", function()
    nav("prev")
  end)
  f:map("gb", function()
    vim.api.nvim_set_current_win(win)
    blame()
  end)
end

-- ]h and [h: to the next or previous change; with the preview open, the preview follows.
function nav(direction)
  local lsp = require("nimblevim.util.lsp")
  local open = lsp.popup_kind() == "git"
  lsp.leave_popup()
  require("gitsigns").nav_hunk(direction, nil, function(err)
    if open and not err then
      vim.schedule(preview)
    end
  end)
end

return {
  id = "git.signs",
  name = "Change markers, preview, blame",
  group = "Git",
  default = true,
  keys = {
    {
      "n",
      "]h",
      function()
        nav("next")
      end,
      desc = "Next change",
    },
    {
      "n",
      "[h",
      function()
        nav("prev")
      end,
      desc = "Previous change",
    },
    { "n", "gp", preview, desc = "Preview the change" },
    { "n", "gb", blame, desc = "Blame this line" },
  },
  plugins = function()
    return {
      {
        "lewis6991/gitsigns.nvim",
        event = "VeryLazy",
        cmd = "Gitsigns",
        opts = {
          preview_config = {
            border = { "", "", "", " " },
          },
          -- Who last changed the cursor's line, five cells after its end. Worked out here and
          -- shown by the change preview (show_blame), not by gitsigns.
          current_line_blame = true,
          current_line_blame_formatter = "    <author>, <author_time:%R> - <summary>",
          current_line_blame_formatter_nc = "    you, not committed yet",
          current_line_blame_opts = {
            virt_text = false,
            virt_text_pos = "eol",
            delay = 1000,
            ignore_whitespace = false,
          },
          -- Thin bars, drawn by the gutter (statuscolumn) after the line number.
          signs = {
            add = { text = "▎" },
            change = { text = "▎" },
            delete = { text = "▁" },
            topdelete = { text = "▔" },
            changedelete = { text = "▎" },
            untracked = { text = "▎" },
          },
          signs_staged = {
            add = { text = "▎" },
            change = { text = "▎" },
            delete = { text = "▁" },
            topdelete = { text = "▔" },
            changedelete = { text = "▎" },
          },
          -- One change per block of lines, as drawn: 'diffopt' linematch would split a line that
          -- became three into several small changes, in the marks and the preview.
          diff_opts = { linematch = false },
        },
      },
    }
  end,
}
