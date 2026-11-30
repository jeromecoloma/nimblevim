return {
  id = "demo.offline",
  name = "Offline install demo",
  group = "Demo",
  default = false,
  keys = {
    { "n", "<leader>zo", "<cmd>echo 'offline'<cr>", desc = "Offline install demo key" },
  },
  plugins = function()
    return {
      { url = "file://" .. vim.env.NIMBLEVIM_LIVE_REPOS .. "/offline", name = "nimblevim-offline" },
    }
  end,
}
