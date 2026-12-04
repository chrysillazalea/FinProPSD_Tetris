library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.tetris_pkg.all;

entity hud_renderer is
    port (
        vde        : in  std_logic;
        pixel_x    : in  unsigned(9 downto 0);
        pixel_y    : in  unsigned(9 downto 0);
        next_piece : in  std_logic_vector(2 downto 0);  -- dari tetromino_gen
        score_bcd  : in  std_logic_vector(15 downto 0); -- 4 digit BCD (0000..9999)
        level_bcd  : in  std_logic_vector(3 downto 0);  -- 1 digit BCD (0..9)
        game_over  : in  std_logic;                     -- dari tetris_controller
        hud_active : out std_logic;                     -- '1' jika pixel digambar HUD
        red        : out std_logic_vector(7 downto 0);
        green      : out std_logic_vector(7 downto 0);
        blue       : out std_logic_vector(7 downto 0)
    );
end entity hud_renderer;

architecture rtl of hud_renderer is
    -- Kode karakter untuk font 5x7
    constant CH_A     : integer := 10;
    constant CH_C     : integer := 11;
    constant CH_E     : integer := 12;
    constant CH_G     : integer := 13;
    constant CH_L     : integer := 14;
    constant CH_M     : integer := 15;
    constant CH_N     : integer := 16;
    constant CH_O     : integer := 17;
    constant CH_R     : integer := 18;
    constant CH_S     : integer := 19;
    constant CH_T     : integer := 20;
    constant CH_V     : integer := 21;
    constant CH_X     : integer := 22;
    constant CH_SPACE : integer := 23;

    type str4_t is array (0 to 3) of integer;
    type str5_t is array (0 to 4) of integer;
    type str9_t is array (0 to 8) of integer;

    constant STR_NEXT      : str4_t := (CH_N, CH_E, CH_X, CH_T);
    constant STR_SCORE     : str5_t := (CH_S, CH_C, CH_O, CH_R, CH_E);
    constant STR_LEVEL     : str5_t := (CH_L, CH_E, CH_V, CH_E, CH_L);
    constant STR_GAME_OVER : str9_t := (CH_G, CH_A, CH_M, CH_E, CH_SPACE, CH_O, CH_V, CH_E, CH_R);

    -- Ukuran karakter (5x7 di-scale 2x = 10x14 px, jarak antar huruf 12 px)
    constant CHAR_SCALE : integer := 2;
    constant CHAR_W     : integer := 10;
    constant CHAR_H     : integer := 14;
    constant CHAR_PITCH : integer := 12;

    -- Posisi HUD di panel kanan (board berada di x = 220..419, y = 40..439)
    constant NEXT_LBL_X  : integer := 460;
    constant NEXT_LBL_Y  : integer := 50;

    constant NEXT_BOX_X  : integer := 460;
    constant NEXT_BOX_Y  : integer := 72;
    constant NEXT_CELL   : integer := 20;
    constant NEXT_BOX_W  : integer := 4 * NEXT_CELL; -- 80 px
    constant NEXT_BOX_H  : integer := 4 * NEXT_CELL; -- 80 px
    constant NEXT_BDR_W  : integer := 2;

    constant SCORE_LBL_X : integer := 460;
    constant SCORE_LBL_Y : integer := 180;
    constant SCORE_VAL_X : integer := 460;
    constant SCORE_VAL_Y : integer := 202;

    constant LEVEL_LBL_X : integer := 460;
    constant LEVEL_LBL_Y : integer := 248;
    constant LEVEL_VAL_X : integer := 460;
    constant LEVEL_VAL_Y : integer := 270;

    -- Posisi overlay GAME OVER di tengah board
    constant GO_BOX_X0   : integer := 244;
    constant GO_BOX_X1   : integer := 396;
    constant GO_BOX_Y0   : integer := 212;
    constant GO_BOX_Y1   : integer := 268;
    constant GO_BDR_W    : integer := 3;
    constant GO_TXT_X    : integer := 266;
    constant GO_TXT_Y    : integer := 233;

    -- Palet warna (R: 23..16, G: 15..8, B: 7..0)
    constant COLOR_BLANK      : std_logic_vector(23 downto 0) := x"000000";
    constant COLOR_BORDER     : std_logic_vector(23 downto 0) := x"E0E0E0";
    constant COLOR_BOX_BG     : std_logic_vector(23 downto 0) := x"080A12";
    constant COLOR_GRID_LINE  : std_logic_vector(23 downto 0) := x"282C3C";
    constant COLOR_LABEL      : std_logic_vector(23 downto 0) := x"E0E8FF";
    constant COLOR_VALUE      : std_logic_vector(23 downto 0) := x"F0F000";
    constant COLOR_GO_BG      : std_logic_vector(23 downto 0) := x"180808";
    constant COLOR_GO_BORDER  : std_logic_vector(23 downto 0) := x"F00000";
    constant COLOR_GO_TEXT    : std_logic_vector(23 downto 0) := x"FFFFFF";

    function piece_color(pid : std_logic_vector(2 downto 0))
        return std_logic_vector is
    begin
        case pid is
            when "001"  => return x"00F0F0"; -- I (Cyan)
            when "010"  => return x"F0F000"; -- O (Yellow)
            when "011"  => return x"A000F0"; -- T (Purple)
            when "100"  => return x"00F000"; -- S (Green)
            when "101"  => return x"F00000"; -- Z (Red)
            when "110"  => return x"0000F0"; -- J (Blue)
            when "111"  => return x"F0A000"; -- L (Orange)
            when others => return COLOR_BOX_BG;
        end case;
    end function;

    -- Bitmap font 5x7 (r: 0..6, c: 0..4)
    function font_pixel(ch, r, c : integer) return std_logic is
        variable row_bits : std_logic_vector(4 downto 0) := "00000";
    begin
        case ch is
            when 0 => -- '0'
                case r is
                    when 0 => row_bits := "01110";
                    when 1 => row_bits := "10001";
                    when 2 => row_bits := "10011";
                    when 3 => row_bits := "10101";
                    when 4 => row_bits := "11001";
                    when 5 => row_bits := "10001";
                    when 6 => row_bits := "01110";
                    when others => row_bits := "00000";
                end case;
            when 1 => -- '1'
                case r is
                    when 0 => row_bits := "00100";
                    when 1 => row_bits := "01100";
                    when 2 => row_bits := "00100";
                    when 3 => row_bits := "00100";
                    when 4 => row_bits := "00100";
                    when 5 => row_bits := "00100";
                    when 6 => row_bits := "01110";
                    when others => row_bits := "00000";
                end case;
            when 2 => -- '2'
                case r is
                    when 0 => row_bits := "01110";
                    when 1 => row_bits := "10001";
                    when 2 => row_bits := "00001";
                    when 3 => row_bits := "00110";
                    when 4 => row_bits := "01000";
                    when 5 => row_bits := "10000";
                    when 6 => row_bits := "11111";
                    when others => row_bits := "00000";
                end case;
            when 3 => -- '3'
                case r is
                    when 0 => row_bits := "11110";
                    when 1 => row_bits := "00001";
                    when 2 => row_bits := "00001";
                    when 3 => row_bits := "01110";
                    when 4 => row_bits := "00001";
                    when 5 => row_bits := "00001";
                    when 6 => row_bits := "11110";
                    when others => row_bits := "00000";
                end case;
            when 4 => -- '4'
                case r is
                    when 0 => row_bits := "00010";
                    when 1 => row_bits := "00110";
                    when 2 => row_bits := "01010";
                    when 3 => row_bits := "10010";
                    when 4 => row_bits := "11111";
                    when 5 => row_bits := "00010";
                    when 6 => row_bits := "00010";
                    when others => row_bits := "00000";
                end case;
            when 5 => -- '5'
                case r is
                    when 0 => row_bits := "11111";
                    when 1 => row_bits := "10000";
                    when 2 => row_bits := "11110";
                    when 3 => row_bits := "00001";
                    when 4 => row_bits := "00001";
                    when 5 => row_bits := "10001";
                    when 6 => row_bits := "01110";
                    when others => row_bits := "00000";
                end case;
            when 6 => -- '6'
                case r is
                    when 0 => row_bits := "01110";
                    when 1 => row_bits := "10000";
                    when 2 => row_bits := "10000";
                    when 3 => row_bits := "11110";
                    when 4 => row_bits := "10001";
                    when 5 => row_bits := "10001";
                    when 6 => row_bits := "01110";
                    when others => row_bits := "00000";
                end case;
            when 7 => -- '7'
                case r is
                    when 0 => row_bits := "11111";
                    when 1 => row_bits := "00001";
                    when 2 => row_bits := "00010";
                    when 3 => row_bits := "00100";
                    when 4 => row_bits := "01000";
                    when 5 => row_bits := "01000";
                    when 6 => row_bits := "01000";
                    when others => row_bits := "00000";
                end case;
            when 8 => -- '8'
                case r is
                    when 0 => row_bits := "01110";
                    when 1 => row_bits := "10001";
                    when 2 => row_bits := "10001";
                    when 3 => row_bits := "01110";
                    when 4 => row_bits := "10001";
                    when 5 => row_bits := "10001";
                    when 6 => row_bits := "01110";
                    when others => row_bits := "00000";
                end case;
            when 9 => -- '9'
                case r is
                    when 0 => row_bits := "01110";
                    when 1 => row_bits := "10001";
                    when 2 => row_bits := "10001";
                    when 3 => row_bits := "01111";
                    when 4 => row_bits := "00001";
                    when 5 => row_bits := "00001";
                    when 6 => row_bits := "01110";
                    when others => row_bits := "00000";
                end case;
            when CH_A =>
                case r is
                    when 0 => row_bits := "01110";
                    when 1 => row_bits := "10001";
                    when 2 => row_bits := "10001";
                    when 3 => row_bits := "11111";
                    when 4 => row_bits := "10001";
                    when 5 => row_bits := "10001";
                    when 6 => row_bits := "10001";
                    when others => row_bits := "00000";
                end case;
            when CH_C =>
                case r is
                    when 0 => row_bits := "01110";
                    when 1 => row_bits := "10001";
                    when 2 => row_bits := "10000";
                    when 3 => row_bits := "10000";
                    when 4 => row_bits := "10000";
                    when 5 => row_bits := "10001";
                    when 6 => row_bits := "01110";
                    when others => row_bits := "00000";
                end case;
            when CH_E =>
                case r is
                    when 0 => row_bits := "11111";
                    when 1 => row_bits := "10000";
                    when 2 => row_bits := "10000";
                    when 3 => row_bits := "11110";
                    when 4 => row_bits := "10000";
                    when 5 => row_bits := "10000";
                    when 6 => row_bits := "11111";
                    when others => row_bits := "00000";
                end case;
            when CH_G =>
                case r is
                    when 0 => row_bits := "01110";
                    when 1 => row_bits := "10001";
                    when 2 => row_bits := "10000";
                    when 3 => row_bits := "10111";
                    when 4 => row_bits := "10001";
                    when 5 => row_bits := "10001";
                    when 6 => row_bits := "01110";
                    when others => row_bits := "00000";
                end case;
            when CH_L =>
                case r is
                    when 0 => row_bits := "10000";
                    when 1 => row_bits := "10000";
                    when 2 => row_bits := "10000";
                    when 3 => row_bits := "10000";
                    when 4 => row_bits := "10000";
                    when 5 => row_bits := "10000";
                    when 6 => row_bits := "11111";
                    when others => row_bits := "00000";
                end case;
            when CH_M =>
                case r is
                    when 0 => row_bits := "10001";
                    when 1 => row_bits := "11011";
                    when 2 => row_bits := "10101";
                    when 3 => row_bits := "10101";
                    when 4 => row_bits := "10001";
                    when 5 => row_bits := "10001";
                    when 6 => row_bits := "10001";
                    when others => row_bits := "00000";
                end case;
            when CH_N =>
                case r is
                    when 0 => row_bits := "10001";
                    when 1 => row_bits := "11001";
                    when 2 => row_bits := "10101";
                    when 3 => row_bits := "10011";
                    when 4 => row_bits := "10001";
                    when 5 => row_bits := "10001";
                    when 6 => row_bits := "10001";
                    when others => row_bits := "00000";
                end case;
            when CH_O =>
                case r is
                    when 0 => row_bits := "01110";
                    when 1 => row_bits := "10001";
                    when 2 => row_bits := "10001";
                    when 3 => row_bits := "10001";
                    when 4 => row_bits := "10001";
                    when 5 => row_bits := "10001";
                    when 6 => row_bits := "01110";
                    when others => row_bits := "00000";
                end case;
            when CH_R =>
                case r is
                    when 0 => row_bits := "11110";
                    when 1 => row_bits := "10001";
                    when 2 => row_bits := "10001";
                    when 3 => row_bits := "11110";
                    when 4 => row_bits := "10100";
                    when 5 => row_bits := "10010";
                    when 6 => row_bits := "10001";
                    when others => row_bits := "00000";
                end case;
            when CH_S =>
                case r is
                    when 0 => row_bits := "01111";
                    when 1 => row_bits := "10000";
                    when 2 => row_bits := "10000";
                    when 3 => row_bits := "01110";
                    when 4 => row_bits := "00001";
                    when 5 => row_bits := "00001";
                    when 6 => row_bits := "11110";
                    when others => row_bits := "00000";
                end case;
            when CH_T =>
                case r is
                    when 0 => row_bits := "11111";
                    when 1 => row_bits := "00100";
                    when 2 => row_bits := "00100";
                    when 3 => row_bits := "00100";
                    when 4 => row_bits := "00100";
                    when 5 => row_bits := "00100";
                    when 6 => row_bits := "00100";
                    when others => row_bits := "00000";
                end case;
            when CH_V =>
                case r is
                    when 0 => row_bits := "10001";
                    when 1 => row_bits := "10001";
                    when 2 => row_bits := "10001";
                    when 3 => row_bits := "10001";
                    when 4 => row_bits := "10001";
                    when 5 => row_bits := "01010";
                    when 6 => row_bits := "00100";
                    when others => row_bits := "00000";
                end case;
            when CH_X =>
                case r is
                    when 0 => row_bits := "10001";
                    when 1 => row_bits := "10001";
                    when 2 => row_bits := "01010";
                    when 3 => row_bits := "00100";
                    when 4 => row_bits := "01010";
                    when 5 => row_bits := "10001";
                    when 6 => row_bits := "10001";
                    when others => row_bits := "00000";
                end case;
            when others =>
                row_bits := "00000";
        end case;

        return row_bits(4 - c);
    end function;

begin

    process(vde, pixel_x, pixel_y, next_piece, score_bcd, level_bcd, game_over)
        variable px       : integer;
        variable py       : integer;
        variable rel_x    : integer;
        variable rel_y    : integer;
        variable char_idx : integer;
        variable char_x   : integer;
        variable glyph_c  : integer;
        variable glyph_r  : integer;
        variable digit    : integer;
        variable col      : integer;
        variable row      : integer;
        variable sub_x    : integer;
        variable sub_y    : integer;
        variable shape    : shape4x4_t;
        variable active   : std_logic;
        variable rgb      : std_logic_vector(23 downto 0);
    begin
        active := '0';
        rgb    := COLOR_BLANK;

        if vde = '1' then
            px := to_integer(pixel_x);
            py := to_integer(pixel_y);

            -- 1. Label "NEXT"
            if (px >= NEXT_LBL_X and px < NEXT_LBL_X + 4 * CHAR_PITCH) and
               (py >= NEXT_LBL_Y and py < NEXT_LBL_Y + CHAR_H) then
                rel_x    := px - NEXT_LBL_X;
                rel_y    := py - NEXT_LBL_Y;
                char_idx := rel_x / CHAR_PITCH;
                char_x   := rel_x mod CHAR_PITCH;
                if char_x < CHAR_W then
                    glyph_c := char_x / CHAR_SCALE;
                    glyph_r := rel_y / CHAR_SCALE;
                    if font_pixel(STR_NEXT(char_idx), glyph_r, glyph_c) = '1' then
                        active := '1';
                        rgb    := COLOR_LABEL;
                    end if;
                end if;
            end if;

            -- 2. Box Next Piece (4x4 sel + border)
            if (px >= NEXT_BOX_X and px < NEXT_BOX_X + NEXT_BOX_W) and
               (py >= NEXT_BOX_Y and py < NEXT_BOX_Y + NEXT_BOX_H) then
                active := '1';
                rel_x  := px - NEXT_BOX_X;
                rel_y  := py - NEXT_BOX_Y;
                col    := rel_x / NEXT_CELL;
                row    := rel_y / NEXT_CELL;
                sub_x  := rel_x mod NEXT_CELL;
                sub_y  := rel_y mod NEXT_CELL;

                shape := get_piece_shape(next_piece, "00");
                if shape_cell(shape, row, col) = '1' then
                    rgb := piece_color(next_piece);
                else
                    rgb := COLOR_BOX_BG;
                end if;

                if sub_x = 0 or sub_y = 0 then
                    rgb := COLOR_GRID_LINE;
                end if;
            elsif (px >= NEXT_BOX_X - NEXT_BDR_W and px < NEXT_BOX_X + NEXT_BOX_W + NEXT_BDR_W) and
                  (py >= NEXT_BOX_Y - NEXT_BDR_W and py < NEXT_BOX_Y + NEXT_BOX_H + NEXT_BDR_W) then
                active := '1';
                rgb    := COLOR_BORDER;
            end if;

            -- 3. Label "SCORE"
            if (px >= SCORE_LBL_X and px < SCORE_LBL_X + 5 * CHAR_PITCH) and
               (py >= SCORE_LBL_Y and py < SCORE_LBL_Y + CHAR_H) then
                rel_x    := px - SCORE_LBL_X;
                rel_y    := py - SCORE_LBL_Y;
                char_idx := rel_x / CHAR_PITCH;
                char_x   := rel_x mod CHAR_PITCH;
                if char_x < CHAR_W then
                    glyph_c := char_x / CHAR_SCALE;
                    glyph_r := rel_y / CHAR_SCALE;
                    if font_pixel(STR_SCORE(char_idx), glyph_r, glyph_c) = '1' then
                        active := '1';
                        rgb    := COLOR_LABEL;
                    end if;
                end if;
            end if;

            -- 4. Nilai SCORE (4 digit BCD)
            if (px >= SCORE_VAL_X and px < SCORE_VAL_X + 4 * CHAR_PITCH) and
               (py >= SCORE_VAL_Y and py < SCORE_VAL_Y + CHAR_H) then
                rel_x    := px - SCORE_VAL_X;
                rel_y    := py - SCORE_VAL_Y;
                char_idx := rel_x / CHAR_PITCH;
                char_x   := rel_x mod CHAR_PITCH;
                if char_x < CHAR_W then
                    case char_idx is
                        when 0      => digit := to_integer(unsigned(score_bcd(15 downto 12)));
                        when 1      => digit := to_integer(unsigned(score_bcd(11 downto 8)));
                        when 2      => digit := to_integer(unsigned(score_bcd(7 downto 4)));
                        when others => digit := to_integer(unsigned(score_bcd(3 downto 0)));
                    end case;
                    glyph_c := char_x / CHAR_SCALE;
                    glyph_r := rel_y / CHAR_SCALE;
                    if digit <= 9 and font_pixel(digit, glyph_r, glyph_c) = '1' then
                        active := '1';
                        rgb    := COLOR_VALUE;
                    end if;
                end if;
            end if;

            -- 5. Label "LEVEL"
            if (px >= LEVEL_LBL_X and px < LEVEL_LBL_X + 5 * CHAR_PITCH) and
               (py >= LEVEL_LBL_Y and py < LEVEL_LBL_Y + CHAR_H) then
                rel_x    := px - LEVEL_LBL_X;
                rel_y    := py - LEVEL_LBL_Y;
                char_idx := rel_x / CHAR_PITCH;
                char_x   := rel_x mod CHAR_PITCH;
                if char_x < CHAR_W then
                    glyph_c := char_x / CHAR_SCALE;
                    glyph_r := rel_y / CHAR_SCALE;
                    if font_pixel(STR_LEVEL(char_idx), glyph_r, glyph_c) = '1' then
                        active := '1';
                        rgb    := COLOR_LABEL;
                    end if;
                end if;
            end if;

            -- 6. Nilai LEVEL (1 digit BCD)
            if (px >= LEVEL_VAL_X and px < LEVEL_VAL_X + CHAR_W) and
               (py >= LEVEL_VAL_Y and py < LEVEL_VAL_Y + CHAR_H) then
                rel_x   := px - LEVEL_VAL_X;
                rel_y   := py - LEVEL_VAL_Y;
                digit   := to_integer(unsigned(level_bcd));
                glyph_c := rel_x / CHAR_SCALE;
                glyph_r := rel_y / CHAR_SCALE;
                if digit <= 9 and font_pixel(digit, glyph_r, glyph_c) = '1' then
                    active := '1';
                    rgb    := COLOR_VALUE;
                end if;
            end if;

            -- 7. Overlay Banner "GAME OVER" (prioritas paling atas saat game_over = '1')
            if game_over = '1' and
               (px >= GO_BOX_X0 and px < GO_BOX_X1) and
               (py >= GO_BOX_Y0 and py < GO_BOX_Y1) then
                active := '1';
                if (px < GO_BOX_X0 + GO_BDR_W) or (px >= GO_BOX_X1 - GO_BDR_W) or
                   (py < GO_BOX_Y0 + GO_BDR_W) or (py >= GO_BOX_Y1 - GO_BDR_W) then
                    rgb := COLOR_GO_BORDER;
                else
                    rgb := COLOR_GO_BG;
                    if (px >= GO_TXT_X and px < GO_TXT_X + 9 * CHAR_PITCH) and
                       (py >= GO_TXT_Y and py < GO_TXT_Y + CHAR_H) then
                        rel_x    := px - GO_TXT_X;
                        rel_y    := py - GO_TXT_Y;
                        char_idx := rel_x / CHAR_PITCH;
                        char_x   := rel_x mod CHAR_PITCH;
                        if char_x < CHAR_W then
                            glyph_c := char_x / CHAR_SCALE;
                            glyph_r := rel_y / CHAR_SCALE;
                            if font_pixel(STR_GAME_OVER(char_idx), glyph_r, glyph_c) = '1' then
                                rgb := COLOR_GO_TEXT;
                            end if;
                        end if;
                    end if;
                end if;
            end if;
        end if;

        hud_active <= active;
        red        <= rgb(23 downto 16);
        green      <= rgb(15 downto 8);
        blue       <= rgb(7 downto 0);
    end process;

end architecture rtl;
