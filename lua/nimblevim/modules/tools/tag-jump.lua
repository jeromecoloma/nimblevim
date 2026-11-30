return {
  id = "tools.tag-jump",
  name = "Tag jumps",
  group = "Tools",
  default = true,
  needs = { "editor.syntax" },
  keys = {
    { "n", "<leader>jp", desc = "Jump to the parent tag" },
    { "n", "<leader>js", desc = "Jump to the previous sibling tag" },
    { "n", "<leader>jS", desc = "Jump to the next sibling tag" },
    { "n", "<leader>jc", desc = "Jump to the child tag" },
  },
}
