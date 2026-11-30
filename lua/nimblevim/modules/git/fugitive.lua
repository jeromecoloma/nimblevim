-- A plugin first listed after startup (this module switched on live) loads at once, because
-- VeryLazy has already fired.
local function now_if_live(spec)
  if vim.v.vim_did_enter == 1 then
    spec.lazy = false
  end
  return spec
end

return {
  id = "git.fugitive",
  name = "Git commands (fugitive)",
  group = "Git",
  default = false,
  plugins = function()
    return {
      now_if_live({ "tpope/vim-fugitive", event = "VeryLazy", cmd = { "G", "Git" } }),
    }
  end,
}
