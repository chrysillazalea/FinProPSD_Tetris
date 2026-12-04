library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.tetris_pkg.all;

entity hud_renderer_tb is
end entity hud_renderer_tb;

architecture sim of hud_renderer_tb is
    signal vde        : std_logic := '1';
    signal pixel_x    : unsigned(9 downto 0) := (others => '0');
    signal pixel_y    : unsigned(9 downto 0) := (others => '0');
    signal next_piece : std_logic_vector(2 downto 0) := "001"; -- I
    signal score_bcd  : std_logic_vector(15 downto 0) := x"1234";
    signal level_bcd  : std_logic_vector(3 downto 0) := x"5";
    signal game_over  : std_logic := '0';

    signal hud_active : std_logic;
    signal red        : std_logic_vector(7 downto 0);
    signal green      : std_logic_vector(7 downto 0);
    signal blue       : std_logic_vector(7 downto 0);
begin

    uut : entity work.hud_renderer
        port map (
            vde        => vde,
            pixel_x    => pixel_x,
            pixel_y    => pixel_y,
            next_piece => next_piece,
            score_bcd  => score_bcd,
            level_bcd  => level_bcd,
            game_over  => game_over,
            hud_active => hud_active,
            red        => red,
            green      => green,
            blue       => blue
        );

    stim_proc : process
        procedure check_px (
            constant name      : string;
            constant px        : integer;
            constant py        : integer;
            constant exp_act   : std_logic;
            constant exp_rgb   : std_logic_vector(23 downto 0)
        ) is
            variable act_rgb : std_logic_vector(23 downto 0);
        begin
            pixel_x <= to_unsigned(px, 10);
            pixel_y <= to_unsigned(py, 10);
            wait for 1 ns;

            act_rgb := red & green & blue;
            assert hud_active = exp_act
                report "FAIL (" & name & "): hud_active mismatch"
                severity failure;
            assert act_rgb = exp_rgb
                report "FAIL (" & name & "): RGB mismatch expected=" &
                       integer'image(to_integer(unsigned(exp_rgb))) &
                       " got=" & integer'image(to_integer(unsigned(act_rgb)))
                severity failure;
        end procedure;
    begin
        -- 1. Blanking (vde = '0') harus selalu non-aktif dan hitam
        vde <= '0';
        check_px("blanking", 465, 97, '0', x"000000");
        vde <= '1';

        -- 2. Area tengah board saat game_over = '0' tidak boleh ditimpa HUD
        game_over <= '0';
        check_px("board transparent", 250, 220, '0', x"000000");

        -- 3. Next Piece Box: I piece ("001") di row 1, col 0 -> (465, 97) = Cyan
        next_piece <= "001";
        check_px("next I piece", 465, 97, '1', x"00F0F0");
        -- Sel kosong di box (row 0, col 0) -> (465, 77) = background box
        check_px("next box empty", 465, 77, '1', x"080A12");
        -- Border box -> (458, 72) = putih border
        check_px("next box border", 458, 72, '1', x"E0E0E0");

        -- Ganti ke O piece ("010") di row 0, col 1 -> (485, 77) = Yellow
        next_piece <= "010";
        check_px("next O piece", 485, 77, '1', x"F0F000");

        -- 4. Digit SCORE ('1' di digit pertama, r=3 c=2 -> px=464, py=208) = Yellow
        score_bcd <= x"1234";
        check_px("score digit 1", 464, 208, '1', x"F0F000");

        -- 5. Digit LEVEL ('5', r=0 c=0 -> px=460, py=270) = Yellow
        level_bcd <= x"5";
        check_px("level digit 5", 460, 270, '1', x"F0F000");

        -- 6. Overlay GAME OVER saat game_over = '1'
        game_over <= '1';
        check_px("game over border", 244, 212, '1', x"F00000");
        check_px("game over bg", 250, 220, '1', x"180808");
        check_px("game over letter G", 270, 233, '1', x"FFFFFF");

        report "PASS: hud_renderer next piece, score, level, and game over verified!" severity note;
        wait;
    end process;

end architecture sim;
