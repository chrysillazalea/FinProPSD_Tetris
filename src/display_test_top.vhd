library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.tetris_pkg.all;

entity display_test_top is
    port (
        sysclk        : in  std_logic;
        sw            : in  std_logic_vector(0 downto 0);
        btn           : in  std_logic_vector(3 downto 0);
        led           : out std_logic_vector(1 downto 0);
        hdmi_tx_clk_p : out std_logic;
        hdmi_tx_clk_n : out std_logic;
        hdmi_tx_p     : out std_logic_vector(2 downto 0);
        hdmi_tx_n     : out std_logic_vector(2 downto 0)
    );
end entity display_test_top;

architecture rtl of display_test_top is
    -- Board geometry passed to the reusable renderer.
    constant BOARD_X0_C  : integer  := 220;
    constant BOARD_Y0_C  : integer  := 40;
    constant CELL_SIZE_C : positive := 20;
    constant BORDER_W_C  : natural  := 4;

    signal clk_pix : std_logic;
    signal clk_5x  : std_logic;
    signal locked  : std_logic;
    signal rst     : std_logic;

    signal hsync   : std_logic;
    signal vsync   : std_logic;
    signal vde     : std_logic;
    signal pixel_x : unsigned(9 downto 0);
    signal pixel_y : unsigned(9 downto 0);

    signal board_red   : std_logic_vector(7 downto 0);
    signal board_green : std_logic_vector(7 downto 0);
    signal board_blue  : std_logic_vector(7 downto 0);

    signal hud_active : std_logic;
    signal hud_red    : std_logic_vector(7 downto 0);
    signal hud_green  : std_logic_vector(7 downto 0);
    signal hud_blue   : std_logic_vector(7 downto 0);

    signal red     : std_logic_vector(7 downto 0);
    signal green   : std_logic_vector(7 downto 0);
    signal blue    : std_logic_vector(7 downto 0);

    signal locked_grid : grid_t;

    -- Gameplay control and state
    signal btn_pulse : std_logic_vector(3 downto 0);

    signal piece_id : std_logic_vector(2 downto 0);
    signal next_en  : std_logic;

    signal lock_en        : std_logic;
    signal lock_piece_id  : std_logic_vector(2 downto 0);
    signal lock_rot       : unsigned(1 downto 0);
    signal lock_pos_x     : signed(4 downto 0);
    signal lock_pos_y     : signed(5 downto 0);
    signal clear_lines_en : std_logic;
    signal clear_done     : std_logic;
    signal lines_cleared  : unsigned(2 downto 0);

    signal score_bcd : std_logic_vector(15 downto 0);
    signal level_bcd : std_logic_vector(3 downto 0);

    signal active_piece_id : std_logic_vector(2 downto 0);
    signal active_rot      : unsigned(1 downto 0);
    signal active_pos_x    : signed(4 downto 0);
    signal active_pos_y    : signed(5 downto 0);

    signal game_over : std_logic;

    signal hb_cnt  : unsigned(24 downto 0) := (others => '0');
begin

    -- 1. Clock & Reset Controller
    u_clk : entity work.clk_gen
        port map (
            clk_in  => sysclk,
            rst_in  => sw(0),
            clk_pix => clk_pix,
            clk_5x  => clk_5x,
            locked  => locked,
            rst_out => rst
        );

    -- Heartbeat counter (~0.75 Hz blink on LED1)
    process(clk_pix)
    begin
        if rising_edge(clk_pix) then
            if rst = '1' then
                hb_cnt <= (others => '0');
            else
                hb_cnt <= hb_cnt + 1;
            end if;
        end if;
    end process;

    led(0) <= locked;
    -- Blink normally; hold LED1 steady while the game is over.
    led(1) <= game_over or hb_cnt(24);

    -- 2. Video Timing Controller (640x480 @ 60Hz)
    u_timing : entity work.vga_timing
        port map (
            clk_pix => clk_pix,
            rst     => rst,
            hsync   => hsync,
            vsync   => vsync,
            vde     => vde,
            pixel_x => pixel_x,
            pixel_y => pixel_y
        );

    -- 3. Button Controller
    -- Synchronizes and debounces the four active-high push buttons, then
    -- produces one-cycle pulses for the game controller.
    u_buttons : entity work.btn_controller
        port map (
            clk       => clk_pix,
            rst       => rst,
            btn_in    => btn,
            btn_level => open,
            btn_pulse => btn_pulse
        );

    -- 4. Tetromino Generator
    -- The controller latches piece_out and pulses next_en during ST_SPAWN, so
    -- while a piece is falling piece_out already holds the next piece to spawn.
    u_piece_gen : entity work.tetromino_gen
        port map (
            clk        => clk_pix,
            rst        => rst,
            next_en    => next_en,
            piece_out  => piece_id,
            next_piece => open
        );

    -- 5. Game Controller
    -- Owns the falling-piece pose, validates moves through collision_check,
    -- and drives the grid manager lock/clear handshake.
    u_controller : entity work.tetris_controller
        port map (
            clk             => clk_pix,
            rst             => rst,
            move_left       => btn_pulse(0),
            move_right      => btn_pulse(1),
            rotate_cw       => btn_pulse(2),
            hard_drop       => btn_pulse(3),
            piece_id        => piece_id,
            next_en         => next_en,
            grid_in         => locked_grid,
            lock_en         => lock_en,
            lock_piece_id   => lock_piece_id,
            lock_rot        => lock_rot,
            lock_pos_x      => lock_pos_x,
            lock_pos_y      => lock_pos_y,
            clear_lines_en  => clear_lines_en,
            clear_done      => clear_done,
            active_piece_id => active_piece_id,
            active_rot      => active_rot,
            active_pos_x    => active_pos_x,
            active_pos_y    => active_pos_y,
            level_in        => unsigned(level_bcd),
            game_over       => game_over
        );

    -- 6. Locked-cell grid storage
    -- Uses the same pixel clock and synchronized reset as the timing/HDMI path.
    -- clear_board stays inactive; SW0 reset clears the board through rst.
    u_grid : entity work.grid_manager
        port map (
            clk            => clk_pix,
            rst            => rst,
            clear_board    => '0',
            lock_en        => lock_en,
            piece_id       => lock_piece_id,
            rot            => lock_rot,
            pos_x          => lock_pos_x,
            pos_y          => lock_pos_y,
            clear_lines_en => clear_lines_en,
            clear_done     => clear_done,
            lines_cleared  => lines_cleared,
            grid_out       => locked_grid
        );

    -- 7. Score & Level Manager (BCD outputs for HUD and level speed scaling)
    u_score : entity work.score_manager
        port map (
            clk           => clk_pix,
            rst           => rst,
            clear_done    => clear_done,
            lines_cleared => lines_cleared,
            score_bcd     => score_bcd,
            level_bcd     => level_bcd
        );

    -- 8. Game Board Renderer
    -- Reuses vga_timing scan coordinates and tetris_pkg cell definitions.
    -- The locked grid comes from grid_manager; the controller supplies the
    -- falling-piece overlay.
    u_board_renderer : entity work.game_board_renderer
        generic map (
            BOARD_X0  => BOARD_X0_C,
            BOARD_Y0  => BOARD_Y0_C,
            CELL_SIZE => CELL_SIZE_C,
            BORDER_W  => BORDER_W_C
        )
        port map (
            vde             => vde,
            pixel_x         => pixel_x,
            pixel_y         => pixel_y,
            grid_in         => locked_grid,
            active_piece_id => active_piece_id,
            active_rot      => active_rot,
            active_pos_x    => active_pos_x,
            active_pos_y    => active_pos_y,
            red             => board_red,
            green           => board_green,
            blue            => board_blue
        );

    -- 9. HUD Renderer (Next Piece, Score, Level, Game Over overlay)
    -- Feed piece_id (not u_piece_gen.next_piece) because u_controller advances
    -- the generator right after latching the falling piece at ST_SPAWN.
    u_hud_renderer : entity work.hud_renderer
        port map (
            vde        => vde,
            pixel_x    => pixel_x,
            pixel_y    => pixel_y,
            next_piece => piece_id,
            score_bcd  => score_bcd,
            level_bcd  => level_bcd,
            game_over  => game_over,
            hud_active => hud_active,
            red        => hud_red,
            green      => hud_green,
            blue       => hud_blue
        );

    -- Composite HUD overlay on top of the game board
    red   <= hud_red   when hud_active = '1' else board_red;
    green <= hud_green when hud_active = '1' else board_green;
    blue  <= hud_blue  when hud_active = '1' else board_blue;

    -- 10. HDMI Transmitter (TMDS + OSERDESE2 + OBUFDS)
    u_hdmi : entity work.hdmi_tx
        port map (
            clk_pix       => clk_pix,
            clk_5x        => clk_5x,
            rst           => rst,
            red           => red,
            green         => green,
            blue          => blue,
            hsync         => hsync,
            vsync         => vsync,
            vde           => vde,
            hdmi_tx_clk_p => hdmi_tx_clk_p,
            hdmi_tx_clk_n => hdmi_tx_clk_n,
            hdmi_tx_d_p   => hdmi_tx_p,
            hdmi_tx_d_n   => hdmi_tx_n
        );

end architecture rtl;
