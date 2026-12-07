local function textobject(capture)
  return function()
    require("nvim-treesitter-textobjects.select").select_textobject(capture, "textobjects")
  end
end

local function move(fn, capture)
  return function()
    require("nvim-treesitter-textobjects.move")[fn](capture, "textobjects")
  end
end

local function swap(fn)
  return function()
    require("nvim-treesitter-textobjects.swap")[fn]("@parameter.inner")
  end
end

local function update()
  require("nimblevim.util.treesitter").update()
end

local function setup(_, opts)
  require("nimblevim.util.treesitter").setup(opts)
end

-- These ftplugins set buffer-local ]] [[ ]m [m, which would hide the jumps below.
local function no_ftplugin_maps()
  for _, ft in ipairs({ "php", "python", "rust" }) do
    vim.g["no_" .. ft .. "_maps"] = true
  end
end

local function selection(fn)
  return function()
    require("nimblevim.util.treesitter")[fn]()
  end
end

return {
  id = "editor.syntax",
  name = "Syntax and text objects",
  group = "Editor",
  default = true,
  tools = { "tree-sitter-cli" },
  keys = {
    { { "o", "x" }, "io", textobject("@conditional.inner"), desc = "Inside if-block" },
    { { "o", "x" }, "ao", textobject("@conditional.outer"), desc = "Around if-block" },
    { { "o", "x" }, "if", textobject("@function.inner"), desc = "Inside function" },
    { { "o", "x" }, "af", textobject("@function.outer"), desc = "Around function" },
    { { "o", "x" }, "ic", textobject("@class.inner"), desc = "Inside class" },
    { { "o", "x" }, "ac", textobject("@class.outer"), desc = "Around class" },
    { { "o", "x" }, "im", textobject("@method.inner"), desc = "Inside method" },
    { { "o", "x" }, "am", textobject("@method.outer"), desc = "Around method" },
    { { "o", "x" }, "an", textobject("@method.name"), desc = "Method name" },
    { { "o", "x" }, "ia", textobject("@parameter.inner"), desc = "Inside parameter" },
    { { "o", "x" }, "aa", textobject("@parameter.outer"), desc = "Around parameter" },
    { { "o", "x" }, "il", textobject("@loop.inner"), desc = "Inside loop" },
    { { "o", "x" }, "al", textobject("@loop.outer"), desc = "Around loop" },
    { { "o", "x" }, "a/", textobject("@comment.outer"), desc = "Around comment" },
    { { "o", "x" }, "ix", textobject("@attribute.inner"), desc = "Inside HTML attribute" },
    { { "o", "x" }, "ax", textobject("@attribute.outer"), desc = "Around HTML attribute" },
    { { "n", "x", "o" }, "]f", move("goto_next_start", "@function.outer"), desc = "Next function" },
    { { "n", "x", "o" }, "[f", move("goto_previous_start", "@function.outer"), desc = "Previous function" },
    { { "n", "x", "o" }, "]m", move("goto_next_start", "@method.outer"), desc = "Next method" },
    { { "n", "x", "o" }, "[m", move("goto_previous_start", "@method.outer"), desc = "Previous method" },
    { { "n", "x", "o" }, "]]", move("goto_next_start", "@class.outer"), desc = "Next class" },
    { { "n", "x", "o" }, "[[", move("goto_previous_start", "@class.outer"), desc = "Previous class" },
    { "x", "v", selection("grow"), desc = "Grow the selection to the next syntax node" },
    { "x", "V", selection("shrink"), desc = "Shrink the selection back" },
    { "n", "<leader>>", swap("swap_next"), desc = "Swap a parameter right" },
    { "n", "<leader><", swap("swap_previous"), desc = "Swap a parameter left" },
  },
  plugins = function()
    return {
      {
        "nvim-treesitter/nvim-treesitter",
        branch = "main",
        -- The last main commit that runs on Nvim 0.11 ("tests: add stable Nvim", 2026-04-01).
        commit = vim.fn.has("nvim-0.12") == 0 and "90cd6580e720caedacb91fdd587b747a6e77d61f" or nil,
        lazy = false,
        build = update,
        opts_extend = { "ensure_installed" },
        opts = {
          ensure_installed = {
            "bash", -- .env files (config/filetypes.lua)
            "diff",
            "git_config",
            "git_rebase",
            "gitattributes",
            "gitcommit",
            "gitignore",
            "regex",
          },
        },
        config = setup,
      },
      {
        "nvim-treesitter/nvim-treesitter-textobjects",
        branch = "main",
        lazy = true,
        init = no_ftplugin_maps,
        opts = { select = { lookahead = true } },
      },
    }
  end,
}
