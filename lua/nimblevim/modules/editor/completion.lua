local SOURCE_NAMES = {
  buffer = "Buffer",
  nvim_lsp = "LSP",
  nvim_lsp_signature_help = "Signature",
  luasnip = "LuaSnip",
  nvim_lua = "Lua",
  path = "Path",
}

local function has_words_before()
  local line, col = unpack(vim.api.nvim_win_get_cursor(0))
  return col ~= 0 and vim.api.nvim_buf_get_lines(0, line - 1, line, true)[1]:sub(col, col):match("%s") == nil
end

-- Kind and source in the menu; Tailwind colour items are shown in their colour.
local function before(entry, item)
  item.menu = "  " .. item.kind .. " (" .. (SOURCE_NAMES[entry.source.name] or entry.source.name) .. ")"
  item.menu_hl_group = "SpecialComment"
  item.abbr = item.abbr:match("^%s*(.*)")
  local doc = entry.completion_item.documentation
  if item.kind == "Color" and type(doc) == "string" then
    local _, _, r, g, b = doc:find("^rgb%((%d+), (%d+), (%d+)")
    if r then
      local color = ("%02x%02x%02x"):format(r, g, b)
      local group = "Tw_" .. color
      if vim.fn.hlID(group) < 1 then
        vim.api.nvim_set_hl(0, group, { fg = "#" .. color })
      end
      item.kind_hl_group = group
    end
  end
  return item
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
      completion = { col_offset = -2 },
    },
    formatting = {
      fields = { "kind", "abbr", "menu" },
      format = require("lspkind").cmp_format({ mode = "symbol", before = before }),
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
  require("cmp").setup(o)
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
          "onsails/lspkind.nvim",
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
