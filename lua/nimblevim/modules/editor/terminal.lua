local HIDE = "<C-\\><C-n><cmd>lua require('nimblevim.util.terminal').toggle()<cr>"

return {
  id = "editor.terminal",
  name = "Floating terminal",
  group = "Editor",
  default = true,
  keys = {
    {
      "n",
      "<leader>/",
      function()
        require("nimblevim.util.terminal").toggle()
      end,
      desc = "Open the floating terminal",
    },
    { "t", "<C-/>", HIDE, desc = "Hide the floating terminal" },
    { "t", "<C-_>", HIDE, desc = "Hide the floating terminal (Ctrl-/ sent as <C-_>)" },
  },
}
