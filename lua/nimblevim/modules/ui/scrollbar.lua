return {
  id = "ui.scrollbar",
  name = "Scrollbar",
  group = "Look",
  default = true,
  plugins = function()
    return {
      {
        "petertriho/nvim-scrollbar",
        lazy = false,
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
          scrollbar = {
            unit = "screenline",
            track = { highlight = "NimbleScrollTrack" },
            thumb = { blend = 0, highlight = "NimbleScrollThumb" },
          },
        },
      },
    }
  end,
}
