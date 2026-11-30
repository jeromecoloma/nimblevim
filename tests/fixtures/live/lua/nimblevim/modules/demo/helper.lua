return {
  id = "demo.helper",
  name = "Live demo helper",
  group = "Demo",
  default = false,
  keys = {
    { "n", "<leader>zh", "<cmd>let g:nimblevim_live_helper = 1<cr>", desc = "Live demo helper" },
    { "n", "<leader>zu", "<cmd>let g:nimblevim_live_helper = 2<cr>", desc = "Live demo key the user replaces" },
  },
}
