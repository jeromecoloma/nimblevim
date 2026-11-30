return {
  id = "fixture.on",
  name = "On by default",
  group = "Fixture",
  default = true,
  needs = { "fixture.base" },
  settings = {
    size = { choices = { "s", "m", "l" }, default = "m" },
    depth = { default = 2 },
  },
}
