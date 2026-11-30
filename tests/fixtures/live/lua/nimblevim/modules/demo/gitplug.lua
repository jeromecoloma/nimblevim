return {
  id = "demo.gitplug",
  name = "Live install demo",
  group = "Demo",
  default = false,
  plugins = function()
    return {
      { url = "file://" .. vim.env.NIMBLEVIM_LIVE_REPOS .. "/gitplug", name = "nimblevim-gitplug" },
    }
  end,
}
