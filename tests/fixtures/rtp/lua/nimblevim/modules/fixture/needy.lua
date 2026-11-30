return {
  id = "fixture.needy",
  name = "Needs others",
  group = "Fixture",
  default = false,
  needs = { "fixture.off", "fixture.base", "fixture.missing" },
}
