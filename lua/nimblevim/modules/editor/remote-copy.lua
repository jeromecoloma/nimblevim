return {
  id = "editor.remote-copy",
  name = "Copy over SSH",
  group = "Editor",
  default = true,
  keys = {
    {
      { "n", "x" },
      "<leader>y",
      function()
        return require("nimblevim.util.remote_copy").operator()
      end,
      expr = true,
      desc = "Copy through the terminal, for SSH",
      wait = true,
    },
    {
      "n",
      "<leader>yy",
      function()
        return require("nimblevim.util.remote_copy").line()
      end,
      expr = true,
      desc = "Copy the line through the terminal, for SSH",
      wait = true,
    },
  },
}
