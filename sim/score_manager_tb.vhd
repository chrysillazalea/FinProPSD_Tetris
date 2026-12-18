library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity score_manager_tb is
end entity score_manager_tb;

architecture sim of score_manager_tb is
    constant CLK_PERIOD : time := 40 ns;

    signal clk           : std_logic := '0';
    signal rst           : std_logic := '1';
    signal clear_done    : std_logic := '0';
    signal lines_cleared : unsigned(2 downto 0) := (others => '0');
    signal score_bcd     : std_logic_vector(15 downto 0);
    signal level_bcd     : std_logic_vector(3 downto 0);
    signal sim_done      : boolean := false;
begin

    clk_proc : process
    begin
        while not sim_done loop
            clk <= '0'; wait for CLK_PERIOD / 2;
            clk <= '1'; wait for CLK_PERIOD / 2;
        end loop;
        wait;
    end process;

    uut : entity work.score_manager
        generic map (
            LINES_PER_LEVEL => 10
        )
        port map (
            clk           => clk,
            rst           => rst,
            clear_done    => clear_done,
            lines_cleared => lines_cleared,
            score_bcd     => score_bcd,
            level_bcd     => level_bcd
        );

    stim_proc : process
        procedure pulse_clear (
            constant n : integer
        ) is
        begin
            lines_cleared <= to_unsigned(n, 3);
            clear_done    <= '1';
            wait until rising_edge(clk);
            clear_done    <= '0';
            wait for 1 ns;
        end procedure;

        procedure check_state (
            constant label_s   : string;
            constant exp_score : std_logic_vector(15 downto 0);
            constant exp_level : std_logic_vector(3 downto 0)
        ) is
        begin
            assert score_bcd = exp_score
                report "FAIL (" & label_s & "): score_bcd mismatch"
                severity failure;
            assert level_bcd = exp_level
                report "FAIL (" & label_s & "): level_bcd mismatch"
                severity failure;
        end procedure;
    begin
        -- 1. Reset state
        rst <= '1';
        wait for CLK_PERIOD * 2;
        wait until rising_edge(clk);
        rst <= '0';
        wait for 1 ns;
        check_state("after reset", x"0000", x"1");

        -- 2. Zero lines cleared changes nothing
        pulse_clear(0);
        check_state("0 lines", x"0000", x"1");

        -- 3. Single (+100), double (+300), triple (+500), tetris (+800)
        -- Total lines: 1 + 2 + 3 + 4 = 10 -> advances to level 2!
        -- Total score: 100 + 300 + 500 + 800 = 1700
        pulse_clear(1);
        check_state("1 line", x"0100", x"1");

        pulse_clear(2);
        check_state("2 lines", x"0400", x"1");

        pulse_clear(3);
        check_state("3 lines", x"0900", x"1");

        pulse_clear(4);
        check_state("4 lines + level up", x"1700", x"2");

        -- 4. Carry over remainder when crossing LINES_PER_LEVEL
        -- 3 + 4 + 4 = 11 lines -> level 3 with 1 remainder line
        -- Score: 1700 + 500 + 800 + 800 = 3800
        pulse_clear(3);
        pulse_clear(4);
        pulse_clear(4);
        check_state("remainder carry", x"3800", x"3");

        -- 5. Score clamps at 9999 and level advances
        -- 8 * 800 = 6400 -> 3800 + 6400 = 10200 -> clamped to 9999
        -- Lines in level 3: 1 + 32 = 33 -> +3 levels -> level 6 (3 remainder)
        for i in 1 to 8 loop
            pulse_clear(4);
        end loop;
        check_state("score clamp 9999", x"9999", x"6");

        -- 6. Level clamps at 9 (10 more quads = 40 lines -> well past level 9)
        for i in 1 to 10 loop
            pulse_clear(4);
        end loop;
        check_state("level clamp 9", x"9999", x"9");

        -- 7. Reset clears back to 0000 / level 1
        rst <= '1';
        wait until rising_edge(clk);
        rst <= '0';
        wait for 1 ns;
        check_state("second reset", x"0000", x"1");

        report "PASS: score_manager scoring, BCD carry, level-up, clamping, and reset verified!" severity note;
        sim_done <= true;
        wait;
    end process;

end architecture sim;
