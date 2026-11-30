return {
  id = "git.signs",
  name = "Change markers, preview, blame",
  group = "Git",
  default = true,
  keys = {
    { "n", "]h", desc = "Next change" },
    { "n", "[h", desc = "Previous change" },
    { "n", "gp", desc = "Preview the change" },
    { "n", "gb", desc = "Blame this line" },
  },
}
