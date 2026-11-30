return {
  id = "ui.rainbow",
  name = "Rainbow brackets",
  group = "Look",
  default = true,
  plugins = function()
    return {
      {
        "HiPhish/rainbow-delimiters.nvim",
        lazy = false,
        config = function()
          -- Switched on live: the buffers already open had their FileType, which is when it attaches.
          if vim.v.vim_did_enter == 1 then
            for _, buf in ipairs(vim.api.nvim_list_bufs()) do
              if vim.api.nvim_buf_is_loaded(buf) and vim.bo[buf].buftype == "" and vim.bo[buf].filetype ~= "" then
                pcall(require("rainbow-delimiters").enable, buf)
              end
            end
          end
        end,
      },
    }
  end,
}
