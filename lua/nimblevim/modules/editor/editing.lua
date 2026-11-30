local function treesj(fn)
  return function()
    require("treesj")[fn]()
  end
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
    { "n", "<C-/>s", "gcas", remap = true, desc = "Comment the sentence" },
    { "n", "<C-_>s", "gcas", remap = true, desc = "Comment the sentence (Ctrl-/ sent as <C-_>)" },
    { "n", "<C-/>f", "gcaf", remap = true, desc = "Comment the function" },
    { "n", "<C-_>f", "gcaf", remap = true, desc = "Comment the function (Ctrl-/ sent as <C-_>)" },
    { "n", "gS", treesj("toggle"), desc = "Split or join code" },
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
