-- Run with: make test
-- The icon map (lua/nimblevim/ui/icons.lua) against the board kit's: every role, its codepoint and
-- colour, one glyph per meaning, one cell wide, a defined highlight group; and the lookups.
local root = vim.fn.getcwd()
vim.opt.rtp:prepend(root)

local function check(name, ok, detail)
  if not ok then
    io.stderr:write("FAIL " .. name .. (detail and (": " .. tostring(detail)) or "") .. "\n")
    os.exit(1)
  end
  io.stdout:write("ok   " .. name .. "\n")
end

vim.cmd.colorscheme("nimble")
local icons = require("nimblevim.ui.icons")

-- KIT.md "Icon map": role, codepoint, colour class. folder/folder open/folder empty are
-- folder.closed/open/empty here, the chevrons chevron.*, "git files" file.git, "text, default" file.text.
local KIT = {
  "file.php E608 Purple",
  "file.blade E73F Peach",
  "file.js E60C Amber",
  "file.ts E628 Blue",
  "file.vue E6A0 Teal",
  "file.css E614 Cyan",
  "file.html E60E Peach",
  "file.json E60B Amber",
  "file.yaml E6A8 Purple",
  "file.markdown E73E Text",
  "file.lua E620 Blue",
  "file.python E606 Amber",
  "file.rust E68B Peach",
  "file.dart E64C Cyan",
  "file.shell E691 Teal",
  "file.docker E650 Blue",
  "file.git E702 Peach",
  "file.env F4EC Amber",
  "file.lock E672 Muted",
  "file.image E60D Purple",
  "file.sql E64D Cyan",
  "file.toml E6B2 Peach",
  "file.text E64E Muted",
  "folder.closed E5FF Muted",
  "folder.open E5FE Bright",
  "folder.empty F114 Muted",
  "chevron.closed EAB6 Muted",
  "chevron.open EAB4 Muted",
  "git.branch EA68 Muted",
  "git.added EADC Leaf",
  "git.modified EADE Amber",
  "git.deleted EADF Red",
  "git.renamed EAE0 Blue",
  "git.untracked EB59 Purple",
  "git.ignored EADD Num",
  "git.staged EAB2 Leaf",
  "git.conflict EAFE Red",
  "git.commit EAFC Muted",
  "git.author EB99 Muted",
  "git.diff EAE1 Muted",
  "git.stash EA98 Muted",
  "diagnostic.error EA87 Red",
  "diagnostic.warning EA6C Amber",
  "diagnostic.info EA74 Blue",
  "diagnostic.hint EA61 Teal",
  "diagnostic.ok EBA4 Leaf",
  "diagnostic.diagnostics EAB3 Muted",
  "kind.class EB5B Cyan",
  "kind.interface EB61 Cyan",
  "kind.method EA8C Blue",
  "kind.function F0295 Blue",
  "kind.constructor F08EA Blue",
  "kind.property EB65 Teal",
  "kind.field EB5F Teal",
  "kind.variable EA88 Peach",
  "kind.constant EB5D Amber",
  "kind.enum EA95 Cyan",
  "kind.enum_member EB5E Teal",
  "kind.namespace EA8B Cyan",
  "kind.keyword EB62 Purple",
  "kind.snippet EB66 Muted",
  "kind.text EA93 Muted",
  "kind.file EB60 Muted",
  "kind.folder EA83 Muted",
  "mark.on F0135 Leaf",
  "mark.off F0131 Muted",
  "mark.chosen F043E Blue",
  "mark.not_chosen F0130 Muted",
  "mark.present EA71 Leaf",
  "mark.absent EBB5 Muted",
  "mark.modified F444 Amber",
  "mark.pending F43A Muted",
  "mark.running F0772 Blue",
  "mark.update EBFF Blue",
  "mark.locked EA75 Muted",
  "mark.recording EBA7 Red",
  "mark.pinned EBA0 Muted",
  "mark.none EABD Muted",
  "mark.more_below EA9A Muted",
  "ui.nimble_vim F032A Leaf",
  "ui.module EAE6 Muted",
  "ui.plugin EB29 Muted",
  "ui.tools EB6D Muted",
  "ui.keys EA65 Muted",
  "ui.settings EAF8 Muted",
  "ui.preset EBD2 Muted",
  "ui.health EB31 Muted",
  "ui.search EA6D Muted",
  "ui.filter EAF1 Muted",
  "ui.terminal EA85 Muted",
  "ui.repl F07B7 Muted",
  "ui.ai EC10 Muted",
  "ui.copilot EC1E Muted",
  "ui.chat EAC7 Muted",
  "ui.send EC0F Muted",
  "ui.test EA79 Muted",
  "ui.test_output EB9D Muted",
  "ui.play EB2C Muted",
  "ui.outline EB86 Muted",
  "ui.buffers EAF0 Muted",
  "ui.jump EBF8 Muted",
  "ui.multi_cursor F05E7 Muted",
  "ui.rename F0455 Muted",
  "ui.code_action EB13 Muted",
  "ui.restart EAD2 Muted",
  "ui.split_right EB56 Muted",
  "ui.split_below EB57 Muted",
  "ui.recent EA82 Muted",
  "ui.new_file EA7F Muted",
  "ui.new_folder EA80 Muted",
  "ui.quit EA6E Muted",
  "ui.help EB32 Muted",
  "ui.close EA76 Muted",
  "markdown.heading_1 F026B Blue",
  "markdown.heading_2 F026C Cyan",
  "markdown.heading_3 F026D Teal",
  "markdown.bullet EB8A Muted",
  "markdown.bullet_2 EC07 Muted",
  "markdown.link EB15 Blue",
  "markdown.quote EB33 Muted",
  "markdown.swatch F0764 Text",
  "reason.event EA86 Purple",
  "reason.start EB44 Teal",
  "reason.source EAE9 Cyan",
  "reason.filetype EA7B Peach",
  "reason.command EBC4 Amber",
  "reason.require F08B1 Peach",
  "heading.needs EB2D Muted",
  "heading.needed_by EB36 Muted",
  "heading.mode E62B Muted",
  "heading.choices EB85 Muted",
  "heading.value EA90 Muted",
  "heading.takes_effect EA77 Muted",
  "heading.saved_in EB4B Muted",
  "heading.what_for EB26 Muted",
  "heading.switches_on EA60 Muted",
  "heading.switches_off EB3B Muted",
  "heading.look_at EA70 Muted",
  "heading.gone_quiet F04B2 Muted",
  "heading.editor EA73 Muted",
  "heading.languages EAC4 Muted",
  "heading.look EB5C Muted",
}

local kit = {}
for _, line in ipairs(KIT) do
  local name, cp, colour = line:match("^(%S+) (%x+) (%a+)$")
  kit[#kit + 1] = { name = name, codepoint = tonumber(cp, 16), hl = "NimbleIcon" .. colour }
end
check("as many roles as the kit", #icons.roles == #kit, #icons.roles)
local wrong = {}
for i, want in ipairs(kit) do
  local got = icons.roles[i]
  if not (got and got.name == want.name and got.codepoint == want.codepoint and got.hl == want.hl) then
    wrong[#wrong + 1] = want.name
  end
end
check("every role has the kit's codepoint and colour, in its order", #wrong == 0, table.concat(wrong, ", "))

local seen, twice, wide, undefined = {}, {}, {}, {}
for _, r in ipairs(icons.roles) do
  if seen[r.glyph] then
    twice[#twice + 1] = r.name
  end
  seen[r.glyph] = true
  local cells = vim.fn.strdisplaywidth(r.glyph)
  if vim.fn.strchars(r.glyph) ~= 1 or cells ~= 1 or vim.fn.char2nr(r.glyph) ~= r.codepoint then
    wide[#wide + 1] = r.name
  end
  local hl = vim.api.nvim_get_hl(0, { name = r.hl, link = false })
  if not hl.fg or hl.bg then
    undefined[#undefined + 1] = r.name .. " " .. r.hl
  end
  if icons.get(r.name) ~= r then
    undefined[#undefined + 1] = r.name .. " by name"
  end
end
check("one glyph per meaning", #twice == 0, table.concat(twice, ", "))
check("each one character, one cell wide", #wide == 0, table.concat(wide, ", "))
check("each in a defined icon group, foreground only", #undefined == 0, table.concat(undefined, ", "))
check("an unknown name is nil", icons.get("ui.nothing") == nil)

local p = require("nimblevim.theme.palette")
local COLOURS = {
  Muted = p.muted,
  Bright = p.fg_bright,
  Text = p.fg,
  Leaf = p.leaf,
  Amber = p.number,
  Red = p.error,
  Blue = p.func,
  Cyan = p.type,
  Purple = p.keyword,
  Teal = p.property,
  Peach = p.param,
  Num = p.gutter,
}
local off = {}
for colour, want in pairs(COLOURS) do
  local fg = vim.api.nvim_get_hl(0, { name = "NimbleIcon" .. colour }).fg
  if ("#%06x"):format(fg or 0) ~= want then
    off[#off + 1] = colour
  end
end
check("the icon groups in the palette's colours", #off == 0, table.concat(off, ", "))

local function name(role)
  return role and role.name
end
local files = {
  ["app/Services/CartService.php"] = "file.php",
  ["resources/views/cart.blade.php"] = "file.blade",
  ["resources/js/cart.ts"] = "file.ts",
  ["App.vue"] = "file.vue",
  ["artisan"] = "file.shell",
  ["Dockerfile"] = "file.docker",
  ["compose.yml"] = "file.docker",
  ["docker-compose.yml"] = "file.docker",
  [".gitignore"] = "file.git",
  [".env"] = "file.env",
  [".env.example"] = "file.env",
  ["composer.lock"] = "file.lock",
  ["composer.json"] = "file.json",
  ["README.md"] = "file.markdown",
  ["notes.txt"] = "file.text",
  ["Makefile"] = "file.text",
  [""] = "file.text",
}
local bad = {}
for path, want in pairs(files) do
  if name(icons.file(path)) ~= want then
    bad[#bad + 1] = path .. " " .. tostring(name(icons.file(path)))
  end
end
check("files by name and extension, text for the rest", #bad == 0, table.concat(bad, ", "))
check(
  "folders",
  name(icons.folder()) == "folder.closed"
    and name(icons.folder("open")) == "folder.open"
    and name(icons.folder("empty")) == "folder.empty"
)
check(
  "kinds by name and number",
  name(icons.kind("Method")) == "kind.method"
    and name(icons.kind(5)) == "kind.class"
    and name(icons.kind(2, true)) == "kind.method"
    and name(icons.kind(9, true)) == "kind.namespace"
    and name(icons.kind("Struct")) == "kind.class"
    and name(icons.kind("Operator")) == "kind.text"
)
check(
  "diagnostics by number and name",
  name(icons.diagnostic(vim.diagnostic.severity.WARN)) == "diagnostic.warning"
    and name(icons.diagnostic("ERROR")) == "diagnostic.error"
    and name(icons.diagnostic("hint")) == "diagnostic.hint"
)
check(
  "git states and letters, nothing for clean",
  name(icons.git("modified")) == "git.modified"
    and name(icons.git("?")) == "git.untracked"
    and icons.git("clean") == nil
)
local headings = {
  ["1 Modules"] = "ui.module",
  ["EDITOR"] = "heading.editor",
  ["Needed by"] = "heading.needed_by",
  ["Switches off, after a restart"] = "heading.switches_off",
  ["Not a module, skipped"] = "mark.none",
  ["Loaded (12)"] = "mark.present",
  ["Not Loaded (3)"] = "mark.absent",
  ["More from Finder"] = "ui.keys",
  ["Change 1 of 2"] = "git.diff",
  ["Plugins gone quiet"] = "heading.gone_quiet",
}
bad = {}
for text, want in pairs(headings) do
  local got = icons.heading(text)
  if name(got) ~= want or got.hl ~= "NimbleIconMuted" then
    bad[#bad + 1] = text .. " " .. tostring(name(got))
  end
end
check("headings by their text, always muted", #bad == 0, table.concat(bad, ", "))
check("a heading the kit gives no icon", icons.heading("Find files") == nil)
local chunk = icons.chunk("git.branch")
check(
  "a chunk is the icon and one space",
  chunk[1] == icons.get("git.branch").glyph .. " " and chunk[2] == "NimbleIconMuted"
)
check("from a role too", icons.chunk(icons.file("a.lua"))[2] == "NimbleIconBlue")
check(
  "a filetype or a code block's language gives its file type",
  name(icons.filetype("sh")) == "file.shell"
    and name(icons.filetype("css")) == "file.css"
    and name(icons.filetype("python")) == "file.python"
    and name(icons.filetype("javascript")) == "file.js"
    and name(icons.filetype("PHP")) == "file.php"
    and name(icons.filetype("cobol")) == "file.text"
    and name(icons.filetype(nil)) == "file.text"
)
