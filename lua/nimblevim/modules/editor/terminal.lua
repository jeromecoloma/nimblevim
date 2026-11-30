return {
  id = "editor.terminal",
  name = "Floating terminal",
  group = "Editor",
  default = true,
  keys = {
    { "n", "<leader>/", desc = "Open the floating terminal" },
    { "t", "<C-/>", desc = "Hide the floating terminal" },
    { "t", "<C-_>", desc = "Hide the floating terminal (Ctrl-/ sent as <C-_>)" },
  },
}
