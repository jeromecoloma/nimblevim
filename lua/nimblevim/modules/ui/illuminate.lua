-- A plugin first listed after startup (this module switched on live) loads at once, because the
-- event that would load it has already fired.
local function now_if_live(spec)
  if vim.v.vim_did_enter == 1 then
    spec.lazy = false
  end
  return spec
end

local function config(_, opts)
  local illuminate = require("illuminate")
  illuminate.configure(opts)
  -- Its plugin file maps Alt-n, Alt-p and Alt-i before the options are read. They are not
  -- Nimble Vim keys, so the ones it set go again.
  local own = {
    { "n", "<M-n>", illuminate.goto_next_reference },
    { "n", "<M-p>", illuminate.goto_prev_reference },
    { "o", "<M-i>", illuminate.textobj_select },
    { "x", "<M-i>", illuminate.textobj_select },
  }
  for _, m in ipairs(own) do
    if vim.fn.maparg(m[2], m[1], false, true).callback == m[3] then
      vim.keymap.del(m[1], m[2])
    end
  end
end

return {
  id = "ui.illuminate",
  name = "Highlight word under cursor",
  group = "Look",
  default = true,
  plugins = function()
    return {
      now_if_live({
        "RRethy/vim-illuminate",
        event = "BufEnter",
        opts = { min_count_to_highlight = 2, delay = 1000, providers = { "lsp" }, disable_keymaps = true },
        config = config,
      }),
    }
  end,
}
