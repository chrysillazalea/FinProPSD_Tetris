library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.tetris_pkg.all;

entity tetris_controller_tb is
end entity tetris_controller_tb;

architecture sim of tetris_controller_tb is
    constant CLK_PERIOD : time := 40 ns;  -- 25 MHz clk_pix
    constant GRAV_SIM   : positive := 50; -- small gravity period for simulation

    signal clk      : std_logic := '0';
    signal rst_ctrl : std_logic := '1';
    signal rst_gm   : std_logic := '1';
    signal sim_done : boolean   := false;

    -- Controller command inputs
    signal move_left  : std_logic := '0';
    signal move_right : std_logic := '0';
    signal rotate_cw  : std_logic := '0';
    signal hard_drop  : std_logic := '0';

    -- Piece generator stand-in: driven deterministically by this testbench.
    signal piece_id : std_logic_vector(2 downto 0) := EMPTY_CELL;
    signal next_en  : std_logic;

    -- grid_manager under test alongside the controller
    signal gm_grid          : grid_t;
    signal gm_clear_board   : std_logic := '0';
    signal gm_lock_en       : std_logic;
    signal gm_piece_id      : std_logic_vector(2 downto 0);
    signal gm_rot           : unsigned(1 downto 0);
    signal gm_pos_x         : signed(4 downto 0);
    signal gm_pos_y         : signed(5 downto 0);
    signal gm_clear_lines   : std_logic;
    signal gm_clear_done    : std_logic;
    signal gm_lines_cleared : unsigned(2 downto 0);

    -- Testbench-side grid setup (used only while the controller is in reset)
    signal tb_lock_en : std_logic := '0';
    signal tb_id      : std_logic_vector(2 downto 0) := EMPTY_CELL;
    signal tb_rot     : unsigned(1 downto 0)         := (others => '0');
    signal tb_x       : signed(4 downto 0)           := (others => '0');
    signal tb_y       : signed(5 downto 0)           := (others => '0');

    -- Controller outputs
    signal lock_en        : std_logic;
    signal lock_id        : std_logic_vector(2 downto 0);
    signal lock_rot       : unsigned(1 downto 0);
    signal lock_x         : signed(4 downto 0);
    signal lock_y         : signed(5 downto 0);
    signal clear_lines_en : std_logic;

    signal active_id  : std_logic_vector(2 downto 0);
    signal active_rot : unsigned(1 downto 0);
    signal active_x   : signed(4 downto 0);
    signal active_y   : signed(5 downto 0);
    signal level_in   : unsigned(3 downto 0) := to_unsigned(1, 4);
    signal game_over  : std_logic;
begin

    clk_proc : process
    begin
        while not sim_done loop
            clk <= '0'; wait for CLK_PERIOD / 2;
            clk <= '1'; wait for CLK_PERIOD / 2;
        end loop;
        wait;
    end process;

    -- Drive grid_manager from the controller during gameplay, and from the
    -- testbench during board setup. std_logic resolution ORs the two lock
    -- enables; setup is only ever asserted while the controller is in reset.
    gm_lock_en  <= tb_lock_en or lock_en;
    gm_piece_id <= tb_id when tb_lock_en = '1' else lock_id;
    gm_rot      <= tb_rot when tb_lock_en = '1' else lock_rot;
    gm_pos_x    <= tb_x when tb_lock_en = '1' else lock_x;
    gm_pos_y    <= tb_y when tb_lock_en = '1' else lock_y;
    gm_clear_lines <= clear_lines_en;

    u_grid : entity work.grid_manager
        port map (
            clk            => clk,
            rst            => rst_gm,
            clear_board    => gm_clear_board,
            lock_en        => gm_lock_en,
            piece_id       => gm_piece_id,
            rot            => gm_rot,
            pos_x          => gm_pos_x,
            pos_y          => gm_pos_y,
            clear_lines_en => gm_clear_lines,
            clear_done     => gm_clear_done,
            lines_cleared  => gm_lines_cleared,
            grid_out       => gm_grid
        );

    uut : entity work.tetris_controller
        generic map (
            GRAVITY_CYCLES => GRAV_SIM
        )
        port map (
            clk             => clk,
            rst             => rst_ctrl,
            move_left       => move_left,
            move_right      => move_right,
            rotate_cw       => rotate_cw,
            hard_drop       => hard_drop,
            piece_id        => piece_id,
            next_en         => next_en,
            grid_in         => gm_grid,
            lock_en         => lock_en,
            lock_piece_id   => lock_id,
            lock_rot        => lock_rot,
            lock_pos_x      => lock_x,
            lock_pos_y      => lock_y,
            clear_lines_en  => clear_lines_en,
            clear_done      => gm_clear_done,
            active_piece_id => active_id,
            active_rot      => active_rot,
            active_pos_x    => active_x,
            active_pos_y    => active_y,
            level_in        => level_in,
            game_over       => game_over
        );

    stim_proc : process

        procedure reset_all is
        begin
            rst_ctrl <= '1';
            rst_gm   <= '1';
            move_left  <= '0';
            move_right <= '0';
            rotate_cw  <= '0';
            hard_drop  <= '0';
            tb_lock_en <= '0';
            gm_clear_board <= '0';
            wait for CLK_PERIOD * 3;
            wait until rising_edge(clk);
        end procedure;

        procedure setup_lock (
            constant id   : std_logic_vector(2 downto 0);
            constant r    : unsigned(1 downto 0);
            constant x    : integer;
            constant y    : integer
        ) is
        begin
            tb_id  <= id;
            tb_rot <= r;
            tb_x   <= to_signed(x, 5);
            tb_y   <= to_signed(y, 6);
            tb_lock_en <= '1';
            wait until rising_edge(clk);
            tb_lock_en <= '0';
            wait until rising_edge(clk);
            wait for 1 ns;
        end procedure;

        procedure start_game (constant id : std_logic_vector(2 downto 0)) is
        begin
            piece_id <= id;
            rst_ctrl <= '0';
            wait until rising_edge(clk);  -- ST_SPAWN executes
            wait for 1 ns;
        end procedure;

        procedure pulse_left is
        begin
            move_left <= '1';
            wait until rising_edge(clk);
            move_left <= '0';
            wait until rising_edge(clk);
            wait for 1 ns;
        end procedure;

        procedure pulse_right is
        begin
            move_right <= '1';
            wait until rising_edge(clk);
            move_right <= '0';
            wait until rising_edge(clk);
            wait for 1 ns;
        end procedure;

        procedure pulse_rot is
        begin
            rotate_cw <= '1';
            wait until rising_edge(clk);
            rotate_cw <= '0';
            wait until rising_edge(clk);
            wait for 1 ns;
        end procedure;

        procedure pulse_drop is
        begin
            hard_drop <= '1';
            wait until rising_edge(clk);
            hard_drop <= '0';
            wait until rising_edge(clk);
            wait for 1 ns;
        end procedure;

    begin
        -- 1. Spawn: pose, inert rotation, one-shot next_en, no game over.
        reset_all;
        rst_gm <= '0';
        wait until rising_edge(clk);  -- grid_manager leaves reset
        start_game("001");            -- I piece

        assert active_id = "001"
            report "FAIL(spawn): wrong piece ID" severity failure;
        assert active_rot = to_unsigned(0, 2)
            report "FAIL(spawn): rotation not reset" severity failure;
        assert to_integer(active_x) = 3
            report "FAIL(spawn): wrong spawn X" severity failure;
        assert to_integer(active_y) = 0
            report "FAIL(spawn): wrong spawn Y" severity failure;
        assert next_en = '1'
            report "FAIL(spawn): next_en not pulsed" severity failure;
        assert game_over = '0'
            report "FAIL(spawn): game_over asserted on empty board" severity failure;

        wait until rising_edge(clk);
        wait for 1 ns;
        assert next_en = '0'
            report "FAIL(spawn): next_en is not a one-cycle pulse" severity failure;
        assert game_over = '0'
            report "FAIL(spawn): game_over asserted during spawn check" severity failure;

        -- 2. Gravity: configured period produces one validated row drop.
        wait until to_integer(active_y) = 1 for CLK_PERIOD * 200;
        assert to_integer(active_y) = 1
            report "FAIL(gravity): piece did not descend one row" severity failure;
        wait until to_integer(active_y) = 2 for CLK_PERIOD * 200;
        assert to_integer(active_y) = 2
            report "FAIL(gravity): piece did not keep descending" severity failure;

        -- 3. Movement, wall rejection, rotation, rotation rejection.
        reset_all;
        rst_gm <= '0';
        wait until rising_edge(clk);
        start_game("001");
        wait until rising_edge(clk);  -- ST_SPAWN_CHECK -> ST_FALL
        wait for 1 ns;

        pulse_right;
        assert to_integer(active_x) = 4
            report "FAIL(move): right move not applied" severity failure;
        pulse_left;
        pulse_left;
        assert to_integer(active_x) = 2
            report "FAIL(move): left moves not applied" severity failure;

        for i in 1 to 4 loop
            pulse_right;
        end loop;
        assert to_integer(active_x) = 6
            report "FAIL(move): could not reach right wall position" severity failure;
        pulse_right;  -- would put horizontal I at cols 7..10 -> must be rejected
        assert to_integer(active_x) = 6
            report "FAIL(collision): right wall move was not rejected" severity failure;

        pulse_rot;
        assert active_rot = to_unsigned(1, 2)
            report "FAIL(rotate): legal rotation not applied" severity failure;
        pulse_right;  -- vertical I now occupies board col 9 -> legal
        assert to_integer(active_x) = 7
            report "FAIL(rotate): move after rotation not applied" severity failure;
        pulse_rot;    -- back to horizontal at cols 7..10 -> must be rejected
        assert active_rot = to_unsigned(1, 2)
            report "FAIL(collision): illegal rotation was applied" severity failure;

        -- 4. Hard drop, lock pulse, lock data, then clear handshake on empty board.
        reset_all;
        rst_gm <= '0';
        wait until rising_edge(clk);
        start_game("010");  -- O piece
        wait until rising_edge(clk);  -- ST_SPAWN_CHECK -> ST_FALL
        wait for 1 ns;

        pulse_drop;
        wait until lock_en = '1' for CLK_PERIOD * 100;
        assert lock_en = '1'
            report "FAIL(lock): lock_en never pulsed after hard drop" severity failure;
        assert lock_id = "010"
            report "FAIL(lock): wrong locked piece ID" severity failure;
        assert lock_rot = to_unsigned(0, 2)
            report "FAIL(lock): wrong locked rotation" severity failure;
        assert to_integer(lock_x) = 3
            report "FAIL(lock): wrong locked X" severity failure;
        assert to_integer(lock_y) = 18
            report "FAIL(lock): O piece should land on floor at row 18" severity failure;

        wait until rising_edge(clk);  -- grid_manager samples lock_en here
        wait for 1 ns;
        assert gm_grid(18)(4) = "010" and gm_grid(19)(5) = "010"
            report "FAIL(lock): grid_manager did not store the locked piece" severity failure;

        -- ST_CLEAR asserts clear_lines_en on the edge above, so it is already
        -- high here; do not wait for another event on the signal.
        assert clear_lines_en = '1'
            report "FAIL(clear): clear_lines_en never pulsed after lock" severity failure;
        wait until gm_clear_done = '1' for CLK_PERIOD * 500;
        assert gm_clear_done = '1'
            report "FAIL(clear): clear_done never returned" severity failure;
        assert gm_lines_cleared = 0
            report "FAIL(clear): unexpected line cleared on empty board" severity failure;
        wait until to_integer(active_y) = 0 for CLK_PERIOD * 20;
        assert to_integer(active_y) = 0
            report "FAIL(clear): controller did not respawn after clear_done" severity failure;

        -- 5. Line-clear sequencing: fill row 19 except col 9, drop a vertical I
        --    into that gap, then verify lock -> clear -> shift -> respawn.
        reset_all;
        rst_gm <= '0';
        wait until rising_edge(clk);
        setup_lock("001", "00", 0, 18);  -- row 19, cols 0..3
        setup_lock("001", "00", 4, 18);  -- row 19, cols 4..7
        setup_lock("010", "00", 6, 18);  -- rows 18..19, cols 7..8
        start_game("001");               -- I piece
        wait until rising_edge(clk);     -- ST_SPAWN_CHECK -> ST_FALL
        wait for 1 ns;

        pulse_rot;                       -- vertical I, shape col 2
        for i in 1 to 4 loop
            pulse_right;                 -- board col 9
        end loop;
        pulse_drop;

        wait until lock_en = '1' for CLK_PERIOD * 100;
        assert lock_en = '1'
            report "FAIL(line): lock_en never pulsed" severity failure;
        assert lock_rot = to_unsigned(1, 2)
            report "FAIL(line): piece was not rotated vertically" severity failure;
        assert to_integer(lock_x) = 7
            report "FAIL(line): piece not positioned over column 9" severity failure;
        assert to_integer(lock_y) = 16
            report "FAIL(line): vertical I should rest on rows 16..19" severity failure;

        wait until rising_edge(clk);
        wait for 1 ns;
        assert clear_lines_en = '1'
            report "FAIL(line): clear_lines_en not pulsed" severity failure;
        wait until gm_clear_done = '1' for CLK_PERIOD * 500;
        assert gm_clear_done = '1'
            report "FAIL(line): clear_done never returned" severity failure;
        assert gm_lines_cleared = 1
            report "FAIL(line): expected exactly one cleared line" severity failure;
        assert gm_grid(19)(9) = "001"
            report "FAIL(line): row 18 I cell did not shift into row 19" severity failure;
        assert gm_grid(19)(7) = "010"
            report "FAIL(line): row 18 O cell did not shift into row 19" severity failure;
        wait until to_integer(active_y) = 0 for CLK_PERIOD * 20;
        assert to_integer(active_y) = 0
            report "FAIL(line): controller did not respawn after clear" severity failure;

        -- 6. Top-out: occupied spawn area -> game_over, overlay removed.
        reset_all;
        rst_gm <= '0';
        wait until rising_edge(clk);
        setup_lock("010", "00", 3, 0);  -- O at rows 0..1, cols 4..5
        start_game("010");              -- spawning O collides immediately

        wait until rising_edge(clk);    -- ST_SPAWN_CHECK
        wait for 1 ns;
        assert game_over = '1'
            report "FAIL(topout): game_over not asserted on blocked spawn" severity failure;
        assert active_id = EMPTY_CELL
            report "FAIL(topout): active overlay not cleared" severity failure;

        wait until rising_edge(clk);
        wait for 1 ns;
        assert game_over = '1'
            report "FAIL(topout): game_over not held in terminal state" severity failure;
        assert lock_en = '0' and clear_lines_en = '0'
            report "FAIL(topout): controller issued commands after top-out" severity failure;

        -- 7. Level gravity scaling: level 4 drops at 50% of GRAV_SIM (25 cycles).
        level_in <= to_unsigned(4, 4);
        reset_all;
        rst_gm <= '0';
        wait until rising_edge(clk);
        start_game("010");
        for i in 1 to (GRAV_SIM / 2) loop
            wait until rising_edge(clk);
        end loop;
        wait for 1 ns;
        assert to_integer(active_y) = 0
            report "FAIL(level): piece dropped earlier than level 4 period" severity failure;
        wait until rising_edge(clk);
        wait for 1 ns;
        assert to_integer(active_y) = 1
            report "FAIL(level): piece did not drop at level 4 period" severity failure;

        report "PASS: tetris_controller spawn, gravity, movement, collision rejection, rotation, hard drop, lock, line clear, top-out and level scaling verified!" severity note;
        sim_done <= true;
        wait;
    end process;

end architecture sim;
