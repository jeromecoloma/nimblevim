-- A plugin first listed after startup (this module switched on live) loads at once, because the
-- events that would load it have already fired for the open buffers.
local function now_if_live(spec)
  if vim.v.vim_did_enter == 1 then
    spec.lazy = false
  end
  return spec
end

local function config(_, opts)
  local colorizer = require("colorizer")
  -- A swatch in the colour before each colour value.
  opts.options.display = {
    mode = "virtualtext",
    virtualtext = { char = require("nimblevim.ui.icons").get("markdown.swatch").glyph, position = "before" },
  }
  -- In Markdown the value sits on its colour as before, dark text on a light colour and bright on
  -- a dark one: render-markdown sizes a code block by its text, so a swatch would push a line's
  -- last cells under the block's edge.
  local theme = require("nimblevim.theme")
  opts.filetypes = {
    "*",
    markdown = {
      display = {
        mode = "background",
        background = { bright_fg = theme.color("bg_deep"), dark_fg = theme.color("fg_bright") },
      },
    },
  }
  colorizer.setup(opts)
  -- Buffers already open had their FileType, which is when colorizer attaches.
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_loaded(buf) and vim.bo[buf].buftype == "" and vim.bo[buf].filetype ~= "" then
      colorizer.attach_to_buffer(buf)
    end
  end
end

return {
  id = "ui.colorizer",
  name = "Colour previews",
  group = "Look",
  default = true,
  plugins = function()
    return {
      now_if_live({
        "catgoose/nvim-colorizer.lua",
        event = "BufReadPre",
        opts = {
          options = {
            parsers = { names = { enable = false }, tailwind = { enable = true } },
          },
        },
        config = config,
      }),
    }
  end,
}
