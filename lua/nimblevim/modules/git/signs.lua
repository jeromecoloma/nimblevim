local function gitsigns(fn, ...)
  local args = { ... }
  return function()
    require("gitsigns")[fn](unpack(args))
  end
end

return {
  id = "git.signs",
  name = "Change markers, preview, blame",
  group = "Git",
  default = true,
  keys = {
    { "n", "]h", gitsigns("nav_hunk", "next"), desc = "Next change" },
    { "n", "[h", gitsigns("nav_hunk", "prev"), desc = "Previous change" },
    { "n", "gp", gitsigns("preview_hunk"), desc = "Preview the change" },
    { "n", "gb", gitsigns("blame_line"), desc = "Blame this line" },
  },
  plugins = function()
    return {
      {
        "lewis6991/gitsigns.nvim",
        event = "VeryLazy",
        cmd = "Gitsigns",
        opts = {
          preview_config = {
            border = { "", "", "", " " },
          },
          current_line_blame = false,
          current_line_blame_opts = {
            virt_text = true,
            virt_text_pos = "eol",
            delay = 1000,
            ignore_whitespace = false,
          },
          signs = {
            add = { text = "│" },
            change = { text = "│" },
            delete = { text = "_" },
            topdelete = { text = "‾" },
            changedelete = { text = "┄" },
            untracked = { text = "┊" },
          },
        },
      },
    }
  end,
}
