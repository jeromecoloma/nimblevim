local function has_words_before()
  local line, col = unpack(vim.api.nvim_win_get_cursor(0))
  return col ~= 0 and vim.api.nvim_buf_get_lines(0, line - 1, line, true)[1]:sub(col, col):match("%s") == nil
end

-- The menu as drawn: the kind's icon in its colour, the label, the kind as a word on the right, a
-- bar on the selected row, a key row under a rule, and the details box beside it.
local LABEL_WIDTH = 12
local KIND_WIDTH = 11

-- The menu's border has no bottom edge: the key row's window below it closes the frame.
local MENU_BORDER = require("nimblevim.ui.frame").border_without("bottom")
local KEYS_BORDER = require("nimblevim.ui.frame").border_without("top")
local KEYS = { { "<Tab>", "next" }, { "<CR>", "accept" } }

-- The kind's icon after a blank cell (the selected row's bar goes there), then the label, then the
-- kind as a lowercase word pushed to the right, no source name. A Tailwind colour item shows a
-- swatch in its colour.
local function format(entry, item)
  local icons = require("nimblevim.ui.icons")
  local kind = item.kind or ""
  local icon = icons.kind(kind, true)
  local icon_hl = icon.hl
  local doc = entry.completion_item.documentation
  if kind == "Color" and type(doc) == "string" then
    local _, _, r, g, b = doc:find("^rgb%((%d+), (%d+), (%d+)")
    if r then
      local color = ("%02x%02x%02x"):format(r, g, b)
      local group = "Tw_" .. color
      if vim.fn.hlID(group) < 1 then
        vim.api.nvim_set_hl(0, group, { fg = "#" .. color })
      end
      icon, icon_hl = icons.get("markdown.swatch"), group
    end
  end
  local abbr = item.abbr:match("^%s*(.-)%s*$")
  item.abbr = abbr .. string.rep(" ", LABEL_WIDTH - vim.api.nvim_strwidth(abbr))
  item.abbr_hl_group = nil
  item.kind = " " .. icon.glyph
  item.kind_hl_group = icon_hl
  kind = kind:lower()
  item.menu = string.rep(" ", KIND_WIDTH - #kind) .. kind .. " "
  item.menu_hl_group = "CmpItemKind"
  return item
end

-- The selected row: the bar in the first cell, the icon in its colour, the label bright and bold,
-- the kind bright, on the selection colour ('cursorline' as Visual: a background only, so the kind is not bold). cmp
-- turns 'cursorline' on only while an item is selected, on that item's row.
local select_ns = vim.api.nvim_create_namespace("nimblevim.completion.select")
local menu = { win = nil, keys_win = nil, keys_buf = nil, joins = nil }

local function draw_selected(_, win, buf)
  if win ~= menu.win or not vim.wo[win].cursorline then
    return false
  end
  local row = vim.api.nvim_win_get_cursor(win)[1] - 1
  local line = vim.api.nvim_buf_get_lines(buf, row, row + 1, false)[1] or ""
  local start = line:match("^%s*%S+ ()") or 2
  local label = line:sub(start):match("^(.-)%s+%S+%s*$") or ""
  local mark = require("nimblevim.ui.mark")
  vim.api.nvim_buf_set_extmark(buf, select_ns, row, 0, {
    virt_text = { { mark.bar, "NimbleSelectBar" } },
    virt_text_pos = "overlay",
    virt_text_win_col = 0,
    ephemeral = true,
    priority = 10000,
  })
  pcall(vim.api.nvim_buf_set_extmark, buf, select_ns, row, start - 1, {
    end_col = #line,
    hl_group = "CmpItemSelected",
    ephemeral = true,
    priority = 5000,
  })
  pcall(vim.api.nvim_buf_set_extmark, buf, select_ns, row, start - 1, {
    end_col = start - 1 + #label,
    hl_group = "NimbleSelect",
    ephemeral = true,
    priority = 5001,
  })
  return false
end

local function hide_keys()
  if menu.keys_win and vim.api.nvim_win_is_valid(menu.keys_win) then
    vim.api.nvim_win_close(menu.keys_win, true)
  end
  menu.joins = require("nimblevim.ui.frame").place_joins(menu.joins, {})
  menu.keys_win = nil
  menu.win = nil
end

-- The rule and key row under the menu, in a window of their own that closes the menu's frame, the
-- rule joined to its sides.
-- A menu above the cursor's line moves up to make room for them; one below gets shorter when they
-- would go past the screen.
local function show_keys(view)
  local ew = view.entries_win
  if not ew or not ew:visible() then
    return hide_keys()
  end
  if menu.win ~= ew.win then
    -- cmp can close the menu without saying so (when Vim's own menu opens).
    vim.api.nvim_create_autocmd("WinClosed", { pattern = tostring(ew.win), once = true, callback = hide_keys })
  end
  menu.win = ew.win
  local style = vim.deepcopy(ew.style)
  local need = 3
  if view.bottom_up then
    style.row = style.row - need
    if style.row < 0 then
      style.height = style.height + style.row
      style.row = 0
    end
  elseif style.row + 1 + style.height + need > vim.o.lines then
    style.height = vim.o.lines - need - 1 - style.row
  end
  if style.height < 1 then
    if menu.keys_win and vim.api.nvim_win_is_valid(menu.keys_win) then
      vim.api.nvim_win_close(menu.keys_win, true)
    end
    menu.joins = require("nimblevim.ui.frame").place_joins(menu.joins, {})
    menu.keys_win = nil
    return
  end
  if style.row ~= ew.style.row or style.height ~= ew.style.height then
    ew:open(style)
  end

  if not (menu.keys_buf and vim.api.nvim_buf_is_valid(menu.keys_buf)) then
    menu.keys_buf = vim.api.nvim_create_buf(false, true)
  end
  local buf = menu.keys_buf
  local width = style.width
  local keyrow = require("nimblevim.ui.keyrow")
  local text, hls = keyrow.line(KEYS, width, { pad = 1, gap = 3 })
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, { string.rep("─", width), text })
  vim.api.nvim_buf_clear_namespace(buf, select_ns, 0, -1)
  vim.api.nvim_buf_set_extmark(buf, select_ns, 0, 0, { end_row = 1, hl_group = "NimbleRule" })
  for _, h in ipairs(hls) do
    vim.api.nvim_buf_set_extmark(buf, select_ns, 1, h[1], { end_col = h[2], hl_group = h[3] })
  end
  local config = {
    relative = "editor",
    row = style.row + 1 + style.height,
    col = style.col,
    width = width,
    height = 2,
    zindex = style.zindex,
  }
  if menu.keys_win and vim.api.nvim_win_is_valid(menu.keys_win) then
    vim.api.nvim_win_set_config(menu.keys_win, config)
  else
    config.style = "minimal"
    config.border = KEYS_BORDER
    config.focusable = false
    config.noautocmd = true
    menu.keys_win = vim.api.nvim_open_win(buf, false, config)
    vim.wo[menu.keys_win].winhighlight = "Normal:NimbleFrame,FloatBorder:NimbleFrameBorder"
  end
  menu.joins = require("nimblevim.ui.frame").place_joins(
    menu.joins,
    { { config.row, config.col, "├" }, { config.row, config.col + width + 1, "┤" } },
    (config.zindex or 50) + 1
  )
end

-- The details box beside the menu, one blank column to its right (left of it when there is no
-- room): the docs as util/lsp.lua draws them, padded. nvim-cmp (checked against fe29aba) fills
-- and sizes the window inside docs_view.open(), so its content and size are replaced after it.
local details_ns = vim.api.nvim_create_namespace("nimblevim.completion.details")
-- The box is at least this wide inside its border (34 cells with it), as drawn for short docs.
local DETAILS_WIDTH = 32

local function details()
  local lsp = require("nimblevim.util.lsp")
  local frame = require("nimblevim.ui.frame")
  local docs_view = require("cmp.view.docs_view")
  if docs_view.nimblevim then
    return
  end
  docs_view.nimblevim = true
  local open = docs_view.open
  docs_view.open = function(self, e, view, bottom_up)
    -- cmp writes the docs again only for another entry.
    local fresh = e and (not self.entry or self.entry.id ~= e.id)
    open(self, e, view, bottom_up)
    local win = self.window.win
    if not (e and view and self.window:visible()) then
      return
    end
    local buf = self.window:get_buffer()
    if fresh or not self.nimblevim_size then
      vim.api.nvim_buf_call(buf, function()
        vim.cmd("syntax clear")
      end)
      pcall(vim.treesitter.stop, buf)
      vim.api.nvim_buf_clear_namespace(buf, -1, 0, -1)
      local width = lsp.put_docs(buf, details_ns, lsp.docs(e:get_documentation()), frame.pad)
      self.nimblevim_size = math.max(DETAILS_WIDTH, width + 2 * frame.pad + lsp.slack)
    end
    local config = vim.api.nvim_win_get_config(win)
    local left = config.col < view.col
    local room = left and view.col - 3 or vim.o.columns - config.col - 2
    local width = math.max(frame.pad + 1, math.min(self.nimblevim_size, room))
    -- Lines too long for the room wrap under their text (breakindent).
    local height = 0
    for _, line in ipairs(vim.api.nvim_buf_get_lines(buf, 0, -1, false)) do
      local over = vim.api.nvim_strwidth(line) - width
      height = height + 1 + (over > 0 and math.ceil(over / (width - frame.pad)) or 0)
    end
    vim.api.nvim_win_set_config(win, {
      relative = config.relative,
      row = config.row,
      col = left and view.col - width - 3 or config.col,
      width = width,
      height = math.max(1, math.min(height, vim.o.lines - config.row - 3)),
    })
    vim.wo[win].winhighlight = "Normal:NimbleFrame,FloatBorder:NimbleFrameBorder"
    vim.wo[win].breakindent = true
  end
end

-- Built inside a function so it can require cmp; other modules add sources through opts.
local function opts()
  local cmp = require("cmp")
  local luasnip = require("luasnip")

  return {
    preselect = false,
    snippet = {
      expand = function(args)
        luasnip.lsp_expand(args.body)
      end,
    },
    view = {
      entries = { name = "custom", selection_order = "near_cursor" },
    },
    window = {
      -- The label lines up with the word being typed: the border, the padding and the icon's three
      -- cells are left of it.
      completion = {
        border = MENU_BORDER,
        winhighlight = "Normal:NimbleFrame,FloatBorder:NimbleFrameBorder,CursorLine:Visual,Search:None",
        scrollbar = false,
        side_padding = 1,
        col_offset = -4,
      },
      documentation = {
        border = require("nimblevim.ui.frame").border,
        winhighlight = "Normal:NimbleFrame,FloatBorder:NimbleFrameBorder",
        col_offset = 1,
      },
    },
    formatting = {
      fields = { "kind", "abbr", "menu" },
      format = format,
      -- No "~" after a name that expands to a snippet: not drawn.
      expandable_indicator = false,
    },
    mapping = {
      ["<Tab>"] = cmp.mapping(function(fallback)
        if cmp.visible() then
          cmp.select_next_item()
        elseif luasnip.expand_or_jumpable() then
          luasnip.expand_or_jump()
        elseif has_words_before() then
          cmp.complete()
        else
          fallback()
        end
      end, { "i", "s" }),
      ["<S-Tab>"] = cmp.mapping(function(fallback)
        if cmp.visible() then
          cmp.select_prev_item()
        elseif luasnip.jumpable(-1) then
          luasnip.jump(-1)
        else
          fallback()
        end
      end, { "i", "s" }),
      ["<CR>"] = cmp.mapping.confirm({ select = false }),
    },
    sources = {
      { name = "luasnip" },
      { name = "nvim_lsp" },
      { name = "nvim_lsp_signature_help" },
      { name = "buffer" },
      { name = "path" },
    },
    experimental = {
      ghost_text = true,
    },
  }
end

local function config(_, o)
  require("luasnip.loaders.from_snipmate").lazy_load()
  local cmp = require("cmp")
  cmp.setup(o)
  vim.api.nvim_set_decoration_provider(select_ns, { on_win = draw_selected })
  details()
  cmp.event:on("menu_opened", function(ev)
    show_keys(ev.window)
  end)
  cmp.event:on("menu_closed", hide_keys)
  require("nimblevim.util.lsp").on_spec_change("nvim-cmp", require("cmp").setup)
end

return {
  id = "editor.completion",
  name = "Completion and snippets",
  group = "Editor",
  default = true,
  -- Set by nvim-cmp from the mapping in opts(), listed here.
  keys = {
    {
      { "i", "s" },
      "<Tab>",
      desc = "Completion: next item, or expand a snippet or go to its next field",
      builtin = "nvim-cmp",
    },
    {
      { "i", "s" },
      "<S-Tab>",
      desc = "Completion: previous item, or the snippet's previous field",
      builtin = "nvim-cmp",
    },
    { "i", "<CR>", desc = "Completion: accept the selected item", builtin = "nvim-cmp" },
  },
  plugins = function()
    return {
      {
        "hrsh7th/nvim-cmp",
        event = "InsertEnter",
        dependencies = {
          "hrsh7th/cmp-nvim-lsp",
          "hrsh7th/cmp-nvim-lsp-signature-help",
          "hrsh7th/cmp-buffer",
          "hrsh7th/cmp-path",
          "L3MON4D3/LuaSnip",
          "saadparwaiz1/cmp_luasnip",
        },
        opts = opts,
        config = config,
      },
      {
        "neovim/nvim-lspconfig",
        optional = true,
        opts = function(_, opts)
          opts.capabilities =
            vim.tbl_deep_extend("force", opts.capabilities or {}, require("cmp_nvim_lsp").default_capabilities())
        end,
      },
    }
  end,
}
