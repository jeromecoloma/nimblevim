-- copilot.vim inline suggestions, as the old config had them: Ctrl-e accepts (Enter when there is
-- none), <Tab> stays with the completion menu, and the other keys are copilot.vim's own defaults,
-- set here so the panel lists them. Signing in is :Copilot setup.
local function accept()
  local ok, keys = pcall(vim.fn["copilot#Accept"], "\r")
  return ok and keys or "\r"
end

local function dismiss()
  pcall(vim.fn["copilot#Dismiss"])
  return "<C-]>"
end

return {
  id = "ai.copilot",
  name = "Copilot inline",
  group = "AI",
  default = false,
  keys = {
    { "i", "<C-e>", accept, expr = true, replace_keycodes = false, desc = "Copilot: accept the suggestion" },
    { "i", "<C-]>", dismiss, expr = true, desc = "Copilot: dismiss the suggestion" },
    { "i", "<M-]>", "<Plug>(copilot-next)", remap = true, desc = "Copilot: next suggestion" },
    { "i", "<M-[>", "<Plug>(copilot-previous)", remap = true, desc = "Copilot: previous suggestion" },
    { "i", "<M-\\>", "<Plug>(copilot-suggest)", remap = true, desc = "Copilot: ask for a suggestion" },
    { "i", "<M-Right>", "<Plug>(copilot-accept-word)", remap = true, desc = "Copilot: accept one word" },
    { "i", "<M-C-Right>", "<Plug>(copilot-accept-line)", remap = true, desc = "Copilot: accept one line" },
  },
  plugins = function()
    return {
      {
        "github/copilot.vim",
        event = "InsertEnter",
        cmd = "Copilot",
        init = function()
          vim.g.copilot_no_tab_map = true
        end,
        -- copilot.vim starts its server on VimEnter, which has passed when it loads here.
        config = function()
          if vim.v.vim_did_enter == 1 then
            vim.fn["copilot#Init"]()
          end
        end,
      },
    }
  end,
}
