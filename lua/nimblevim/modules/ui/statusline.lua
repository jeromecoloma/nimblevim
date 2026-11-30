-- A plugin first listed after startup (this module switched on live) loads at once, because
-- VeryLazy has already fired.
local function now_if_live(spec)
  if vim.v.vim_did_enter == 1 then
    spec.lazy = false
  end
  return spec
end

local function fg(name)
  local hl = vim.api.nvim_get_hl(0, { name = name, link = false })
  return hl.fg and { fg = ("#%06x"):format(hl.fg) } or nil
end

-- The noice parts show only while ui.messages has loaded noice.
local function noice(part)
  return function()
    return require("noice").api.status[part].get()
  end, function()
    return package.loaded["noice"] ~= nil and require("noice").api.status[part].has()
  end
end

local function opts()
  local command, has_command = noice("command")
  local mode, has_mode = noice("mode")
  return {
    options = {
      section_separators = "",
      component_separators = "",
      theme = "auto",
      disabled_filetypes = { statusline = { "dashboard", "alpha", "starter", "Outline" } },
    },
    sections = {
      lualine_a = { "mode" },
      lualine_b = { "branch" },
      lualine_c = {
        "filename",
        {
          "diagnostics",
          symbols = { error = " ", warn = " ", info = " ", hint = " " },
        },
      },
      lualine_x = {
        { command, cond = has_command, color = fg("Statement") },
        { mode, cond = has_mode, color = { fg = "#0f0f14", bg = "#166775" } },
        {
          "diff",
          symbols = { added = " ", modified = " ", removed = " " },
          -- From git.signs when it is on; without gitsigns there is no count.
          source = function()
            local gitsigns = vim.b.gitsigns_status_dict
            if gitsigns then
              return { added = gitsigns.added, modified = gitsigns.changed, removed = gitsigns.removed }
            end
          end,
        },
      },
      lualine_y = {
        { "filetype", colored = true, icon_only = false, color = { bg = "#191E2D", fg = "#7AA2F7" } },
        "encoding",
        '(vim.bo.expandtab and "␠ " or "⇥ ") .. vim.bo.shiftwidth',
      },
    },
    extensions = { "neo-tree", "lazy" },
  }
end

return {
  id = "ui.statusline",
  name = "Status line",
  group = "Look",
  default = true,
  plugins = function()
    return {
      now_if_live({
        "nvim-lualine/lualine.nvim",
        event = "VeryLazy",
        dependencies = { "nvim-tree/nvim-web-devicons" },
        init = function()
          -- An empty status line until lualine draws its own.
          vim.o.statusline = " "
        end,
        opts = opts,
      }),
    }
  end,
}
