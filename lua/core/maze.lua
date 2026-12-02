-- lua/core/maze.lua
-- World <-> Portrait (224x288) <-> MAME raw screen (288x224) coordinate projection
-- and live 18x9 maze wall reader from Video RAM ($0063).

local M = {}

M.COLS = 18
M.ROWS = 9
M.TILE_PX = 24

-- Project world (wx, wy) and scroll_x ($1008) to portrait coordinates (px in 0..223, py in 0..287)
-- Verified live on Floor 1 (cal_f1.png):
--   scr_x = wy + 44
--   scr_y = wx - scroll_x + 28
--   px = 223 - scr_y = 195 - (wx - scroll_x)
--   py = scr_x = wy + 44
function M.world_to_portrait(wx, wy, scroll_x)
    local sx_raw = wx - scroll_x
    local px = 195 - sx_raw
    local py = wy + 44
    local on_screen = (px >= 0 and px <= 223 and py >= 24 and py <= 264)
    return px, py, on_screen
end

-- Convert portrait (px, py) to MAME raw landscape :screen (288x224, rotated 90 deg CW)
function M.portrait_to_mame_screen(px, py)
    return py, 223 - px
end

-- Convert world (wx, wy) to maze cell (col 0..17, row 0..8)
-- Note: wx = (17 - col_visual) * 24; col_raw = wx / 24 (0 = right edge, 17 = left edge)
function M.world_to_cell(wx, wy)
    local col = math.floor((wx + 12) / 24)
    local row = math.floor((wy + 12) / 24)
    if col < 0 then col = 0 elseif col > 17 then col = 17 end
    if row < 0 then row = 0 elseif row > 8 then row = 8 end
    return col, row
end

-- Read open passages at maze cell (col_raw 0..17, row 0..8) directly from Video RAM ($0063)
-- Matches ROM $A350:
--   u = 0x0063 + (col_raw * 3) * 32 + (row * 3)
--   bit0 (0x01): UP    (mem[u - 1]  == 0x60)
--   bit1 (0x02): RIGHT (mem[u - 32] == 0x60)
--   bit2 (0x04): DOWN  (mem[u + 1]  == 0x60)
--   bit3 (0x08): LEFT  (mem[u + 32] == 0x60)
function M.cell_open_mask(read_u8, col_raw, row)
    local u = 0x0063 + (col_raw * 3) * 32 + (row * 3)
    local mask = 0
    if row > 0 and read_u8(u - 1) == 0x60 then mask = mask + 1 end
    if col_raw > 0 and read_u8(u - 32) == 0x60 then mask = mask + 2 end
    if row < 8 and read_u8(u + 1) == 0x60 then mask = mask + 4 end
    if col_raw < 17 and read_u8(u + 32) == 0x60 then mask = mask + 8 end
    return mask
end

return M
