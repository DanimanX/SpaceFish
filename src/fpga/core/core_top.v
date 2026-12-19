//
// core_top: SpaceFish (Taito F3 System) on the Analogue Pocket.
//
// Top-level APF core wrapper. Bridges openFPGA framework pins and protocols
// (bridge bus, commands, video/audio serializers, DRAM/PSRAM controllers)
// into the SpaceFish pocket top (f3_pocket_top.sv).
//
// Modified 2026-12-19 by Javier (RndMnkIII): Analogizer support (cartridge-port
// video DAC and SNAC controllers, analogizer.bin settings read-back, optional
// Pocket screen blanking). The game logic is unchanged. See Analogizer.md.
//
`default_nettype none

module core_top (

//
// physical connections
//

///////////////////////////////////////////////////
// clock inputs 74.25mhz. not phase aligned, so treat these domains as asynchronous

input   wire            clk_74a, // mainclk1
input   wire            clk_74b, // mainclk1

///////////////////////////////////////////////////
// cartridge interface
// switches between 3.3v and 5v mechanically
// output enable for multibit translators controlled by pic32

// GBA AD[15:8]
inout   wire    [7:0]   cart_tran_bank2,
output  wire            cart_tran_bank2_dir,

// GBA AD[7:0]
inout   wire    [7:0]   cart_tran_bank3,
output  wire            cart_tran_bank3_dir,

// GBA A[23:16]
inout   wire    [7:0]   cart_tran_bank1,
output  wire            cart_tran_bank1_dir,

// GBA [7] PHI#
// GBA [6] WR#
// GBA [5] RD#
// GBA [4] CS1#/CS#
//     [3:0] unwired
inout   wire    [7:4]   cart_tran_bank0,
output  wire            cart_tran_bank0_dir,

// GBA CS2#/RES#
inout   wire            cart_tran_pin30,
output  wire            cart_tran_pin30_dir,
output  wire            cart_pin30_pwroff_reset,

// GBA IRQ/DRQ
inout   wire            cart_tran_pin31,
output  wire            cart_tran_pin31_dir,

// infrared
input   wire            port_ir_rx,
output  wire            port_ir_tx,
output  wire            port_ir_rx_disable,

// GBA link port
inout   wire            port_tran_si,
output  wire            port_tran_si_dir,
inout   wire            port_tran_so,
output  wire            port_tran_so_dir,
inout   wire            port_tran_sck,
output  wire            port_tran_sck_dir,
inout   wire            port_tran_sd,
output  wire            port_tran_sd_dir,

///////////////////////////////////////////////////
// cellular psram 0 and 1, two chips (64mbit x2 dual die per chip)

output  wire    [21:16] cram0_a,
inout   wire    [15:0]  cram0_dq,
input   wire            cram0_wait,
output  wire            cram0_clk,
output  wire            cram0_adv_n,
output  wire            cram0_cre,
output  wire            cram0_ce0_n,
output  wire            cram0_ce1_n,
output  wire            cram0_oe_n,
output  wire            cram0_we_n,
output  wire            cram0_ub_n,
output  wire            cram0_lb_n,

output  wire    [21:16] cram1_a,
inout   wire    [15:0]  cram1_dq,
input   wire            cram1_wait,
output  wire            cram1_clk,
output  wire            cram1_adv_n,
output  wire            cram1_cre,
output  wire            cram1_ce0_n,
output  wire            cram1_ce1_n,
output  wire            cram1_oe_n,
output  wire            cram1_we_n,
output  wire            cram1_ub_n,
output  wire            cram1_lb_n,

///////////////////////////////////////////////////
// sdram, 512mbit 16bit

output  wire    [12:0]  dram_a,
output  wire    [1:0]   dram_ba,
inout   wire    [15:0]  dram_dq,
output  wire    [1:0]   dram_dqm,
output  wire            dram_clk,
output  wire            dram_cke,
output  wire            dram_ras_n,
output  wire            dram_cas_n,
output  wire            dram_we_n,

///////////////////////////////////////////////////
// sram, 1mbit 16bit

output  wire    [16:0]  sram_a,
inout   wire    [15:0]  sram_dq,
output  wire            sram_oe_n,
output  wire            sram_we_n,
output  wire            sram_ub_n,
output  wire            sram_lb_n,

///////////////////////////////////////////////////
// vblank driven by dock for sync in a certain mode

input   wire            vblank,

///////////////////////////////////////////////////
// i/o to 6515D breakout usb uart

output  wire            dbg_tx,
input   wire            dbg_rx,

///////////////////////////////////////////////////
// i/o pads near jtag connector user can solder to

output  wire            user1,
input   wire            user2,

///////////////////////////////////////////////////
// RFU internal i2c bus

inout   wire            aux_sda,
output  wire            aux_scl,

///////////////////////////////////////////////////
// RFU, do not use
output  wire            vpll_feed,

//
// logical connections
//

///////////////////////////////////////////////////
// video, audio output to scaler
output  wire    [23:0]  video_rgb,
output  wire            video_rgb_clock,
output  wire            video_rgb_clock_90,
output  wire            video_de,
output  wire            video_skip,
output  wire            video_vs,
output  wire            video_hs,

output  wire            audio_mclk,
input   wire            audio_adc,
output  wire            audio_dac,
output  wire            audio_lrck,

///////////////////////////////////////////////////
// bridge bus connection
// synchronous to clk_74a
output  wire            bridge_endian_little,
input   wire    [31:0]  bridge_addr,
input   wire            bridge_rd,
output  reg     [31:0]  bridge_rd_data,
input   wire            bridge_wr,
input   wire    [31:0]  bridge_wr_data,

///////////////////////////////////////////////////
// controller data
input   wire    [31:0]  cont1_key,
input   wire    [31:0]  cont2_key,
input   wire    [31:0]  cont3_key,
input   wire    [31:0]  cont4_key,
input   wire    [31:0]  cont1_joy,
input   wire    [31:0]  cont2_joy,
input   wire    [31:0]  cont3_joy,
input   wire    [31:0]  cont4_joy,
input   wire    [15:0]  cont1_trig,
input   wire    [15:0]  cont2_trig,
input   wire    [15:0]  cont3_trig,
input   wire    [15:0]  cont4_trig

);

// Unused peripherals tie-off
assign port_ir_tx = 0;
assign port_ir_rx_disable = 1;
assign bridge_endian_little = 1;

// The cartridge port (cart_tran_*, cart_pin30_pwroff_reset) is driven by the
// Analogizer layer at the end of this file.

assign port_tran_so = 1'bz;
assign port_tran_so_dir = 1'b0;
assign port_tran_si = 1'bz;
assign port_tran_si_dir = 1'b0;
assign port_tran_sck = 1'bz;
assign port_tran_sck_dir = 1'b0;
assign port_tran_sd = 1'bz;
assign port_tran_sd_dir = 1'b0;

// cram1 is unused
assign cram1_a     = 6'd0;
assign cram1_dq    = 16'hzzzz;
assign cram1_clk   = 1'b0;
assign cram1_adv_n = 1'b1;
assign cram1_cre   = 1'b0;
assign cram1_ce0_n = 1'b1;
assign cram1_ce1_n = 1'b1;
assign cram1_oe_n  = 1'b1;
assign cram1_we_n  = 1'b1;
assign cram1_ub_n  = 1'b1;
assign cram1_lb_n  = 1'b1;

assign dbg_tx    = 1'bZ;
assign user1     = 1'bZ;
assign vpll_feed = 1'bZ;
assign aux_scl   = 1'bZ;

wire [31:0] cmd_bridge_rd_data;
wire [31:0] nv_bridge_rd_data;

// Analogizer settings read-back window (0xF7xxxxxx, data slot 10 "analogizer.bin")
wire [31:0] ana_bridge_rd_data;

always @(*) begin
    casex(bridge_addr)
    default:      bridge_rd_data <= 0;
    32'h100000xx: bridge_rd_data <= nv_bridge_rd_data;
    32'hF7xxxxxx: bridge_rd_data <= ana_bridge_rd_data;
    32'hF8xxxxxx: bridge_rd_data <= cmd_bridge_rd_data;
    endcase
end

wire reset_n;
wire boot_done;
wire pll_locked_core;

wire status_boot_done  = pll_locked_core;
wire status_setup_done = pll_locked_core;
wire status_running    = reset_n;

wire dataslot_requestread;
wire [15:0] dataslot_requestread_id;
wire dataslot_requestwrite;
wire [15:0] dataslot_requestwrite_id;
wire [31:0] dataslot_requestwrite_size;
wire dataslot_update;
wire [15:0] dataslot_update_id;
wire [31:0] dataslot_update_size;
wire dataslot_allcomplete;

core_bridge_cmd icb (
    .clk                ( clk_74a ),
    .reset_n            ( reset_n ),

    .bridge_endian_little   ( bridge_endian_little ),
    .bridge_addr            ( bridge_addr ),
    .bridge_rd              ( bridge_rd ),
    .bridge_rd_data         ( cmd_bridge_rd_data ),
    .bridge_wr              ( bridge_wr ),
    .bridge_wr_data         ( bridge_wr_data ),

    .status_boot_done       ( status_boot_done ),
    .status_setup_done      ( status_setup_done ),
    .status_running         ( status_running ),

    .dataslot_requestread       ( dataslot_requestread ),
    .dataslot_requestread_id    ( dataslot_requestread_id ),
    .dataslot_requestread_ack   ( 1'b1 ),
    .dataslot_requestread_ok    ( 1'b1 ),

    .dataslot_requestwrite      ( dataslot_requestwrite ),
    .dataslot_requestwrite_id   ( dataslot_requestwrite_id ),
    .dataslot_requestwrite_size ( dataslot_requestwrite_size ),
    .dataslot_requestwrite_ack  ( 1'b1 ),
    .dataslot_requestwrite_ok   ( 1'b1 ),

    .dataslot_update            ( dataslot_update ),
    .dataslot_update_id         ( dataslot_update_id ),
    .dataslot_update_size       ( dataslot_update_size ),
    .dataslot_allcomplete       ( dataslot_allcomplete ),

    .rtc_epoch_seconds      ( ),
    .rtc_date_bcd           ( ),
    .rtc_time_bcd           ( ),
    .rtc_valid              ( ),

    .savestate_supported    ( 1'b0 ),
    .savestate_addr         ( 32'd0 ),
    .savestate_size         ( 32'd0 ),
    .savestate_maxloadsize  ( 32'd0 ),
    .savestate_start        ( ),
    .savestate_start_ack    ( 1'b0 ),
    .savestate_start_busy   ( 1'b0 ),
    .savestate_start_ok     ( 1'b0 ),
    .savestate_start_err    ( 1'b0 ),
    .savestate_load         ( ),
    .savestate_load_ack     ( 1'b0 ),
    .savestate_load_busy    ( 1'b0 ),
    .savestate_load_ok      ( 1'b0 ),
    .savestate_load_err     ( 1'b0 ),

    .osnotify_inmenu        ( ),

    .target_dataslot_read       ( 1'b0 ),
    .target_dataslot_write      ( 1'b0 ),
    .target_dataslot_getfile    ( 1'b0 ),
    .target_dataslot_openfile   ( 1'b0 ),
    .target_dataslot_ack        ( ),
    .target_dataslot_done       ( ),
    .target_dataslot_err        ( ),
    .target_dataslot_id         ( 16'd0 ),
    .target_dataslot_slotoffset ( 32'd0 ),
    .target_dataslot_bridgeaddr ( 32'd0 ),
    .target_dataslot_length     ( 32'd0 ),

    .target_buffer_param_struct ( 32'd0 ),
    .target_buffer_resp_struct  ( 32'd0 ),

    .datatable_addr         ( 10'd0 ),
    .datatable_wren         ( 1'b0 ),
    .datatable_data         ( 32'd0 ),
    .datatable_q            ( )
);

// Controller words with the SNAC pads merged in (clk_74a), from the Analogizer layer
wire [31:0] cont1_key_mix, cont2_key_mix, cont1_joy_mix, cont2_joy_mix;

// Pocket video, before the optional Analogizer screen blanking
wire [23:0] pocket_rgb;

// Native raster tap of the game for the Analogizer layer (clk_sys domain)
wire        ana_clk, ana_ce, ana_hs, ana_vs, ana_hb, ana_vb;
wire [23:0] ana_rgb;

f3_pocket_top if3 (
    .clk_74a                    ( clk_74a ),
    .apf_reset_n                ( reset_n ),

    .bridge_addr                ( bridge_addr ),
    .bridge_rd                  ( bridge_rd ),
    .nv_bridge_rd_data          ( nv_bridge_rd_data ),
    .bridge_wr                  ( bridge_wr ),
    .bridge_wr_data             ( bridge_wr_data ),

    .pad_key                    ( cont1_key_mix ),
    .pad_key2                   ( cont2_key_mix[15:0] ),
    .apf_dataslot_complete      ( dataslot_allcomplete ),

    .video_rgb          ( pocket_rgb ),
    .video_rgb_clock    ( video_rgb_clock ),
    .video_rgb_clock_90 ( video_rgb_clock_90 ),
    .video_de           ( video_de ),
    .video_skip         ( video_skip ),
    .video_vs           ( video_vs ),
    .video_hs           ( video_hs ),

    .ana_clk            ( ana_clk ),
    .ana_ce             ( ana_ce ),
    .ana_rgb            ( ana_rgb ),
    .ana_hs             ( ana_hs ),
    .ana_vs             ( ana_vs ),
    .ana_hb             ( ana_hb ),
    .ana_vb             ( ana_vb ),

    .audio_mclk         ( audio_mclk ),
    .audio_lrck         ( audio_lrck ),
    .audio_dac          ( audio_dac ),

    .dram_a             ( dram_a ),
    .dram_ba            ( dram_ba ),
    .dram_dq            ( dram_dq ),
    .dram_dqm           ( dram_dqm ),
    .dram_clk           ( dram_clk ),
    .dram_cke           ( dram_cke ),
    .dram_ras_n         ( dram_ras_n ),
    .dram_cas_n         ( dram_cas_n ),
    .dram_we_n          ( dram_we_n ),

    .cram0_a            ( cram0_a ),
    .cram0_dq           ( cram0_dq ),
    .cram0_wait         ( cram0_wait ),
    .cram0_clk          ( cram0_clk ),
    .cram0_adv_n        ( cram0_adv_n ),
    .cram0_cre          ( cram0_cre ),
    .cram0_ce0_n        ( cram0_ce0_n ),
    .cram0_ce1_n        ( cram0_ce1_n ),
    .cram0_oe_n         ( cram0_oe_n ),
    .cram0_we_n         ( cram0_we_n ),
    .cram0_ub_n         ( cram0_ub_n ),
    .cram0_lb_n         ( cram0_lb_n ),

    .sram_a             ( sram_a ),
    .sram_dq            ( sram_dq ),
    .sram_oe_n          ( sram_oe_n ),
    .sram_we_n          ( sram_we_n ),
    .sram_ub_n          ( sram_ub_n ),
    .sram_lb_n          ( sram_lb_n ),

    .boot_done          ( boot_done ),
    .pll_locked_o       ( pll_locked_core )
);

// ---------------------------------------------------------------- Analogizer
// Analog video and SNAC controllers on the cartridge port. The layer taps the
// game's native raster (320 x 224/232 at 59 Hz, 15.44 kHz) in the clk_sys domain.
//   clk_sys = 74.25 MHz * 115 / 8 / 20 = 53 367 187.5 Hz (f3_pll.sv)
//   NTSC_PHASE_INC = round(315e6/88 * 2^40 / clk_sys), PAL_PHASE_INC = round(4433618.75 * 2^40 / clk_sys)
//   COLORBURST_RANGE = {start, NTSC end, PAL end} in clk_sys cycles after hsync: 0.84, 4.16 and 5.0 us
// The game takes player 1 only, so one N64 pad is polled and no gun is used.
wire ana_pocket_blank;

analogizer_layer #(
    .MASTER_CLK_FREQ  ( 53_367_188 ),
    .LINE_LENGTH      ( 320 ),
    .NTSC_PHASE_INC   ( 40'd73748534142 ),
    .PAL_PHASE_INC    ( 40'd91344805621 ),
    .COLORBURST_RANGE ( {7'd45, 10'd222, 10'd267} ),
    .N64_PADS         ( 1 )
) analogizer (
    .clk_74a ( clk_74a ), .reset_n ( reset_n ), .pll_locked ( pll_locked_core ),
    .bridge_endian_little ( bridge_endian_little ), .bridge_addr ( bridge_addr ),
    .bridge_rd ( bridge_rd ), .bridge_wr ( bridge_wr ), .bridge_wr_data ( bridge_wr_data ),
    .bridge_rd_hit (), .bridge_rd_data ( ana_bridge_rd_data ),
    // core_bridge_cmd already accepts every data slot: the router is not used
    .slot_req ( 1'b0 ), .slot_id ( 16'd0 ), .core_slot_req (), .core_slot_ack ( 1'b1 ), .core_slot_ok ( 1'b1 ),
    .slot_ack (), .slot_ok (),
    // SNAC pads replace the Pocket controls of the players they are assigned to
    .cont1_key_in ( cont1_key ), .cont2_key_in ( cont2_key ), .cont1_key_out ( cont1_key_mix ), .cont2_key_out ( cont2_key_mix ),
    .cont1_joy_in ( cont1_joy ), .cont2_joy_in ( cont2_joy ), .cont1_joy_out ( cont1_joy_mix ), .cont2_joy_out ( cont2_joy_mix ),
    // the game reads digital controls only: SNAC sticks act as the D-pad
    .stick_analog ( 1'b0 ), .snac_p3_key (), .snac_p4_key (),

    .clk_vid ( ana_clk ), .ce_pix ( ana_ce ),
    .r ( ana_rgb[23:16] ), .g ( ana_rgb[15:8] ), .b ( ana_rgb[7:0] ),
    .hs ( ana_hs ), .vs ( ana_vs ), .hblank ( ana_hb ), .vblank ( ana_vb ),
    .pocket_blank_screen ( ana_pocket_blank ),

    // no light gun games in the Taito F3 library
    .gun_game ( 1'b0 ), .gun_active (), .gun_cal_btn ( 1'b0 ), .gun_adj_btn ( 5'd0 ),
    .gun_aim_x (), .gun_aim_y (), .gun_fire (), .gun_bomb (), .gun_coin (),
    .gun_two (), .gun_aim2_x (), .gun_aim2_y (), .gun_fire2 (), .gun_bomb2 (),
    .gun_sync_low (),

    .cart_tran_bank2 ( cart_tran_bank2 ), .cart_tran_bank2_dir ( cart_tran_bank2_dir ),
    .cart_tran_bank3 ( cart_tran_bank3 ), .cart_tran_bank3_dir ( cart_tran_bank3_dir ),
    .cart_tran_bank1 ( cart_tran_bank1 ), .cart_tran_bank1_dir ( cart_tran_bank1_dir ),
    .cart_tran_bank0 ( cart_tran_bank0 ), .cart_tran_bank0_dir ( cart_tran_bank0_dir ),
    .cart_tran_pin30 ( cart_tran_pin30 ), .cart_tran_pin30_dir ( cart_tran_pin30_dir ),
    .cart_pin30_pwroff_reset ( cart_pin30_pwroff_reset ),
    .cart_tran_pin31 ( cart_tran_pin31 ), .cart_tran_pin31_dir ( cart_tran_pin31_dir )
);

// "Blank Pocket screen" (analogizer.bin): black picture on the Pocket/Dock while the Analogizer is
// on. Only the visible pixels are blanked; the end-of-line scaler slot commands pass.
`ifdef ANALOGIZER_LITE
// Lite build: no Pocket screen blanking (saves logic in a device that is full)
assign video_rgb = pocket_rgb;
`else
assign video_rgb = (ana_pocket_blank && video_de) ? 24'd0 : pocket_rgb;
`endif

endmodule
`default_nettype wire
