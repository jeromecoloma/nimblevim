vim.g.nimblevim_live_loaded = (vim.g.nimblevim_live_loaded or 0) + 1
vim.api.nvim_create_user_command("NimbleLiveDemo", function()
  vim.g.nimblevim_live_ran = true
end, {})
