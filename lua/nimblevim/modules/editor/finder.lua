local function find(name)
  return function()
    require("nimblevim.util.finder")[name]()
  end
end

local function opts()
  return require("nimblevim.util.finder").opts()
end

local function config(_, o)
  local telescope = require("telescope")
  telescope.setup(o)
  telescope.load_extension("live_grep_args")
  pcall(telescope.load_extension, "fzf")
end

return {
  id = "editor.finder",
  name = "Finder",
  group = "Editor",
  default = true,
  keys = {
    { "n", "<C-p>", find("files"), desc = "Find a file" },
    { "n", "<leader>F", find("all_files"), desc = "Find a file, including ignored ones" },
    { "n", "<leader>g", find("grep"), desc = "Search text in files" },
    { "n", "<leader>b", find("buffers"), desc = "List open buffers" },
    { "n", "<leader>h", find("recent"), desc = "Recent files" },
    { "n", "<leader>s", find("symbols"), desc = "Symbols in this file" },
    { "n", ",f", find("functions"), desc = "Functions in this file" },
  },
  plugins = function()
    return {
      {
        "nvim-telescope/telescope.nvim",
        cmd = "Telescope",
        dependencies = {
          "nvim-lua/plenary.nvim",
          "nvim-tree/nvim-web-devicons",
          { "nvim-telescope/telescope-live-grep-args.nvim", version = "^1.0.0" },
          { "nvim-telescope/telescope-fzf-native.nvim", build = "make" },
        },
        opts = opts,
        config = config,
      },
    }
  end,
}
