-- Parent, sibling and child tag jumps on Neovim's own tree-sitter, in place of jump-tag, which
-- needs nvim-treesitter's ts_utils (gone from the main branch). HTML, Vue, Blade, JSX and TSX.
local ELEMENT = {
  element = true,
  template_element = true,
  script_element = true,
  style_element = true,
  jsx_element = true,
  jsx_self_closing_element = true,
  jsx_fragment = true,
}
local NAME = { tag_name = true, identifier = true, member_expression = true, nested_identifier = true }

local function element(node)
  while node and not ELEMENT[node:type()] do
    node = node:parent()
  end
  return node
end

-- The tag name in the element's opening tag, or the element itself (a JSX fragment has no name).
local function name(el)
  for _, node in ipairs({ el, el:named_child(0) }) do
    for child in node:iter_children() do
      if child:named() and NAME[child:type()] then
        return child
      end
    end
  end
  return el
end

local function sibling(el, step)
  repeat
    el = el[step](el)
  until not el or ELEMENT[el:type()]
  return el
end

local function child(el)
  for node in el:iter_children() do
    if ELEMENT[node:type()] then
      return node
    end
  end
end

local function jump(find)
  return function()
    local parser = vim.treesitter.get_parser(0, nil, { error = false })
    if not parser then
      return vim.notify("Tag jumps: no tree-sitter parser for this file", vim.log.levels.WARN)
    end
    parser:parse(true)
    local here = element(vim.treesitter.get_node({ ignore_injections = false }))
    local target = here and find(here)
    if target then
      local row, col = name(target):start()
      vim.cmd("normal! m'")
      vim.api.nvim_win_set_cursor(0, { row + 1, col })
    end
  end
end

return {
  id = "tools.tag-jump",
  name = "Tag jumps",
  group = "Tools",
  default = true,
  needs = { "editor.syntax" },
  keys = {
    {
      "n",
      "<leader>jp",
      jump(function(el)
        return element(el:parent())
      end),
      desc = "Jump to the parent tag",
    },
    {
      "n",
      "<leader>js",
      jump(function(el)
        return sibling(el, "prev_named_sibling")
      end),
      desc = "Jump to the previous sibling tag",
    },
    {
      "n",
      "<leader>jS",
      jump(function(el)
        return sibling(el, "next_named_sibling")
      end),
      desc = "Jump to the next sibling tag",
    },
    { "n", "<leader>jc", jump(child), desc = "Jump to the child tag" },
  },
  plugins = function()
    return {
      { "nvim-treesitter/nvim-treesitter", opts = { ensure_installed = { "html" } } },
    }
  end,
}
