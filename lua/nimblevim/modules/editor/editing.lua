local function treesj(fn)
  return function()
    require("treesj")[fn]()
  end
end

-- gc on the sentence (as). Code has few full stops, so a sentence runs back to the blank line before
-- it. A PHP opening tag there is left out: commented, it would turn the rest of the file into HTML.
local function comment_sentence()
  local view = vim.fn.winsaveview()
  vim.cmd("normal! vas\27")
  local first, last = vim.fn.line("'<"), vim.fn.line("'>")
  vim.fn.winrestview(view)
  if first < last and first ~= view.lnum and vim.fn.getline(first):match("^%s*<%?php%s*$") then
    first = first + 1
  end
  vim.cmd(("normal %dGV%dGgc"):format(first, last))
end

return {
  id = "editor.editing",
  name = "Comment, surround, pairs, split/join",
  group = "Editor",
  default = true,
  needs = { "editor.syntax" },
  keys = {
    { "n", "<C-/><C-/>", "gcc", remap = true, desc = "Comment the line" },
    { "x", "<C-/><C-/>", "gc", remap = true, desc = "Comment the line" },
    { "n", "<C-_><C-_>", "gcc", remap = true, desc = "Comment the line (Ctrl-/ sent as <C-_>)" },
    { "x", "<C-_><C-_>", "gc", remap = true, desc = "Comment the line (Ctrl-/ sent as <C-_>)" },
    { "n", "<C-/>s", comment_sentence, desc = "Comment the sentence" },
    { "n", "<C-_>s", comment_sentence, desc = "Comment the sentence (Ctrl-/ sent as <C-_>)" },
    { "n", "<C-/>f", "gcaf", remap = true, desc = "Comment the function" },
    { "n", "<C-_>f", "gcaf", remap = true, desc = "Comment the function (Ctrl-/ sent as <C-_>)" },
    { "n", "gS", treesj("toggle"), desc = "Split or join code" },
    -- nvim-surround's own keys, listed here and set by the plugin. The Keys tab says "surround's
    -- own": the plugin's full name leaves no room for the modes column in an 80-column terminal.
    { "n", "ys", desc = "Surround: add around a motion", builtin = "surround", wait = true },
    { "n", "yss", desc = "Surround: add around the line", builtin = "surround", wait = true },
    { "n", "yS", desc = "Surround: add around a motion, on new lines", builtin = "surround", wait = true },
    { "n", "ySS", desc = "Surround: add around the line, on new lines", builtin = "surround", wait = true },
    { "n", "ds", desc = "Surround: delete", builtin = "surround" },
    { "n", "cs", desc = "Surround: change", builtin = "surround" },
    { "n", "cS", desc = "Surround: change, on new lines", builtin = "surround" },
    { "x", "S", desc = "Surround: add around the selection", builtin = "surround" },
    { "x", "gS", desc = "Surround: add around the selection, on new lines", builtin = "surround" },
    { "i", "<C-g>s", desc = "Surround: add around the cursor", builtin = "surround" },
    { "i", "<C-g>S", desc = "Surround: add around the cursor, on new lines", builtin = "surround" },
  },
  plugins = function()
    return {
      { "folke/ts-comments.nvim", event = "VeryLazy", opts = {} },
      { "kylechui/nvim-surround", version = "^4.0.0", event = "VeryLazy" },
      { "windwp/nvim-autopairs", event = "InsertEnter", opts = {} },
      -- :Rename, :Move, :Delete, :Chmod, :SudoWrite and the rest; chmod +x on new scripts.
      { "tpope/vim-eunuch", event = "VeryLazy" },
      {
        "Wansmer/treesj",
        lazy = true,
        opts = {
          use_default_keymaps = false,
        },
      },
    }
  end,
}
