// pk_io: APF Bridge & Controller adapter for SpaceFish (Taito F3 System)
//
// Converts APF data slot downloads and pad inputs into the MiSTer-compatible
// ioctl_* and joystick buses expected by the Taito F3 core.
//
`default_nettype none

module pk_io #(
	parameter [31:0] INTERACT_BASE = 32'hF000_0000
) (
	// ---- APF bridge bus ----------------------------------------------------
	input  wire        clk_74a,          // APF bridge clock (74.25 MHz)
	input  wire        apf_reset_n,
	input  wire [31:0] bridge_addr,      // synchronous to clk_74a
	input  wire        bridge_rd,
	output reg  [31:0] nv_bridge_rd_data = 32'hFFFF_FFFF,
	input  wire        bridge_wr,
	input  wire [31:0] bridge_wr_data,

	// ---- APF pad controller ------------------------------------------------
	input  wire [31:0] pad_key,          // APF key bitmap, player 1
	input  wire [15:0] pad_key2,         // APF key bitmap, player 2 (Pocket dock pad or Analogizer SNAC)
	input  wire        apf_dataslot_complete,

	// ---- Core side ---------------------------------------------------------
	input  wire        clk_sys,          // 53.37 MHz
	input  wire        clk_ram,          // 97.03 MHz (ioctl_* & FIFO read domain)
	input  wire        pll_locked,
	input  wire        vbl_rise,         // 1-cycle vblank pulse in clk_sys (~59.19 Hz)

	output reg  [127:0] status = 128'd0,
	output reg  [31:0] joystick_0 = 32'd0,
	output reg  [31:0] joystick_1 = 32'd0,
	output reg         core_reset_btn = 1'b0,
	output reg         service_mode = 1'b0,
	output reg         dbg_overlay = 1'b0,
	output reg  [1:0]  audio_boost = 2'd0,
	output reg  [1:0]  screen_orient = 2'd0,

	// ---- 93C46 EEPROM NVRAM (clk_sys domain) -------------------------------
	output reg         nv_wr = 1'b0,
	output reg  [5:0]  nv_addr = 6'd0,
	output reg  [15:0] nv_data = 16'd0,
	output reg  [5:0]  nv_sv_addr = 6'd0,
	input  wire [15:0] nv_sv_data,
	input  wire        nv_wrote,

	output reg         ioctl_download = 1'b0,
	output reg         ioctl_wr = 1'b0,
	output reg  [7:0]  ioctl_index = 8'd0,
	output reg  [26:0] ioctl_addr = 27'd0,
	output reg  [15:0] ioctl_dout = 16'd0,
	input  wire        ioctl_wait,

	output reg         boot_done = 1'b0,
	output reg         fifo_ovf = 1'b0
);

	// -------------------------------------------------------------------------
	// 1. APF interact.json register handler (clk_74a)
	// -------------------------------------------------------------------------
	reg reset_tog_74 = 1'b0;   // toggles on each Reset Core action (CDC-safe)
	reg service_check_74 = 1'b0;
	reg dbg_overlay_74 = 1'b0;
	reg [1:0] boost_list_74 = 2'd2;
	reg [1:0] orient_list_74 = 2'd0;
	reg [1:0] turbo_rate_74 = 2'd0;
	reg [3:0] turbo_mask_74 = 4'd0;

	// The Pocket menu's own reset arrives as host commands Reset Enter/Exit,
	// which only move apf_reset_n (core_bridge_cmd). Its rising edge (Reset
	// Exit) requests the same core reset as the interact.json action. The
	// ROM stays in SDRAM, so the game restarts without a reload.
	reg apf_reset_n_d = 1'b0;
	always @(posedge clk_74a) begin
		apf_reset_n_d <= apf_reset_n;
		if (apf_reset_n && !apf_reset_n_d) reset_tog_74 <= ~reset_tog_74;
		else if (bridge_wr) begin
			// bridge_endian_little = 1 byte-swaps 32-bit bridge_wr_data so APF
			// interact.json values arrive in [31:24]; accept either byte order.
			if (bridge_addr == INTERACT_BASE) begin
				if (bridge_wr_data[0] | bridge_wr_data[24]) reset_tog_74 <= ~reset_tog_74;
			end else if (bridge_addr == (INTERACT_BASE + 32'h4)) begin
				service_check_74 <= bridge_wr_data[0] | bridge_wr_data[24];
			end else if (bridge_addr == (INTERACT_BASE + 32'h8)) begin
				boost_list_74 <= bridge_wr_data[1:0] | bridge_wr_data[25:24];
			end else if (bridge_addr == (INTERACT_BASE + 32'hC)) begin
				dbg_overlay_74 <= bridge_wr_data[0] | bridge_wr_data[24];
			end else if (bridge_addr == (INTERACT_BASE + 32'h10)) begin
				orient_list_74 <= bridge_wr_data[1:0] | bridge_wr_data[25:24];
			end else if (bridge_addr == (INTERACT_BASE + 32'h14)) begin
				turbo_rate_74 <= bridge_wr_data[1:0] | bridge_wr_data[25:24];
			end else if (bridge_addr == (INTERACT_BASE + 32'h18)) begin
				turbo_mask_74[0] <= bridge_wr_data[0] | bridge_wr_data[24];
			end else if (bridge_addr == (INTERACT_BASE + 32'h1C)) begin
				turbo_mask_74[1] <= bridge_wr_data[0] | bridge_wr_data[24];
			end else if (bridge_addr == (INTERACT_BASE + 32'h20)) begin
				turbo_mask_74[2] <= bridge_wr_data[0] | bridge_wr_data[24];
			end else if (bridge_addr == (INTERACT_BASE + 32'h24)) begin
				turbo_mask_74[3] <= bridge_wr_data[0] | bridge_wr_data[24];
			end
		end
	end

	// Sync interact registers to clk_sys
	// clk_74a (74.25 MHz) is faster than clk_sys (53.37 MHz): a 1-cycle pulse
	// could be missed, so the reset request crosses as a toggle and is then
	// stretched to 65536 clk_sys cycles (~1.2 ms) so every block sees it.
	reg [2:0] rst_act_sync = 3'd0;
	reg [1:0] srv_sync = 2'd0;
	reg [1:0] ovl_sync = 2'd0;
	reg [1:0] orient_sync = 2'd0;
	reg [1:0] turbo_rate_sync = 2'd0;
	reg [3:0] turbo_mask_sync = 4'd0;
	// L1+R1 held ~20 ms toggles the debug overlay, independent of interact
	reg [20:0] ovl_hold = 21'd0;
	reg        ovl_tog  = 1'b0;
	always @(posedge clk_sys) begin
		if (!(pad_key[8] && pad_key[9])) ovl_hold <= 21'd0;
		else if (!ovl_hold[20]) begin
			ovl_hold <= ovl_hold + 21'd1;
			if (ovl_hold == 21'h0FFFFF) ovl_tog <= ~ovl_tog;
		end
	end
	reg [1:0] bst_sync = 2'd2;
	reg [15:0] rst_stretch = 16'd0;
	always @(posedge clk_sys) begin
		rst_act_sync    <= {rst_act_sync[1:0], reset_tog_74};
		srv_sync        <= {srv_sync[0], service_check_74};
		ovl_sync        <= {ovl_sync[0], dbg_overlay_74};
		bst_sync        <= boost_list_74; // static select
		orient_sync     <= orient_list_74;
		turbo_rate_sync <= turbo_rate_74;
		turbo_mask_sync <= turbo_mask_74;

		if (rst_act_sync[2] ^ rst_act_sync[1]) rst_stretch <= 16'hFFFF;
		else if (rst_stretch != 16'd0)         rst_stretch <= rst_stretch - 16'd1;

		core_reset_btn <= (rst_stretch != 16'd0);
		service_mode   <= srv_sync[1];
		dbg_overlay    <= ovl_sync[1] ^ ovl_tog;
		audio_boost    <= bst_sync;
		screen_orient  <= orient_sync;
		status[2]      <= srv_sync[1]; // MiSTer status[2] = Service Mode
		status[17:16]  <= bst_sync;    // MiSTer status[17:16] = Audio Boost
	end

	// -------------------------------------------------------------------------
	// 1b. 93C46 EEPROM NVRAM Bridge (Slot 2 @ 0x1000_0000..0x1000_007F)
	// -------------------------------------------------------------------------
	// 32 x 16-bit x2 shadow RAMs (128 bytes = 64 x 16-bit EEPROM words).
	// Inferred as Cyclone V MLAB (~32 MLAB cells, 0 M10K blocks) to save ALMs.
	(* ramstyle = "MLAB, no_rw_check" *) reg [15:0] nv_shadow_lo [0:31];
	(* ramstyle = "MLAB, no_rw_check" *) reg [15:0] nv_shadow_hi [0:31];
	integer nv_i;
	initial begin
		for (nv_i = 0; nv_i < 32; nv_i = nv_i + 1) begin
			nv_shadow_lo[nv_i] = 16'hFFFF;
			nv_shadow_hi[nv_i] = 16'hFFFF;
		end
	end

	wire is_nvram_addr = (bridge_addr[31:8] == 24'h100000) && !bridge_addr[7]; // 0x1000_0000..0x1000_007F

	// Boot load path: clk_74a bridge_wr -> clk_sys nv_wr (2x 16-bit writes)
	reg  [4:0] nv_ld_waddr_74 = 5'd0;
	reg [31:0] nv_ld_wdata_74 = 32'hFFFF_FFFF;
	reg        nv_ld_tog_74   = 1'b0;

	// Save mirror path: clk_sys nv_wrote -> scan 64 words -> clk_74a nv_shadow
	reg        nv_scan_active = 1'b0;
	reg        nv_scan_wait   = 1'b0;
	reg        nv_rescan      = 1'b0;
	reg  [5:0] nv_scan_idx    = 6'd0;
	reg [15:0] nv_scan_data   = 16'hFFFF;
	reg        nv_scan_tog    = 1'b0;
	reg        nv_ack_tog_74  = 1'b0;

	reg  [2:0] nv_scan_tog_74 = 3'd0;
	wire       nv_br_wr       = bridge_wr && is_nvram_addr;
	wire       nv_scan_edge   = nv_scan_tog_74[2] ^ nv_scan_tog_74[1];
	wire       nv_wr_lo       = nv_br_wr || (nv_scan_edge && !nv_scan_idx[0]);
	wire       nv_wr_hi       = nv_br_wr || (nv_scan_edge &&  nv_scan_idx[0]);
	wire [4:0] nv_waddr       = nv_br_wr ? bridge_addr[6:2] : nv_scan_idx[5:1];
	wire [15:0] nv_wdata_lo   = nv_br_wr ? bridge_wr_data[15:0]  : nv_scan_data;
	wire [15:0] nv_wdata_hi   = nv_br_wr ? bridge_wr_data[31:16] : nv_scan_data;

	always @(posedge clk_74a) begin
		nv_scan_tog_74 <= {nv_scan_tog_74[1:0], nv_scan_tog};

		if (nv_wr_lo) nv_shadow_lo[nv_waddr] <= nv_wdata_lo;
		if (nv_wr_hi) nv_shadow_hi[nv_waddr] <= nv_wdata_hi;

		if (nv_br_wr) begin
			nv_ld_waddr_74 <= bridge_addr[6:2];
			nv_ld_wdata_74 <= bridge_wr_data;
			nv_ld_tog_74   <= ~nv_ld_tog_74;
		end else if (nv_scan_edge) begin
			nv_ack_tog_74  <= ~nv_ack_tog_74;
		end

		if (bridge_rd && is_nvram_addr) begin
			nv_bridge_rd_data <= {nv_shadow_hi[bridge_addr[6:2]], nv_shadow_lo[bridge_addr[6:2]]};
		end
	end

	reg [2:0] nv_ld_sync_sys  = 3'd0;
	reg       nv_ld_hi_pend   = 1'b0;
	reg [4:0] nv_ld_addr_sys  = 5'd0;
	reg [15:0] nv_ld_hi_sys   = 16'hFFFF;

	reg [2:0] nv_ack_sync_sys = 3'd0;
	always @(posedge clk_sys) begin
		nv_ld_sync_sys  <= {nv_ld_sync_sys[1:0], nv_ld_tog_74};
		nv_ack_sync_sys <= {nv_ack_sync_sys[1:0], nv_ack_tog_74};
		nv_wr           <= 1'b0;

		if (nv_ld_sync_sys[2] ^ nv_ld_sync_sys[1]) begin
			nv_wr          <= 1'b1;
			nv_addr        <= {nv_ld_waddr_74, 1'b0};
			nv_data        <= nv_ld_wdata_74[15:0];
			nv_ld_addr_sys <= nv_ld_waddr_74;
			nv_ld_hi_sys   <= nv_ld_wdata_74[31:16];
			nv_ld_hi_pend  <= 1'b1;
		end else if (nv_ld_hi_pend) begin
			nv_wr          <= 1'b1;
			nv_addr        <= {nv_ld_addr_sys, 1'b1};
			nv_data        <= nv_ld_hi_sys;
			nv_ld_hi_pend  <= 1'b0;
		end

		// Mirror EEPROM back to clk_74a shadow whenever the game writes to it
		if (nv_wrote) begin
			if (!nv_scan_active) begin
				nv_scan_active <= 1'b1;
				nv_scan_idx    <= 6'd0;
				nv_sv_addr     <= 6'd0;
				nv_scan_wait   <= 1'b0;
				nv_rescan      <= 1'b0;
			end else begin
				nv_rescan <= 1'b1;
			end
		end else if (nv_scan_active) begin
			if (!nv_scan_wait) begin
				nv_sv_addr   <= nv_scan_idx;
				nv_scan_data <= nv_sv_data;
				nv_scan_tog  <= ~nv_scan_tog;
				nv_scan_wait <= 1'b1;
			end else if (nv_ack_sync_sys[2] ^ nv_ack_sync_sys[1]) begin
				nv_scan_wait <= 1'b0;
				if (nv_scan_idx == 6'd63) begin
					if (nv_rescan) begin
						nv_rescan   <= 1'b0;
						nv_scan_idx <= 6'd0;
						nv_sv_addr  <= 6'd0;
					end else begin
						nv_scan_active <= 1'b0;
						nv_scan_idx    <= 6'd0;
						nv_sv_addr     <= 6'd0;
					end
				end else begin
					nv_scan_idx <= nv_scan_idx + 6'd1;
					nv_sv_addr  <= nv_scan_idx + 6'd1;
				end
			end
		end
	end

	// -------------------------------------------------------------------------
	// 2. ROM Download CDC and Parser (clk_74a -> clk_sys)
	// -------------------------------------------------------------------------
	// Slot 1 writes hit bridge_addr < 0x0800_0000 (up to 128MB).
	// First 4 bridge words (16 bytes) are the header:
	//   Word 0 (addr 0x0):  Magic "TF3\x01"
	//   Word 1 (addr 0x4):  game_cfg[15:0] (low=idx1, high=idx2)
	//   Word 2 (addr 0x8):  rom_len[31:0]
	//   Word 3 (addr 0xC):  crc32[31:0]
	// Words from addr 0x10 onwards are payload.

	wire is_slot1 = (bridge_addr < 32'h0800_0000) && bridge_wr;
	wire is_header = is_slot1 && (bridge_addr < 32'h10);
	wire is_payload = is_slot1 && (bridge_addr >= 32'h10);

	reg [15:0] latched_cfg_74 = 16'd0;
	reg        header_seen_74 = 1'b0;

	always @(posedge clk_74a) begin
		if (is_header && (bridge_addr[3:0] == 4'h4)) begin
			latched_cfg_74 <= bridge_wr_data[15:0];
			header_seen_74 <= 1'b1;
		end
	end

	// Payload FIFO from clk_74a to clk_sys
	wire fifo_wr = is_payload;
	// The bridge word address travels with the data: the SDRAM write address
	// is taken from the bridge, never from a local counter, so a dropped word
	// leaves a hole instead of shifting everything loaded after it.
	wire [56:0] fifo_din = {bridge_addr[26:2], bridge_wr_data};
	wire [56:0] fifo_dout;
	wire fifo_empty;
	wire fifo_full;
	reg  fifo_rd = 1'b0;

	reg fifo_ovf_74 = 1'b0;
	always @(posedge clk_74a) begin
		if (is_header && (bridge_addr[3:0] == 4'h0)) fifo_ovf_74 <= 1'b0; // new load
		else if (fifo_wr && fifo_full)               fifo_ovf_74 <= 1'b1;
	end
	reg [1:0] ovf_sync = 2'd0;
	always @(posedge clk_sys) begin
		ovf_sync <= {ovf_sync[0], fifo_ovf_74};
		fifo_ovf <= ovf_sync[1];
	end

	dcfifo #(
		.intended_device_family("Cyclone V"),
		.lpm_numwords(1024),
		.lpm_showahead("OFF"),
		.lpm_type("dcfifo"),
		.lpm_width(57),
		.lpm_widthu(10),
		.overflow_checking("ON"),
		.underflow_checking("OFF"),
		.use_eab("ON")
	) rom_fifo (
		.data(fifo_din), .wrclk(clk_74a), .wrreq(fifo_wr),
		.rdclk(clk_ram), .rdreq(fifo_rd), .q(fifo_dout),
		.rdempty(fifo_empty), .wrfull(fifo_full),
		.aclr(1'b0), .eccstatus(), .rdfull(), .rdusedw(), .wrempty(), .wrusedw()
	);

	// Synchronize header arrival & dataslot completion to clk_ram
	reg [2:0] hdr_sync;
	reg [1:0] dsc_sync;
	always @(posedge clk_ram) begin
		hdr_sync <= {hdr_sync[1:0], header_seen_74};
		dsc_sync <= {dsc_sync[0], apf_dataslot_complete};
	end
	wire hdr_seen_ram     = hdr_sync[1];
	wire dsc_complete_ram = dsc_sync[1];

	// ioctl FSM on clk_ram (97.03 MHz, zero-CDC with SDRAM)
	localparam [3:0]
		S_IDLE        = 4'd0,
		S_CFG1        = 4'd1, // Emit index 1 (cfg low byte)
		S_CFG1_ACK    = 4'd2,
		S_CFG2        = 4'd3, // Emit index 2 (cfg high byte)
		S_CFG2_ACK    = 4'd4,
		S_LOAD_RD     = 4'd5, // Read FIFO
		S_LOAD_LAT    = 4'd6,
		S_LOAD_LO     = 4'd7, // Emit low 16-bit word
		S_LOAD_LO_INC = 4'd8,
		S_LOAD_HI     = 4'd9, // Emit high 16-bit word
		S_LOAD_HI_INC = 4'd10,
		S_RUN         = 4'd11,
		S_LOAD_WAIT   = 4'd12; // 1-cycle dcfifo registered output latency

	reg [3:0]  state = S_IDLE;
	reg [31:0] lat_word = 32'd0;
	reg [26:0] lat_addr = 27'd0;
	reg [15:0] latched_cfg_ram = 16'd0;
	reg [3:0]  dsc_wait = 4'd0;

	always @(posedge clk_ram or negedge pll_locked) begin
		if (!pll_locked) begin
			state          <= S_IDLE;
			ioctl_download <= 1'b0;
			ioctl_wr       <= 1'b0;
			ioctl_index    <= 8'd0;
			ioctl_addr     <= 27'd0;
			ioctl_dout     <= 16'd0;
			fifo_rd        <= 1'b0;
			boot_done      <= 1'b0;
		end else begin
			fifo_rd  <= 1'b0;
			ioctl_wr <= 1'b0;

			case (state)
				S_IDLE: begin
					if (hdr_seen_ram) begin
						latched_cfg_ram <= latched_cfg_74;
						ioctl_download  <= 1'b1;
						state           <= S_CFG1;
					end
				end

				S_CFG1: begin
					ioctl_index <= 8'd1;
					ioctl_addr  <= 27'd0;
					ioctl_dout  <= {8'd0, latched_cfg_ram[7:0]};
					ioctl_wr    <= 1'b1;
					state       <= S_CFG1_ACK;
				end

				S_CFG1_ACK: begin
					if (!ioctl_wait) state <= S_CFG2;
				end

				S_CFG2: begin
					ioctl_index <= 8'd2;
					ioctl_addr  <= 27'd0;
					ioctl_dout  <= {8'd0, latched_cfg_ram[15:8]};
					ioctl_wr    <= 1'b1;
					state       <= S_CFG2_ACK;
				end

				S_CFG2_ACK: begin
					if (!ioctl_wait) begin
						ioctl_index <= 8'd0;
						ioctl_addr  <= 27'd0;
						state       <= S_LOAD_RD;
					end
				end

				S_LOAD_RD: begin
					if (!fifo_empty) begin
						dsc_wait <= 4'd0;
						fifo_rd  <= 1'b1;
						state    <= S_LOAD_WAIT;
					end else if (dsc_complete_ram) begin
						if (&dsc_wait) state <= S_RUN;
						else dsc_wait <= dsc_wait + 4'd1;
					end
				end

				S_LOAD_WAIT: begin
					state <= S_LOAD_LAT;
				end

				S_LOAD_LAT: begin
					lat_word <= fifo_dout[31:0];
					lat_addr <= {fifo_dout[56:32], 2'b00} - 27'h10; // strip 16-byte header
					state    <= S_LOAD_LO;
				end

				S_LOAD_LO: begin
					if (!ioctl_wait) begin
						ioctl_addr <= lat_addr;
						ioctl_dout <= lat_word[15:0];
						ioctl_wr   <= 1'b1;
						state      <= S_LOAD_LO_INC;
					end
				end

				S_LOAD_LO_INC: begin
					state      <= S_LOAD_HI;
				end

				S_LOAD_HI: begin
					if (!ioctl_wait) begin
						ioctl_addr <= lat_addr + 27'd2;
						ioctl_dout <= lat_word[31:16];
						ioctl_wr   <= 1'b1;
						state      <= S_LOAD_HI_INC;
					end
				end

				S_LOAD_HI_INC: begin
					state      <= S_LOAD_RD;
				end

				S_RUN: begin
					ioctl_download <= 1'b0;
					boot_done      <= 1'b1;
				end
			endcase
		end
	end

	// -------------------------------------------------------------------------
	// 3. Controller mapping: APF pad_key -> MiSTer joystick_0
	// -------------------------------------------------------------------------
	// APF key layout:
	//   [0] dpad_up, [1] dpad_down, [2] dpad_left, [3] dpad_right
	//   [4] face_a, [5] face_b, [6] face_x, [7] face_y
	//   [8] trig_l1, [9] trig_r1, [10] trig_l2, [11] trig_r2
	//   [14] select, [15] start
	//
	// MiSTer joystick layout:
	//   [0] right, [1] left, [2] down, [3] up
	//   [4] Shot / Button 1
	//   [5] Bomb / Button 2
	//   [6] Button 3
	//   [7] Button 4
	//   [8] Button 5
	//   [9] Button 6
	//   [10] 1P Start
	//   [11] Coin
	//   [12] Service / Test
	//   [13] Pause
	// Frame-synchronized Turbo / Auto-Fire generator (~59.19 Hz vbl_rise)
	//   turbo_rate_sync: 0=Off, 1=10 Hz (3 on/3 off), 2=15 Hz (2 on/2 off), 3=30 Hz (1 on/1 off)
	reg [1:0] turbo_cnt4 = 2'd0;
	reg [2:0] turbo_cnt6 = 3'd0;
	wire turbo_any_held = (pad_key[7] & turbo_mask_sync[0]) |
	                      (pad_key[5] & turbo_mask_sync[1]) |
	                      (pad_key[4] & turbo_mask_sync[2]) |
	                      (pad_key[6] & turbo_mask_sync[3]);
	always @(posedge clk_sys) begin
		if (!turbo_any_held || turbo_rate_sync == 2'd0) begin
			turbo_cnt4 <= 2'd0;
			turbo_cnt6 <= 3'd0;
		end else if (vbl_rise) begin
			turbo_cnt4 <= turbo_cnt4 + 2'd1;
			turbo_cnt6 <= (turbo_cnt6 == 3'd5) ? 3'd0 : (turbo_cnt6 + 3'd1);
		end
	end

	wire turbo_pulse = (turbo_rate_sync == 2'd0) ? 1'b1 :
	                   (turbo_rate_sync == 2'd1) ? (turbo_cnt6 < 3'd3) :
	                   (turbo_rate_sync == 2'd2) ? (~turbo_cnt4[1]) :
	                                               (~turbo_cnt4[0]);

	always @(posedge clk_sys) begin
		joystick_0[0]  <= pad_key[3];  // Right
		joystick_0[1]  <= pad_key[2];  // Left
		joystick_0[2]  <= pad_key[1];  // Down
		joystick_0[3]  <= pad_key[0];  // Up
		joystick_0[4]  <= pad_key[7] & (turbo_mask_sync[0] ? turbo_pulse : 1'b1); // Button 1 (Y)
		joystick_0[5]  <= pad_key[5] & (turbo_mask_sync[1] ? turbo_pulse : 1'b1); // Button 2 (B)
		joystick_0[6]  <= pad_key[4] & (turbo_mask_sync[2] ? turbo_pulse : 1'b1); // Button 3 (A)
		joystick_0[7]  <= pad_key[6] & (turbo_mask_sync[3] ? turbo_pulse : 1'b1); // Button 4 (X)
		joystick_0[8]  <= pad_key[8];  // Button 5 (L)
		joystick_0[9]  <= pad_key[9];  // Button 6 (R)
		joystick_0[10] <= pad_key[15]; // Start
		joystick_0[11] <= pad_key[14]; // Select / Coin
		joystick_0[12] <= pad_key[10]; // L2 / Service (separate from test_sw to avoid SERVICE SWITCH ERROR)
		joystick_0[13] <= pad_key[15] & pad_key[14];  // Start+Select = Pause

		// Player 2: same layout as player 1, no turbo and no pause
		joystick_1[0]  <= pad_key2[3];  // Right
		joystick_1[1]  <= pad_key2[2];  // Left
		joystick_1[2]  <= pad_key2[1];  // Down
		joystick_1[3]  <= pad_key2[0];  // Up
		joystick_1[4]  <= pad_key2[7];  // Button 1 (Y)
		joystick_1[5]  <= pad_key2[5];  // Button 2 (B)
		joystick_1[6]  <= pad_key2[4];  // Button 3 (A)
		joystick_1[7]  <= pad_key2[6];  // Button 4 (X)
		joystick_1[8]  <= pad_key2[8];  // Button 5 (L)
		joystick_1[9]  <= pad_key2[9];  // Button 6 (R)
		joystick_1[10] <= pad_key2[15]; // Start
		joystick_1[11] <= pad_key2[14]; // Select / Coin
		joystick_1[12] <= pad_key2[10]; // L2 / Service
	end

endmodule
`default_nettype wire
