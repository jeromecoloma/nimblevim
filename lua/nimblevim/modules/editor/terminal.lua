local HIDE = "<C-\\><C-n><cmd>FloatermToggle<cr>"

return {
  id = "editor.terminal",
  name = "Floating terminal",
  group = "Editor",
  default = true,
  keys = {
    { "n", "<leader>/", "<cmd>FloatermToggle<cr>", desc = "Open the floating terminal" },
    { "t", "<C-/>", HIDE, desc = "Hide the floating terminal" },
    { "t", "<C-_>", HIDE, desc = "Hide the floating terminal (Ctrl-/ sent as <C-_>)" },
  },
  plugins = function()
    return {
      {
        "voldikss/vim-floaterm",
        cmd = { "FloatermToggle", "FloatermNew" },
        init = function()
          vim.g.floaterm_width = 0.8
          vim.g.floaterm_height = 0.8
        end,
      },
    }
  end,
}
