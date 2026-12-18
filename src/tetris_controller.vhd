library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.tetris_pkg.all;

-- Game-state FSM for the active tetromino.
--
-- This module deliberately does not store the locked board and does not draw
-- pixels: grid_manager owns the locked grid and game_board_renderer performs
-- the rendering. The controller owns only the falling piece pose, validates
-- every candidate move with collision_check, and drives the existing
-- grid_manager / tetromino_gen control interfaces.
--
-- Intended top-level wiring (not applied here):
--   btn_controller.btn_pulse(0..3) -> move_left, move_right, rotate_cw, hard_drop
--   tetromino_gen.piece_out        -> piece_id
--   controller.next_en             -> tetromino_gen.next_en
--   grid_manager.grid_out          -> grid_in
--   controller.lock_* / clear_*    -> grid_manager lock and clear controls
--   controller.active_*            -> game_board_renderer active-piece inputs
entity tetris_controller is
    generic (
        -- clk_pix cycles between automatic one-row gravity steps.
        -- Override with a small value in simulation.
        GRAVITY_CYCLES : positive := 25_000_000;
        -- Spawn pose of the shape's 4x4 box in board-cell coordinates.
        SPAWN_X        : integer  := 3;
        SPAWN_Y        : integer  := 0
    );
    port (
        clk   : in  std_logic;
        rst   : in  std_logic;  -- active-high synchronous reset

        -- One-cycle command pulses (normally btn_controller.btn_pulse)
        move_left  : in  std_logic;
        move_right : in  std_logic;
        rotate_cw  : in  std_logic;
        hard_drop  : in  std_logic;

        -- Piece source (normally tetromino_gen)
        piece_id  : in  std_logic_vector(2 downto 0);
        next_en   : out std_logic;  -- pulse: advance generator for next spawn

        -- Locked board feedback (grid_manager.grid_out), used only for collision checks
        grid_in   : in  grid_t;

        -- grid_manager controls
        lock_en        : out std_logic;
        lock_piece_id  : out std_logic_vector(2 downto 0);
        lock_rot       : out unsigned(1 downto 0);
        lock_pos_x     : out signed(4 downto 0);
        lock_pos_y     : out signed(5 downto 0);
        clear_lines_en : out std_logic;
        clear_done     : in  std_logic;

        -- game_board_renderer active-piece inputs (types match exactly)
        active_piece_id : out std_logic_vector(2 downto 0);
        active_rot      : out unsigned(1 downto 0);
        active_pos_x    : out signed(4 downto 0);
        active_pos_y    : out signed(5 downto 0);

        -- Optional level input for gravity speed scaling (1..9).
        level_in : in unsigned(3 downto 0) := to_unsigned(1, 4);

        -- Status
        game_over : out std_logic
    );
end entity tetris_controller;

architecture rtl of tetris_controller is
    type state_t is (
        ST_SPAWN,        -- latch spawned piece and pose, request next piece
        ST_SPAWN_CHECK,  -- validate spawn pose against locked grid
        ST_FALL,         -- accept commands / gravity, validate before applying
        ST_DROP,         -- hard-drop: one validated row per cycle
        ST_LOCK,         -- one-cycle lock pulse into grid_manager
        ST_CLEAR,        -- one-cycle clear_lines_en pulse
        ST_CLEAR_WAIT,   -- wait for grid_manager.clear_done
        ST_GAME_OVER     -- top-out: board is blocked at spawn
    );

    signal state    : state_t := ST_SPAWN;
    signal cur_id   : std_logic_vector(2 downto 0) := EMPTY_CELL;
    signal cur_rot  : unsigned(1 downto 0)         := (others => '0');
    signal cur_x    : signed(4 downto 0)           := (others => '0');
    signal cur_y    : signed(5 downto 0)           := (others => '0');
    signal grav_cnt : integer range 0 to GRAVITY_CYCLES - 1 := 0;

    constant SPAWN_X_S : signed(4 downto 0)   := to_signed(SPAWN_X, 5);
    constant SPAWN_Y_S : signed(5 downto 0)   := to_signed(SPAWN_Y, 6);
    constant ZERO_ROT  : unsigned(1 downto 0) := (others => '0');

    -- Candidate coordinates. Collision validation itself is delegated to
    -- existing collision_check instances; no collision logic is duplicated.
    signal left_x  : signed(4 downto 0);
    signal right_x : signed(4 downto 0);
    signal rot_r   : unsigned(1 downto 0);
    signal down_y  : signed(5 downto 0);

    signal col_spawn : std_logic;
    signal col_left  : std_logic;
    signal col_right : std_logic;
    signal col_rot   : std_logic;
    signal col_down  : std_logic;

    function scale_gravity(base : positive; pct : positive) return positive is
        variable res : integer;
    begin
        if base >= 100 then
            res := (base / 100) * pct;
        else
            res := (base * pct) / 100;
        end if;
        if res < 1 then
            return 1;
        else
            return res;
        end if;
    end function;

    constant GRAV_LVL1 : positive := GRAVITY_CYCLES;
    constant GRAV_LVL2 : positive := scale_gravity(GRAVITY_CYCLES, 80);
    constant GRAV_LVL3 : positive := scale_gravity(GRAVITY_CYCLES, 65);
    constant GRAV_LVL4 : positive := scale_gravity(GRAVITY_CYCLES, 50);
    constant GRAV_LVL5 : positive := scale_gravity(GRAVITY_CYCLES, 40);
    constant GRAV_LVL6 : positive := scale_gravity(GRAVITY_CYCLES, 30);
    constant GRAV_LVL7 : positive := scale_gravity(GRAVITY_CYCLES, 22);
    constant GRAV_LVL8 : positive := scale_gravity(GRAVITY_CYCLES, 16);
    constant GRAV_LVL9 : positive := scale_gravity(GRAVITY_CYCLES, 12);

    signal grav_limit : integer range 1 to GRAVITY_CYCLES := GRAVITY_CYCLES;
    signal grav_tick  : std_logic;
begin

    with level_in select grav_limit <=
        GRAV_LVL2 when "0010",
        GRAV_LVL3 when "0011",
        GRAV_LVL4 when "0100",
        GRAV_LVL5 when "0101",
        GRAV_LVL6 when "0110",
        GRAV_LVL7 when "0111",
        GRAV_LVL8 when "1000",
        GRAV_LVL9 when "1001",
        GRAV_LVL1 when others;

    grav_tick <= '1' when (grav_cnt >= grav_limit - 1) else '0';

    left_x  <= cur_x - 1;
    right_x <= cur_x + 1;
    rot_r   <= cur_rot + 1;   -- unsigned 2-bit addition wraps 3 -> 0
    down_y  <= cur_y + 1;

    -- Spawn check uses the latched ID, not the generator output: next_en
    -- changes piece_id at the end of ST_SPAWN.
    u_col_spawn : entity work.collision_check
        port map (
            grid      => grid_in,
            piece_id  => cur_id,
            rot       => ZERO_ROT,
            pos_x     => SPAWN_X_S,
            pos_y     => SPAWN_Y_S,
            collision => col_spawn
        );

    u_col_left : entity work.collision_check
        port map (
            grid      => grid_in,
            piece_id  => cur_id,
            rot       => cur_rot,
            pos_x     => left_x,
            pos_y     => cur_y,
            collision => col_left
        );

    u_col_right : entity work.collision_check
        port map (
            grid      => grid_in,
            piece_id  => cur_id,
            rot       => cur_rot,
            pos_x     => right_x,
            pos_y     => cur_y,
            collision => col_right
        );

    u_col_rot : entity work.collision_check
        port map (
            grid      => grid_in,
            piece_id  => cur_id,
            rot       => rot_r,
            pos_x     => cur_x,
            pos_y     => cur_y,
            collision => col_rot
        );

    u_col_down : entity work.collision_check
        port map (
            grid      => grid_in,
            piece_id  => cur_id,
            rot       => cur_rot,
            pos_x     => cur_x,
            pos_y     => down_y,
            collision => col_down
        );

    process(clk)
    begin
        if rising_edge(clk) then
            if rst = '1' then
                state          <= ST_SPAWN;
                cur_id         <= EMPTY_CELL;
                cur_rot        <= (others => '0');
                cur_x          <= (others => '0');
                cur_y          <= (others => '0');
                grav_cnt       <= 0;
                next_en        <= '0';
                lock_en        <= '0';
                lock_piece_id  <= EMPTY_CELL;
                lock_rot       <= (others => '0');
                lock_pos_x     <= (others => '0');
                lock_pos_y     <= (others => '0');
                clear_lines_en <= '0';
                game_over      <= '0';
            else
                -- One-cycle pulse defaults; overridden by the active state.
                next_en        <= '0';
                lock_en        <= '0';
                clear_lines_en <= '0';
                game_over      <= '0';

                case state is

                    when ST_SPAWN =>
                        cur_id   <= piece_id;
                        cur_rot  <= (others => '0');
                        cur_x    <= SPAWN_X_S;
                        cur_y    <= SPAWN_Y_S;
                        grav_cnt <= 0;
                        next_en  <= '1';
                        state    <= ST_SPAWN_CHECK;

                    when ST_SPAWN_CHECK =>
                        if col_spawn = '1' then
                            game_over <= '1';
                            cur_id    <= EMPTY_CELL;
                            state     <= ST_GAME_OVER;
                        else
                            state <= ST_FALL;
                        end if;

                    when ST_FALL =>
                        if grav_tick = '1' then
                            grav_cnt <= 0;
                        else
                            grav_cnt <= grav_cnt + 1;
                        end if;

                        -- Command priority: hard drop > rotate > horizontal > gravity.
                        if hard_drop = '1' then
                            state <= ST_DROP;
                        elsif rotate_cw = '1' then
                            if col_rot = '0' then
                                cur_rot <= rot_r;
                            end if;
                        elsif move_left = '1' then
                            if col_left = '0' then
                                cur_x <= left_x;
                            end if;
                        elsif move_right = '1' then
                            if col_right = '0' then
                                cur_x <= right_x;
                            end if;
                        elsif grav_tick = '1' then
                            if col_down = '0' then
                                cur_y <= down_y;
                            else
                                state <= ST_LOCK;
                            end if;
                        end if;

                    when ST_DROP =>
                        if col_down = '0' then
                            cur_y <= down_y;
                        else
                            state <= ST_LOCK;
                        end if;

                    when ST_LOCK =>
                        lock_en       <= '1';
                        lock_piece_id <= cur_id;
                        lock_rot      <= cur_rot;
                        lock_pos_x    <= cur_x;
                        lock_pos_y    <= cur_y;
                        state         <= ST_CLEAR;

                    when ST_CLEAR =>
                        clear_lines_en <= '1';
                        state          <= ST_CLEAR_WAIT;

                    when ST_CLEAR_WAIT =>
                        if clear_done = '1' then
                            state <= ST_SPAWN;
                        end if;

                    when ST_GAME_OVER =>
                        game_over <= '1';
                        cur_id    <= EMPTY_CELL;

                    when others =>
                        state <= ST_SPAWN;
                end case;
            end if;
        end if;
    end process;

    -- Directly compatible with game_board_renderer's optional active inputs.
    active_piece_id <= cur_id;
    active_rot      <= cur_rot;
    active_pos_x    <= cur_x;
    active_pos_y    <= cur_y;

end architecture rtl;
