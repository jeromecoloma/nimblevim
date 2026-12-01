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
      local _, win = vim.diagnostic.open_float()
      if not win then
        return
      end
      -- Esc closes the popup, from the file or from inside it, then goes back to what it was.
      local buf = vim.api.nvim_get_current_buf()
      local had = vim.fn.maparg("<Esc>", "n", false, true)
      vim.keymap.set("n", "<Esc>", function()
        pcall(vim.api.nvim_win_close, win, true)
      end, { buffer = buf, nowait = true, desc = "Close the diagnostic popup" })
      vim.api.nvim_create_autocmd("WinClosed", {
        pattern = tostring(win),
        once = true,
        callback = function()
          if vim.api.nvim_buf_is_valid(buf) then
            pcall(vim.keymap.del, "n", "<Esc>", { buffer = buf })
            if had.buffer == 1 then
              vim.fn.mapset("n", false, had)
            end
          end
        end,
      })
    end,
    desc = "Show the diagnostic in a popup (Esc closes it)",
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
  { "n", "K", desc = "Hover docs", builtin = true },
  { "n", "[d", desc = "Previous diagnostic", builtin = true },
  { "n", "]d", desc = "Next diagnostic", builtin = true },
  { "n", "gi", desc = "Insert where you last stopped", builtin = true },
  { "n", "ga", desc = "Show the character code", builtin = true },
  { "n", "gJ", desc = "Join lines without spaces", builtin = true },
  { { "o", "x" }, "it", desc = "Inside an HTML tag", builtin = true },
  { { "o", "x" }, "at", desc = "Around an HTML tag", builtin = true },
}
