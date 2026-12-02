-- Jump on screen with flash.nvim: s, then as many characters as you like, then the label of the
-- match. While it asks, the window's text is dimmed (FlashBackdrop, the cursor's row on its band),
-- what was typed stands out in every match (FlashMatch), labels sit on a peach block after it
-- (FlashLabel, theme/plugins.lua), and the bottom row says, after the jump icon, what was typed, how
-- many matches there are and which keys go where:
--
--   Jump  in                                 7 matches    s f n jump there    esc stay here
--
-- r (remote) and R (syntax search) ask the same way. S labels the syntax nodes around the cursor,
-- and f, F, t, T and ; are flash's own, with , left to Nimble's keys.

-- flash's extmark priority: the backdrop has it, the matches one more.
local PRIORITY = 5000

local ns = vim.api.nvim_create_namespace("nimblevim.jump")

-- The row of the jump that asks: { title, hint }.
local asking
-- flash's own labeler, one per state, kept for the labels it reuses as more is typed.
local labelers = setmetatable({}, { __mode = "k" })

local registered = false
local function colours()
  if registered then
    return
  end
  registered = true
  -- Under tokyonight these take its colours. A default link comes back after every :colorscheme.
  vim.api.nvim_set_hl(0, "NimbleJumpDimLine", { link = "CursorLine", default = true })
  vim.api.nvim_set_hl(0, "NimbleJumpTyped", { link = "Title", default = true })
  vim.api.nvim_set_hl(0, "NimbleJumpLabel", { link = "Constant", default = true })
  require("nimblevim.theme").add(function(p)
    return {
      -- Over the backdrop's editor background, which hides any block (references to the word).
      NimbleJumpDimLine = { bg = p.band },
      NimbleJumpTyped = { fg = p.fg_bright, bold = true },
      NimbleJumpLabel = { fg = p.param, bold = true },
    }
  end)
end

local function bar(state)
  local typed = state.pattern()
  local keys = {
    {
      asking.title,
      typed ~= "" and " " .. typed or nil,
      icon = "ui.jump",
      key_hl = "NimbleKeyLabel",
      label_hl = "NimbleJumpTyped",
      keep = true,
    },
  }
  if typed ~= "" then
    -- Syntax search lists the nodes around each match too: count the matches only.
    local found, labelled = 0, {}
    local cursor = vim.api.nvim_win_get_cursor(state.win)
    for _, m in ipairs(state.results) do
      found = found + (m.node and 0 or 1)
      local here = m.pos[1] == cursor[1] and m.pos[2] == cursor[2]
      if type(m.label) == "string" and m.label ~= "" and m.win == state.win and not here then
        labelled[#labelled + 1] = m
      end
    end
    local function distance(m)
      return math.abs((m.pos[1] - cursor[1]) * vim.go.columns + m.pos[2] - cursor[2])
    end
    table.sort(labelled, function(a, b)
      return distance(a) < distance(b)
    end)
    local labels = {}
    for i = 1, math.min(3, #labelled) do
      labels[i] = labelled[i].label
    end
    keys[#keys + 1] = { text = ("%d %s"):format(found, found == 1 and "match" or "matches"), right = true }
    if #labels > 0 then
      keys[#keys + 1] = { table.concat(labels, " "), asking.hint, key_hl = "NimbleJumpLabel", right = true }
    end
  end
  keys[#keys + 1] = { "<Esc>", "stay here", right = true, keep = true }
  require("nimblevim.ui.sidebar").show("jump", { keys = keys, pad = 2 })
end

-- flash's labels, then the row: flash calls this after every character typed.
local function labeler(_, state)
  labelers[state] = labelers[state] or require("flash.labeler").new(state)
  labelers[state]:update()
  if asking then
    bar(state)
  end
end

-- A flash command that asks for characters, with the cursor's row on its band and the bottom row.
local function ask(command, title, hint)
  return function()
    colours()
    asking = { title = title, hint = hint }
    local win = vim.api.nvim_get_current_win()
    local buf = vim.api.nvim_win_get_buf(win)
    if vim.wo[win].cursorline then
      local row = vim.api.nvim_win_get_cursor(win)[1] - 1
      vim.api.nvim_buf_set_extmark(buf, ns, row, 0, {
        end_row = row + 1,
        hl_group = "NimbleJumpDimLine",
        hl_eol = true,
        priority = PRIORITY + 1,
        strict = false,
      })
    end
    local ok, err = pcall(require("flash")[command], { labeler = labeler })
    asking = nil
    if vim.api.nvim_buf_is_valid(buf) then
      vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
    end
    require("nimblevim.ui.sidebar").hide("jump")
    if not ok then
      error(err, 0)
    end
  end
end

local function flash(command)
  return function()
    require("flash")[command]()
  end
end

local MODES = { "n", "x", "o" }

return {
  id = "editor.jump",
  name = "Jump on screen",
  group = "Editor",
  default = true,
  keys = {
    {
      MODES,
      "s",
      ask("jump", "Jump", "jump there"),
      desc = "Jump anywhere on screen: type some of the text there, then its label",
    },
    -- Visual S is surround's, so S selects from Normal mode and after an operator only.
    { { "n", "o" }, "S", flash("treesitter"), desc = "Select a syntax node around the cursor by its label" },
    {
      "o",
      "r",
      ask("remote", "Remote", "act there"),
      desc = "After an operator: act on text anywhere on screen, then come back (yr, then a motion)",
    },
    {
      { "o", "x" },
      "R",
      ask("treesitter_search", "Select", "select"),
      desc = "Search on screen, then select a syntax node around a match by its label",
    },
    { "c", "<C-s>", flash("toggle"), desc = "Labels on the matches of a / search, on or off" },
    -- flash's own f, F, t, T and ;. Not ,: it starts Nimble's own keys.
    { MODES, "f", desc = "To the next character you type, across lines; f again goes on", builtin = "flash" },
    { MODES, "F", desc = "Back to the character you type, across lines; F again goes on", builtin = "flash" },
    { MODES, "t", desc = "Till the next character you type, across lines", builtin = "flash" },
    { MODES, "T", desc = "Back till the character you type, across lines", builtin = "flash" },
    { MODES, ";", desc = "Repeat the last f, F, t or T", builtin = "flash" },
  },
  plugins = function()
    return {
      {
        "folke/flash.nvim",
        event = "VeryLazy",
        opts = {
          highlight = { priority = PRIORITY },
          -- Nimble's own bottom row says what was typed.
          prompt = { enabled = false },
          modes = {
            char = {
              keys = { "f", "F", "t", "T", ";" },
              -- Only the characters it would stop on, in the label colours: a backdrop would take
              -- the band off the cursor's row.
              highlight = { backdrop = false },
            },
          },
        },
        config = function(_, opts)
          require("flash").setup(opts)
          -- Its default links, before theme/plugins.lua sets its groups: a switch to tokyonight
          -- brings them back.
          require("flash.highlight")
        end,
      },
    }
  end,
}
