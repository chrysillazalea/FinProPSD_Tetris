library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.tetris_pkg.all;

entity game_board_renderer is
    generic (
        BOARD_X0  : integer  := 220;
        BOARD_Y0  : integer  := 40;
        CELL_SIZE : positive := 20;
        BORDER_W  : natural  := 4
    );
    port (
        vde             : in  std_logic;
        pixel_x         : in  unsigned(9 downto 0);
        pixel_y         : in  unsigned(9 downto 0);
        grid_in         : in  grid_t;

        -- Optional active-piece inputs. Defaults keep the renderer inert when
        -- no game FSM is connected.
        active_piece_id : in  std_logic_vector(2 downto 0) := EMPTY_CELL;
        active_rot      : in  unsigned(1 downto 0)         := (others => '0');
        active_pos_x    : in  signed(4 downto 0)           := (others => '0');
        active_pos_y    : in  signed(5 downto 0)           := (others => '0');

        red             : out std_logic_vector(7 downto 0);
        green           : out std_logic_vector(7 downto 0);
        blue            : out std_logic_vector(7 downto 0)
    );
end entity game_board_renderer;

architecture rtl of game_board_renderer is
    constant BOARD_X1 : integer := BOARD_X0 + BOARD_COLS * CELL_SIZE;
    constant BOARD_Y1 : integer := BOARD_Y0 + BOARD_ROWS * CELL_SIZE;

    -- RGB colors are packed as R(23 downto 16), G(15 downto 8), B(7 downto 0).
    constant COLOR_BLANK      : std_logic_vector(23 downto 0) := x"000000";
    constant COLOR_BACKGROUND : std_logic_vector(23 downto 0) := x"101424";
    constant COLOR_BORDER     : std_logic_vector(23 downto 0) := x"E0E0E0";
    constant COLOR_GRID_LINE  : std_logic_vector(23 downto 0) := x"282C3C";
    constant COLOR_EMPTY_CELL : std_logic_vector(23 downto 0) := x"080A12";

    -- Cell IDs come from tetris_pkg:
    -- "000" = empty, "001".."111" = I, O, T, S, Z, J, L.
    constant COLOR_I : std_logic_vector(23 downto 0) := x"00F0F0";
    constant COLOR_O : std_logic_vector(23 downto 0) := x"F0F000";
    constant COLOR_T : std_logic_vector(23 downto 0) := x"A000F0";
    constant COLOR_S : std_logic_vector(23 downto 0) := x"00F000";
    constant COLOR_Z : std_logic_vector(23 downto 0) := x"F00000";
    constant COLOR_J : std_logic_vector(23 downto 0) := x"0000F0";
    constant COLOR_L : std_logic_vector(23 downto 0) := x"F0A000";

    function cell_color(cell_id : std_logic_vector(2 downto 0))
        return std_logic_vector is
    begin
        case cell_id is
            when "000"   => return COLOR_EMPTY_CELL;
            when "001"   => return COLOR_I;
            when "010"   => return COLOR_O;
            when "011"   => return COLOR_T;
            when "100"   => return COLOR_S;
            when "101"   => return COLOR_Z;
            when "110"   => return COLOR_J;
            when "111"   => return COLOR_L;
            when others  => return COLOR_EMPTY_CELL;
        end case;
    end function cell_color;
begin

    -- Purely combinational pixel sampler. It produces RGB for the current
    -- vga_timing coordinate in the same clk_pix cycle, matching the previous
    -- inline renderer and the registered TMDS encoders in hdmi_tx.
    process(vde, pixel_x, pixel_y, grid_in,
            active_piece_id, active_rot, active_pos_x, active_pos_y)
        variable px         : integer;
        variable py         : integer;
        variable rel_x      : integer;
        variable rel_y      : integer;
        variable col        : integer;
        variable row        : integer;
        variable sub_x      : integer;
        variable sub_y      : integer;
        variable rgb        : std_logic_vector(23 downto 0);
        variable shape      : shape4x4_t;
        variable piece_x0   : integer;
        variable piece_y0   : integer;
        variable active_hit : std_logic;
    begin
        rgb := COLOR_BLANK;

        if vde = '0' then
            -- Outside the active 640x480 region, feed black to the TMDS
            -- encoders; they insert sync/control tokens during blanking.
            rgb := COLOR_BLANK;
        else
            px := to_integer(pixel_x);
            py := to_integer(pixel_y);

            if (px >= BOARD_X0 and px < BOARD_X1) and
               (py >= BOARD_Y0 and py < BOARD_Y1) then

                rel_x := px - BOARD_X0;
                rel_y := py - BOARD_Y0;
                col   := rel_x / CELL_SIZE;
                row   := rel_y / CELL_SIZE;
                sub_x := rel_x mod CELL_SIZE;
                sub_y := rel_y mod CELL_SIZE;

                -- Active piece is optional. EMPTY_CELL or an all-zero shape
                -- means no overlay; locked grid cells remain visible.
                active_hit := '0';
                if active_piece_id /= EMPTY_CELL then
                    shape    := get_piece_shape(active_piece_id, active_rot);
                    piece_x0 := to_integer(active_pos_x);
                    piece_y0 := to_integer(active_pos_y);

                    for r in 0 to 3 loop
                        for c in 0 to 3 loop
                            if shape_cell(shape, r, c) = '1' then
                                if (piece_x0 + c = col) and
                                   (piece_y0 + r = row) then
                                    active_hit := '1';
                                end if;
                            end if;
                        end loop;
                    end loop;
                end if;

                if active_hit = '1' then
                    rgb := cell_color(active_piece_id);
                else
                    rgb := cell_color(grid_in(row)(col));
                end if;

                -- Grid lines are drawn last so they stay visible across both
                -- empty and occupied cells.
                if sub_x = 0 or sub_y = 0 then
                    rgb := COLOR_GRID_LINE;
                end if;

            elsif (px >= BOARD_X0 - BORDER_W and px < BOARD_X1 + BORDER_W) and
                  (py >= BOARD_Y0 - BORDER_W and py < BOARD_Y1 + BORDER_W) then
                rgb := COLOR_BORDER;
            else
                rgb := COLOR_BACKGROUND;
            end if;
        end if;

        red   <= rgb(23 downto 16);
        green <= rgb(15 downto 8);
        blue  <= rgb(7 downto 0);
    end process;

end architecture rtl;
