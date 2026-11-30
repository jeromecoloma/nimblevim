return {
  id = "ai.sidekick",
  name = "Sidekick",
  group = "AI",
  default = false,
  keys = {
    { "n", "<leader>aa", desc = "AI assistant: show or hide" },
    { "n", "<leader>ac", desc = "AI assistant: Claude" },
    { "n", "<leader>as", desc = "AI assistant: pick a tool" },
    { { "n", "x" }, "<leader>at", desc = "AI assistant: send this" },
    { "n", "<leader>af", desc = "AI assistant: send the file" },
    { "x", "<leader>av", desc = "AI assistant: send the selection" },
    { { "n", "x" }, "<leader>ap", desc = "AI assistant: pick a prompt" },
  },
}
