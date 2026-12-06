-- The user's fork of nvim-scrollbar: its search marks check 'smartcase' once per search, not on
-- every SafeState, where the check redrew the window each time.
return {
  id = "ui.scrollbar",
  name = "Scrollbar",
  group = "Look",
  default = true,
  plugins = function()
    return {
      {
        "jeromecoloma/nvim-scrollbar",
        lazy = false,
        config = function(_, opts)
          require("scrollbar").setup(opts)
          require("nimblevim.ui.scroll_fill").setup()
          require("nimblevim.ui.scroll_marks").setup()
        end,
        opts = {
          exclude = {
            filetypes = {
              ["neo-tree"] = true,
              nimblestart = true,
              Outline = true,
              trouble = true,
              fugitive = true,
              DiffviewFiles = true,
              nimbletests = true,
            },
          },
          providers = { gitsigns = true },
          -- The cursor mark is blank and loses to every other mark. Matches are a heavy line,
          -- changes a thin one, each in its own colour; diagnostics in theirs, not the faded tint
          -- of their text beside the code.
          marks = {
            Cursor = { text = " ", priority = 99 },
            Search = { text = { "━" }, highlight = "NimbleMatch" },
            Error = { highlight = "DiagnosticError" },
            Warn = { highlight = "DiagnosticWarn" },
            Info = { highlight = "DiagnosticInfo" },
            Hint = { highlight = "DiagnosticHint" },
            GitAdd = { text = { "─" } },
            GitChange = { text = { "─" } },
            GitDelete = { text = { "─" } },
          },
          -- Marks sit by screen row, so virtual lines (table borders, the row above the code) count.
          -- No track: only the thumb and the marks cover the column, the rest shows the window
          -- below with its own background (the current line's band too). A blend of 1 keeps the
          -- thumb and the marks in their own colours: Neovim rounds the 1% mix away.
          scrollbar = {
            unit = "screenline",
            layout = { columns = { { "thumb", "marks" } } },
            overlap = { show_through = 1 },
            thumb = { blend = 0, highlight = "NimbleScrollThumb" },
          },
        },
      },
    }
  end,
}
