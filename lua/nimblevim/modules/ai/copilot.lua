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

-- The key row on the last screen line while a suggestion shows (ui/sidebar.lua), its title after
-- the Copilot icon. copilot.vim has no event for it, so each redraw looks for its suggestion's
-- extmark (id 1 in its namespace) in the current buffer; copilot.vim takes it away on leaving
-- insert mode.
local ROW = {
  title = "Copilot suggestion",
  title_hl = "NimbleKeyLabel",
  icon = "ui.copilot",
  hl = "Normal",
  pad = 2,
  keys = {
    { "<C-e>", "accept" },
    { "<C-]>", "dismiss" },
    { "<M-Right>", "accept one word" },
    { "<M-]>", "next suggestion" },
  },
}

local function key_row()
  local sidebar = require("nimblevim.ui.sidebar")
  local ns = vim.api.nvim_create_namespace("github-copilot")
  local shown, pending = false, false
  local function update()
    pending = false
    local mark = vim.api.nvim_buf_get_extmark_by_id(0, ns, 1, {})
    local showing = #mark > 0
    if showing ~= shown then
      shown = showing
      if showing then
        sidebar.show("copilot", ROW)
      else
        sidebar.hide("copilot")
      end
    end
  end
  vim.api.nvim_set_decoration_provider(vim.api.nvim_create_namespace("nimblevim.copilot"), {
    on_start = function()
      local showing = #vim.api.nvim_buf_get_extmark_by_id(0, ns, 1, {}) > 0
      if showing ~= shown and not pending then
        pending = true
        vim.schedule(update)
      end
      return false
    end,
  })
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
          key_row()
          if vim.v.vim_did_enter == 1 then
            vim.fn["copilot#Init"]()
          end
        end,
      },
    }
  end,
}
