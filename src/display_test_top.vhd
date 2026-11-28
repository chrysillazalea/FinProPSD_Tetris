library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.tetris_pkg.all;

entity display_test_top is
    port (
        sysclk        : in  std_logic;
        sw            : in  std_logic_vector(0 downto 0);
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

    -- This display test top has no game-state FSM yet. Keep the falling piece
    -- inactive and grid_manager's write/clear controls idle; the locked-cell
    -- grid therefore remains empty until a future FSM drives those controls.
    constant NO_LOCK_EN      : std_logic                    := '0';
    constant NO_CLEAR_BOARD  : std_logic                    := '0';
    constant NO_CLEAR_LINES  : std_logic                    := '0';
    constant NO_PIECE_ID     : std_logic_vector(2 downto 0) := EMPTY_CELL;
    constant NO_ROT          : unsigned(1 downto 0)         := (others => '0');
    constant NO_POS_X        : signed(4 downto 0)           := (others => '0');
    constant NO_POS_Y        : signed(5 downto 0)           := (others => '0');
    constant NO_ACTIVE_PIECE : std_logic_vector(2 downto 0) := EMPTY_CELL;

    signal clk_pix : std_logic;
    signal clk_5x  : std_logic;
    signal locked  : std_logic;
    signal rst     : std_logic;

    signal hsync   : std_logic;
    signal vsync   : std_logic;
    signal vde     : std_logic;
    signal pixel_x : unsigned(9 downto 0);
    signal pixel_y : unsigned(9 downto 0);

    signal red     : std_logic_vector(7 downto 0);
    signal green   : std_logic_vector(7 downto 0);
    signal blue    : std_logic_vector(7 downto 0);

    signal locked_grid : grid_t;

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
    led(1) <= hb_cnt(24);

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

    -- 3. Locked-cell grid storage
    -- Uses the same pixel clock and synchronized reset as the timing/HDMI path.
    -- Control inputs are idle until a game FSM is added.
    u_grid : entity work.grid_manager
        port map (
            clk            => clk_pix,
            rst            => rst,
            clear_board    => NO_CLEAR_BOARD,
            lock_en        => NO_LOCK_EN,
            piece_id       => NO_PIECE_ID,
            rot            => NO_ROT,
            pos_x          => NO_POS_X,
            pos_y          => NO_POS_Y,
            clear_lines_en => NO_CLEAR_LINES,
            clear_done     => open,
            lines_cleared  => open,
            grid_out       => locked_grid
        );

    -- 4. Game Board Renderer
    -- Reuses vga_timing scan coordinates and tetris_pkg cell definitions.
    -- The locked-cell grid comes from grid_manager; the active piece remains
    -- disabled because this top level does not include a game FSM yet.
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
            active_piece_id => NO_ACTIVE_PIECE,
            active_rot      => NO_ROT,
            active_pos_x    => NO_POS_X,
            active_pos_y    => NO_POS_Y,
            red             => red,
            green           => green,
            blue            => blue
        );

    -- 5. HDMI Transmitter (TMDS + OSERDESE2 + OBUFDS)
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
