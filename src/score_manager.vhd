library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- Tracks 4-digit BCD score (0000..9999) and 1-digit BCD level (1..9) from
-- grid_manager line-clear completions.
--
-- Scoring per clear_done pulse:
--   1 line  = +100
--   2 lines = +300
--   3 lines = +500
--   4 lines = +800
-- Score saturates at 9999; level starts at 1, increments every
-- LINES_PER_LEVEL cleared lines, and saturates at 9.
entity score_manager is
    generic (
        -- Must be >= 4 (max lines cleared per lock is 4).
        LINES_PER_LEVEL : positive := 10
    );
    port (
        clk           : in  std_logic;
        rst           : in  std_logic;                     -- Active-high sync reset
        clear_done    : in  std_logic;                     -- 1-cycle pulse from grid_manager
        lines_cleared : in  unsigned(2 downto 0);          -- Lines cleared (0..4)
        score_bcd     : out std_logic_vector(15 downto 0); -- 4-digit BCD (0000..9999)
        level_bcd     : out std_logic_vector(3 downto 0)   -- 1-digit BCD (1..9)
    );
end entity score_manager;

architecture rtl of score_manager is
    signal d3             : integer range 0 to 9 := 0; -- thousands
    signal d2             : integer range 0 to 9 := 0; -- hundreds
    signal d1             : integer range 0 to 9 := 0; -- tens
    signal d0             : integer range 0 to 9 := 0; -- ones
    signal level_reg      : integer range 1 to 9 := 1;
    signal lines_in_level : integer range 0 to LINES_PER_LEVEL - 1 := 0;
begin

    process(clk)
        variable lines_n    : integer range 0 to 7;
        variable add_h      : integer range 0 to 8;
        variable sum_d2     : integer range 0 to 17;
        variable next_lines : integer range 0 to LINES_PER_LEVEL + 6;
    begin
        if rising_edge(clk) then
            if rst = '1' then
                d3             <= 0;
                d2             <= 0;
                d1             <= 0;
                d0             <= 0;
                level_reg      <= 1;
                lines_in_level <= 0;
            elsif clear_done = '1' then
                lines_n := to_integer(lines_cleared);

                case lines_n is
                    when 1      => add_h := 1; -- +100
                    when 2      => add_h := 3; -- +300
                    when 3      => add_h := 5; -- +500
                    when 4      => add_h := 8; -- +800
                    when others => add_h := 0;
                end case;

                if add_h > 0 then
                    sum_d2 := d2 + add_h;
                    if sum_d2 >= 10 then
                        if d3 = 9 then
                            d3 <= 9;
                            d2 <= 9;
                            d1 <= 9;
                            d0 <= 9;
                        else
                            d3 <= d3 + 1;
                            d2 <= sum_d2 - 10;
                        end if;
                    else
                        d2 <= sum_d2;
                    end if;
                end if;

                if lines_n >= 1 and lines_n <= 4 and level_reg < 9 then
                    next_lines := lines_in_level + lines_n;
                    if next_lines >= LINES_PER_LEVEL then
                        level_reg      <= level_reg + 1;
                        lines_in_level <= next_lines - LINES_PER_LEVEL;
                    else
                        lines_in_level <= next_lines;
                    end if;
                end if;
            end if;
        end if;
    end process;

    score_bcd <= std_logic_vector(to_unsigned(d3, 4)) &
                 std_logic_vector(to_unsigned(d2, 4)) &
                 std_logic_vector(to_unsigned(d1, 4)) &
                 std_logic_vector(to_unsigned(d0, 4));
    level_bcd <= std_logic_vector(to_unsigned(level_reg, 4));

end architecture rtl;
