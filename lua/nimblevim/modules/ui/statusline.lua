-- The status parts of the top bar (lua/nimblevim/ui/bar.lua): the mode, a macro being recorded,
-- the branch, the changes, this file's errors and warnings and the position. No plugin: the bar
-- reads whether this module runs.
return {
  id = "ui.statusline",
  name = "Status line",
  group = "Look",
  default = true,
}
