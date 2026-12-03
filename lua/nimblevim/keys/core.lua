-- Keys no module owns. Declared under "core" and set by the key registry.
return {
  { "i", ";;", "<Esc>A;<Esc>", desc = "Add ; at the end of the line" },
  { "i", ",,", "<Esc>A,<Esc>", desc = "Add , at the end of the line" },
  { "n", ",v", "yyp", desc = "Duplicate the line" },
  {
    "x",
    ",v",
    -- Whole lines go below the last one. Otherwise gP puts the copy in front of the selection's
    -- start, which reads the same as a copy after it, and leaves the cursor on the second one. A
    -- yank keeps the cursor where it was, so `< finds the start.
    function()
      return vim.fn.mode() == "V" and "y'>p" or "y`<gP"
    end,
    expr = true,
    desc = "Duplicate the selection",
  },
  { "x", "<", "<gv", desc = "Indent left, keeping the selection" },
  { "x", ">", ">gv", desc = "Indent right, keeping the selection" },
  -- Visual P puts without changing the register, so p pastes the same text again.
  { "x", "p", "P", desc = "Paste over the selection, keeping what was copied" },
  {
    "n",
    "j",
    function()
      return vim.v.count == 0 and "gj" or "j"
    end,
    expr = true,
    desc = "Down a screen line on wrapped text; with a count, real lines",
  },
  {
    "n",
    "k",
    function()
      return vim.v.count == 0 and "gk" or "k"
    end,
    expr = true,
    desc = "Up a screen line on wrapped text; with a count, real lines",
  },
  { "n", "q:", "<cmd>q<cr>", desc = "Quit, like :q (not the command-line window)" },
  -- <C-g>U keeps the step inside the change, so . and u treat the insert as one.
  { "i", "<C-l>", "<C-g>U<Right>", desc = "Step over the next character" },
  {
    "n",
    "<C-j>",
    -- Not I<CR><Esc>: that leaves the indent behind on the line above.
    function()
      local row, col = unpack(vim.api.nvim_win_get_cursor(0))
      local count = vim.v.count1
      local ok, err = pcall(vim.api.nvim_buf_set_lines, 0, row - 1, row - 1, true, vim.fn["repeat"]({ "" }, count))
      if not ok then
        return vim.notify(err, vim.log.levels.WARN)
      end
      vim.api.nvim_win_set_cursor(0, { row + count, col })
    end,
    desc = "Push the line's text down, leaving an empty line above",
  },
  -- Backspace before the text takes a whole indent step (softtabstop), or joins at no indent.
  { "n", "<C-k>", "I<C-h><Esc>", desc = "Pull the line's text back an indent step, or onto the line above" },
  { "n", ",,a", "ggVG", desc = "Select all" },
  { "n", ",,y", "<cmd>%yank<cr>", desc = "Copy the whole file" },
  {
    "n",
    ",2",
    "<cmd>setlocal shiftwidth=2 softtabstop=2 tabstop=2 expandtab<cr>",
    desc = "Indent this file with 2 spaces",
  },
  {
    "n",
    ",4",
    "<cmd>setlocal shiftwidth=4 softtabstop=4 tabstop=4 expandtab<cr>",
    desc = "Indent this file with 4 spaces",
  },
  {
    "x",
    "<C-f>",
    [["hy:%s/\V<C-r>=substitute(escape(@h, '/\'), "\n", '\\n', 'g')<CR>//gc<Left><Left><Left>]],
    desc = "Replace the selection everywhere",
  },
  {
    "n",
    "<leader>cp",
    function()
      vim.fn.setreg("+", vim.fn.expand("%:p"))
    end,
    desc = "Copy this file's path",
  },
  {
    "n",
    "<leader>x",
    function()
      local _, err = vim.ui.open(vim.fn.expand("%:p"))
      if err then
        vim.notify(err, vim.log.levels.WARN)
      end
    end,
    desc = "Open the file in its default app",
  },
  { "n", "H", "<cmd>set hlsearch!<cr>", desc = "Toggle search highlight" },
  -- Ctrl-[ is the same key as Esc to Neovim.
  { "n", "<Esc>", "<cmd>nohlsearch<cr><Esc>", desc = "Clear the search highlight" },
  {
    "n",
    "<leader>d",
    function()
      require("nimblevim.util.lsp").diagnostic_popup()
    end,
    desc = "Show the diagnostic in a popup (Esc closes it)",
  },
  {
    "n",
    "K",
    function()
      require("nimblevim.util.lsp").hover()
    end,
    desc = "Hover docs",
  },
  {
    "n",
    "[d",
    function()
      require("nimblevim.util.lsp").diagnostic_jump(-1)
    end,
    desc = "Previous diagnostic, in its popup",
  },
  {
    "n",
    "]d",
    function()
      require("nimblevim.util.lsp").diagnostic_jump(1)
    end,
    desc = "Next diagnostic, in its popup",
  },

  {
    "n",
    ",m",
    function()
      require("nimblevim.panel").open("modules")
    end,
    desc = "Open the Nimble panel",
  },
  {
    "n",
    ",k",
    function()
      require("nimblevim.panel").open("keys")
    end,
    desc = "Key cheat sheet",
  },

  { "n", "grr", desc = "References", builtin = true },
  { "n", "gri", desc = "Implementations", builtin = true },
  { { "n", "x" }, "gra", desc = "Code action", builtin = true },
  { "n", "grn", desc = "Rename", builtin = true },
  { "n", "grt", desc = "Type definition", builtin = true },
  { "n", "gi", desc = "Insert where you last stopped", builtin = true },
  { "n", "ga", desc = "Show the character code", builtin = true },
  { "n", "gJ", desc = "Join lines without spaces", builtin = true },
  { { "o", "x" }, "it", desc = "Inside an HTML tag", builtin = true },
  { { "o", "x" }, "at", desc = "Around an HTML tag", builtin = true },
}
