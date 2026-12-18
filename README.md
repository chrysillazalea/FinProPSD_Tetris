# Tetris FPGA (Zybo Z7-10)

Final Project Perancangan Sistem Digital (PSD): implementasi game Tetris pakai VHDL di board Digilent Zybo Z7-10 dengan output HDMI 640x480 @ 60Hz.

## Hardware & Software

- Board: Digilent Zybo Z7-10 (`xc7z010clg400-1`)
- Tool: Xilinx / AMD Vivado
- Bahasa: VHDL
- I/O yang dipakai: HDMI TX, 4 Push Button (`BTN0`-`BTN3`), Slide Switch (`SW0` untuk reset)

## Struktur Folder

```text
.
├── constraints/
│   └── Zybo-Z7-Master.xdc
├── src/
│   ├── clk_gen.vhd
│   ├── vga_timing.vhd
│   ├── tmds_encoder.vhd
│   ├── hdmi_tx.vhd
│   ├── display_test_top.vhd
│   ├── btn_controller.vhd
│   ├── tetris_pkg.vhd
│   ├── tetromino_gen.vhd
│   ├── collision_check.vhd
│   ├── grid_manager.vhd
│   ├── game_board_renderer.vhd
│   ├── hud_renderer.vhd
│   ├── score_manager.vhd
│   └── tetris_controller.vhd
└── sim/
    ├── clk_gen_tb.vhd
    ├── vga_timing_tb.vhd
    ├── tmds_encoder_tb.vhd
    ├── hdmi_tx_tb.vhd
    ├── btn_controller_tb.vhd
    ├── tetromino_gen_tb.vhd
    ├── collision_check_tb.vhd
    ├── grid_manager_tb.vhd
    ├── game_board_renderer_tb.vhd
    ├── hud_renderer_tb.vhd
    ├── score_manager_tb.vhd
    └── tetris_controller_tb.vhd
```

## Modul yang Sudah Dibuat

**Display & HDMI**
- `clk_gen.vhd` : MMCM clock generator (25.18 MHz pixel clock & 125.89 MHz TMDS clock) + reset sync
- `vga_timing.vhd` : timing generator 640x480 @ 60Hz
- `tmds_encoder.vhd` : encoder DVI 8b/10b TMDS
- `hdmi_tx.vhd` : serializer HDMI (`OSERDESE2` + `OBUFDS`)
- `display_test_top.vhd` : top-level game Tetris terintegrasi dengan output HDMI

**Input & Core Logic**
- `btn_controller.vhd` : synchronizer, debouncer, dan edge detector untuk 4 tombol
- `tetris_pkg.vhd` : konstanta, tipe grid 10x20, dan bentuk 7 tetromino
- `tetromino_gen.vhd` : random piece generator pakai 16-bit LFSR
- `collision_check.vhd` : cek tabrakan dengan dinding, lantai, dan blok di grid
- `grid_manager.vhd` : lock bidak ke grid 10x20 dan line clearing
- `game_board_renderer.vhd` : render grid terkunci, border, grid line, dan falling piece ke sinyal RGB
- `hud_renderer.vhd` : render panel HUD (Next Piece preview, Score, Level) dan banner overlay Game Over
- `score_manager.vhd` : penghitung skor BCD 4 digit (0000–9999) dan level 1–9 berdasarkan jumlah baris yang terhapus
- `tetris_controller.vhd` : FSM gameplay untuk spawn, gerak, rotasi, hard drop, lock, line clear, kecepatan jatuh per level, dan top-out

## Arsitektur Gameplay Terintegrasi

`display_test_top.vhd` menghubungkan seluruh modul gameplay pada clock `clk_pix` dan reset sinkron yang sama:

1. `btn_controller` melakukan sinkronisasi, debounce, dan edge detection pada `btn(3 downto 0)`, lalu menghasilkan pulse satu cycle.
2. `tetris_controller` memakai pulse tombol untuk menggerakkan dan memutar falling piece, serta memvalidasi setiap langkah lewat `collision_check`.
3. `tetromino_gen` menyuplai `piece_id` berikutnya; `tetris_controller` langsung meng-latch dan memberi pulse `next_en` saat spawn, sehingga selama bidak jatuh `piece_id` sekaligus menjadi preview *Next Piece* di HUD.
4. Saat piece terkunci, `tetris_controller` mengirim `lock_en` dan data posisi/rotasi ke `grid_manager`, lalu menjalankan handshake `clear_lines_en`/`clear_done` untuk line clearing.
5. `score_manager` menerima pulse `clear_done` dan `lines_cleared` (1=+100, 2=+300, 3=+500, 4=+800; level naik tiap 10 baris hingga level 9) untuk memperbarui `score_bcd` dan `level_bcd` (yang juga mempercepat gravitasi di `tetris_controller`).
6. `game_board_renderer` menggabungkan `grid_out` dari `grid_manager` dengan overlay falling piece dari `tetris_controller`, lalu `hud_renderer` menambahkan overlay Next Piece, Score, Level, dan banner Game Over sebelum dikirim ke `hdmi_tx` melalui timing VGA yang sudah ada.
7. LED0 tetap menandakan MMCM lock. LED1 berkedip sebagai heartbeat dan menyala terus saat `game_over`.

### Mapping Tombol

| Tombol | Pin | Fungsi |
|---|---|---|
| `btn[0]` / BTN0 | K18 | Geser kiri (`move_left`) |
| `btn[1]` / BTN1 | P16 | Geser kanan (`move_right`) |
| `btn[2]` / BTN2 | K19 | Rotasi searah jarum jam (`rotate_cw`) |
| `btn[3]` / BTN3 | Y16 | Hard drop |

`sw[0]` / SW0 tetap berfungsi sebagai reset aktif-high. Board dikosongkan melalui reset tersebut; input `clear_board` pada `grid_manager` sengaja ditahan tidak aktif.

## Cara Pakai di Vivado

1. Buat RTL Project baru di Vivado untuk part `xc7z010clg400-1` (Zybo Z7-10).
2. Add semua file di `src/` sebagai Design Sources.
3. Add `constraints/Zybo-Z7-Master.xdc` sebagai Constraints.
4. Add file di `sim/` sebagai Simulation Sources kalau mau jalanin behavioral simulation.
5. Untuk tes di board, tinggal Run Synthesis, Implementation, lalu Generate Bitstream.

## Author

Chrysilla Azalea Pangkey
