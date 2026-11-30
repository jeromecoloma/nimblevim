-- The logo (assets/nimblevim-leaf.svg) as text art for the start screen, because a terminal cannot
-- draw the SVG: the leaf with the N cut into it and the three speed lines. Rasterised from the SVG
-- into block elements (half and quarter blocks, no Nerd Font glyphs), then tidied by hand.
local M = {}

M.name = "Nimble Vim"

-- 18 rows, 55 columns.
M.full = [[
                                                    ▄▄▌
                                             ▄▄▄▄█████▘
                              ▄▄▄▄▄▟█████████████████▌
                         ▗▄▟█████████████████████████
                       ▄▟█████████████████▀▀▀▀▜█████▘
                     ▗██████████████████▘    ▗█████▛
                    ▟███▛▘     ▀███████▘     ▟█████
      ▟█████████▛ ▗▟███▛        ▝▜████▘     ▟█████▘
                 ▗████▛           ▀██▛     ▐█████▌
 ▄▄▄▄▄▄▄▄▄▄▄▄▄▖ ▗████▛     ▗█▙      ▀     ▗█████▛
▝▀▀▀▀▀▀▀▀▀▀▀▀▀ ▗████▛      ▟███▄         ▗█████▛
              ▗████▛      ▟█████▙▖       █████▀
    ▟██████▛  ████▛      ▟████████▙▖   ▗▟███▛▘
             ▟████     ▗▟█████████████████▛▀
            ▟████▘ ▄▄███████████████████▀▘
           ▗████▙█████████████████▛▀▀▘
          ▗████▀▀▀▀▘
          ▞▀▘]]

-- 7 rows, 22 columns, for short windows.
M.small = [[
                ▗▄▄▄▄▛
         ▗▄██████████▘
   ▄▄▄▖ ▟█▀▀▀██▛  ██▌
▗▄▄▄▄ ▗█▛  ▄ ▝▀  ▟█▛
 ▗▄▄ ▗█▛  ▟██▖  ▟█▛
     ██▗▄▟██████▀▘
    ▟▀▀▀▀▀]]

return M
