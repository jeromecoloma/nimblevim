-- diffview-plus is the maintained fork of sindrets/diffview.nvim: same Diffview* commands, same
-- "diffview" Lua module.
return {
  id = "git.diffview",
  name = "Diff viewer",
  group = "Git",
  default = false,
  plugins = function()
    return {
      {
        "dlyongemallo/diffview-plus.nvim",
        version = "*",
        cmd = {
          "DiffviewOpen",
          "DiffviewToggle",
          "DiffviewClose",
          "DiffviewFileHistory",
          "DiffviewDiffFiles",
          "DiffviewMergeFiles",
          "DiffviewDiffDirs",
          "DiffviewWorktreeOverview",
          "DiffviewFocusFiles",
          "DiffviewToggleFiles",
          "DiffviewRefresh",
          "DiffviewLog",
        },
      },
    }
  end,
}
