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
        main = "diffview",
        -- A line deleted on the left gets DiffviewDiffAddAsDelete instead of DiffAdd.
        opts = { enhanced_diff_hl = true },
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
