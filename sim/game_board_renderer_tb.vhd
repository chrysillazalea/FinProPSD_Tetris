library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.tetris_pkg.all;

entity game_board_renderer_tb is
end entity game_board_renderer_tb;

architecture sim of game_board_renderer_tb is
    -- These constants mirror the default generics of game_board_renderer. The
    -- UUT is instantiated without a generic map so the test covers the same
    -- board geometry used by display_test_top.
    constant BOARD_X0_C  : integer  := 220;
    constant BOARD_Y0_C  : integer  := 40;
    constant CELL_SIZE_C : positive := 20;
    constant BORDER_W_C  : natural  := 4;

    -- Packed RGB colors used by the renderer: R(23 downto 16), G(15 downto 8),
    -- B(7 downto 0).
    constant COLOR_BLANK_C      : std_logic_vector(23 downto 0) := x"000000";
    constant COLOR_BACKGROUND_C : std_logic_vector(23 downto 0) := x"101424";
    constant COLOR_BORDER_C     : std_logic_vector(23 downto 0) := x"E0E0E0";
    constant COLOR_GRID_LINE_C  : std_logic_vector(23 downto 0) := x"282C3C";
    constant COLOR_EMPTY_CELL_C : std_logic_vector(23 downto 0) := x"080A12";
    constant COLOR_I_C          : std_logic_vector(23 downto 0) := x"00F0F0";
    constant COLOR_O_C          : std_logic_vector(23 downto 0) := x"F0F000";
    constant COLOR_T_C          : std_logic_vector(23 downto 0) := x"A000F0";
    constant COLOR_S_C          : std_logic_vector(23 downto 0) := x"00F000";
    constant COLOR_Z_C          : std_logic_vector(23 downto 0) := x"F00000";

    signal vde     : std_logic := '1';
    signal pixel_x : unsigned(9 downto 0) := (others => '0');
    signal pixel_y : unsigned(9 downto 0) := (others => '0');
    signal grid_in : grid_t := EMPTY_GRID;

    -- Optional active-piece inputs are driven explicitly to their inert
    -- defaults so this testbench verifies only locked-cell rendering.
    signal active_piece_id : std_logic_vector(2 downto 0) := EMPTY_CELL;
    signal active_rot      : unsigned(1 downto 0) := (others => '0');
    signal active_pos_x    : signed(4 downto 0) := (others => '0');
    signal active_pos_y    : signed(5 downto 0) := (others => '0');

    signal red   : std_logic_vector(7 downto 0);
    signal green : std_logic_vector(7 downto 0);
    signal blue  : std_logic_vector(7 downto 0);

    function cell_pixel_x(col, sub_x : integer) return unsigned is
    begin
        return to_unsigned(BOARD_X0_C + col * CELL_SIZE_C + sub_x, 10);
    end function;

    function cell_pixel_y(row, sub_y : integer) return unsigned is
    begin
        return to_unsigned(BOARD_Y0_C + row * CELL_SIZE_C + sub_y, 10);
    end function;
begin

    uut : entity work.game_board_renderer
        port map (
            vde             => vde,
            pixel_x         => pixel_x,
            pixel_y         => pixel_y,
            grid_in         => grid_in,
            active_piece_id => active_piece_id,
            active_rot      => active_rot,
            active_pos_x    => active_pos_x,
            active_pos_y    => active_pos_y,
            red             => red,
            green           => green,
            blue            => blue
        );

    stim_proc : process

        procedure check_rgb (
            constant check_name : string;
            constant px         : integer;
            constant py         : integer;
            constant expected   : std_logic_vector(23 downto 0)
        ) is
            variable actual : std_logic_vector(23 downto 0);
        begin
            pixel_x <= to_unsigned(px, 10);
            pixel_y <= to_unsigned(py, 10);
            wait for 1 ns;

            actual := red & green & blue;
            assert actual = expected
                report "FAIL (" & check_name & "): pixel (" & integer'image(px) &
                       "," & integer'image(py) & ") expected " &
                       integer'image(to_integer(unsigned(expected))) & ", got " &
                       integer'image(to_integer(unsigned(actual)))
                severity failure;
        end procedure;

        procedure check_cell (
            constant check_name : string;
            constant row        : integer;
            constant col        : integer;
            constant sub_x      : integer;
            constant sub_y      : integer;
            constant expected   : std_logic_vector(23 downto 0)
        ) is
        begin
            check_rgb(
                check_name,
                to_integer(cell_pixel_x(col, sub_x)),
                to_integer(cell_pixel_y(row, sub_y)),
                expected
            );
        end procedure;

    begin
        -- Controlled locked board: different IDs and board positions.
        grid_in <= EMPTY_GRID;
        grid_in(2)(1)  <= "001";  -- I / cyan
        grid_in(5)(4)  <= "010";  -- O / yellow
        grid_in(12)(7) <= "011";  -- T / purple
        grid_in(18)(8) <= "100";  -- S / green
        grid_in(19)(2) <= "101";  -- Z / red
        wait for 1 ns;

        -- 1. Blanking: vde=0 forces black regardless of coordinates.
        vde <= '0';
        check_rgb("blanking at filled I cell",
                  to_integer(cell_pixel_x(1, 5)),
                  to_integer(cell_pixel_y(2, 5)),
                  COLOR_BLANK_C);
        check_rgb("blanking at border",
                  BOARD_X0_C - 1,
                  BOARD_Y0_C - 1,
                  COLOR_BLANK_C);
        vde <= '1';
        wait for 1 ns;

        -- 2. Locked cell colors at interior pixels of several board positions.
        check_cell("I cell interior", 2, 1, 5, 5, COLOR_I_C);
        check_cell("O cell interior", 5, 4, 10, 3, COLOR_O_C);
        check_cell("T cell interior", 12, 7, 1, 19, COLOR_T_C);
        check_cell("S cell interior", 18, 8, 19, 1, COLOR_S_C);
        check_cell("Z cell interior", 19, 2, 12, 12, COLOR_Z_C);

        -- 3. Unfilled cells use the empty-cell color.
        check_cell("empty cell interior", 0, 0, 7, 7, COLOR_EMPTY_CELL_C);
        check_cell("empty cell far from filled cells", 10, 9, 15, 11, COLOR_EMPTY_CELL_C);

        -- 4. Grid lines override both filled and empty cell colors.
        check_cell("vertical grid line over I cell", 2, 1, 0, 9, COLOR_GRID_LINE_C);
        check_cell("vertical grid line over empty cell", 3, 1, 0, 8, COLOR_GRID_LINE_C);
        check_cell("horizontal grid line over O cell", 5, 4, 8, 0, COLOR_GRID_LINE_C);
        check_cell("horizontal grid line over empty cell", 4, 4, 8, 0, COLOR_GRID_LINE_C);

        -- 5. First/last board pixels are inside the board. The top-left pixel
        --    has sub_x=0/sub_y=0, so it is a grid-line pixel. The bottom-right
        --    pixel has sub_x=19/sub_y=19, so it is the interior of an empty cell.
        check_rgb("board top-left corner",
                  BOARD_X0_C,
                  BOARD_Y0_C,
                  COLOR_GRID_LINE_C);
        check_rgb("board bottom-right corner",
                  BOARD_X0_C + BOARD_COLS * CELL_SIZE_C - 1,
                  BOARD_Y0_C + BOARD_ROWS * CELL_SIZE_C - 1,
                  COLOR_EMPTY_CELL_C);

        -- 6. Border immediately outside the board.
        check_rgb("left border",
                  BOARD_X0_C - 1,
                  BOARD_Y0_C + 35,
                  COLOR_BORDER_C);
        check_rgb("right border",
                  BOARD_X0_C + BOARD_COLS * CELL_SIZE_C,
                  BOARD_Y0_C + 55,
                  COLOR_BORDER_C);
        check_rgb("top border",
                  BOARD_X0_C + 25,
                  BOARD_Y0_C - 1,
                  COLOR_BORDER_C);
        check_rgb("bottom border",
                  BOARD_X0_C + 25,
                  BOARD_Y0_C + BOARD_ROWS * CELL_SIZE_C,
                  COLOR_BORDER_C);

        -- 7. Background outside the board and border.
        check_rgb("background far left",
                  BOARD_X0_C - BORDER_W_C - 1,
                  BOARD_Y0_C + 15,
                  COLOR_BACKGROUND_C);
        check_rgb("background far bottom",
                  BOARD_X0_C + 15,
                  BOARD_Y0_C + BOARD_ROWS * CELL_SIZE_C + BORDER_W_C,
                  COLOR_BACKGROUND_C);
        check_rgb("background outside active board area",
                  100,
                  100,
                  COLOR_BACKGROUND_C);

        report "PASS: game_board_renderer blanking, locked-cell colors, grid lines, border and background verified!" severity note;
        wait;
    end process;

end architecture sim;
