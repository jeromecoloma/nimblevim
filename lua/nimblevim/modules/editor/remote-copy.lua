return {
  id = "editor.remote-copy",
  name = "Copy over SSH",
  group = "Editor",
  default = true,
  keys = {
    { { "n", "x" }, "<leader>y", desc = "Copy through the terminal, for SSH", wait = true },
    { "n", "<leader>yy", desc = "Copy the line through the terminal, for SSH", wait = true },
  },
}
