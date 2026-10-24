

module design_top_wrapper (
    input wire        I_sys_clk,

      
    output wire       O_cam_scl,
    inout  wire       IO_cam_sda,
    output wire       O_cam_24m,
    output wire       O_cam_rst,
      
    input wire [3:0]  I_button,

    output wire       O_buzzer,
    output wire       O_servo_pwm,
    output wire       O_servo_pwm_green,
    output wire       O_servo_pwm_blue,
    output wire       O_tmds_ch0_p,
    output wire       O_tmds_ch1_p,
    output wire       O_tmds_ch2_p,
    output wire       O_tmds_clk_p,

    inout wire        IO_rx_clk_pad_n, 
    inout wire        IO_rx_clk_pad_p, 
    inout wire[3:0]   IO_rx_data_pad_n,
    inout wire[3:0]   IO_rx_data_pad_p,

    output wire[12:0] ddr_addr,
    output wire[ 1:0] ddr_ba,
    output wire[ 0:0] ddr_cke,
    output wire[ 0:0] ddr_odt,
    output wire[ 0:0] ddr_cs_n,
    output wire       ddr_ras_n,
    output wire       ddr_cas_n,
    output wire       ddr_we_n,
    output wire[ 0:0] ddr_ck_p,
    output wire[ 0:0] ddr_ck_n,
    inout wire[1:0]   ddr_dm,
    inout wire[15:0]  ddr_dq,
    inout wire[1:0]   ddr_dqs_p,
    inout wire[1:0]   ddr_dqs_n   
);



    // Board has no reset switch on legacy R10. FPGA initial state holds PLL
    // reset until the external system clock has run for 65536 cycles.
    reg [15:0] power_count=16'd0;
    wire power_ready=&power_count;
    always @(posedge I_sys_clk) if(!power_ready) power_count<=power_count+1'b1;
    wire [2:0] S_mode_request,S_ae_state;
    wire [1:0] S_algorithm_request;
    wire S_invert_request,S_scharr_request,S_edge_binary_request;
    localparam integer HDMI_PIXEL_CLK_HZ = 52002000;
    localparam integer PROC_TIMER_HZ = 50000000;
    wire S_vision_alarm,S_ae_fg_valid,S_ae_target_valid,S_ae_roi_valid;
    wire S_cfg_error,S_ae_cfg_error,S_ae_fault;
    wire [35:0] S_ae_status;
    wire [43:0] S_wb_camera,S_wb_display;
    vision_snapshot_cdc #(.WIDTH(44)) u_wb_status(
      .I_src_clk(S_csi_rx_clk),.I_src_rst_n(S_rst_n),.I_data(S_wb_camera),
      .I_dst_clk(S_hdmi_pixel_clk),.I_dst_rst_n(S_hdmi_rst_n),.I_request(S_read_user),.O_data(S_wb_display));
    wire S_read_de,S_read_user,S_read_last,S_read_hsync,S_read_vsync;
    // video_out registers the read-enable and then its RGB output (two clocks).
    // Request remains the original VTC DE, while all data consumers use this token.
    assign S_vision_rd_req=S_hdmi_de;
    vision_delay #(.WIDTH(5),.CYCLES(2)) u_ddr_read_token(
      S_hdmi_pixel_clk,S_hdmi_rst_n,{S_hdmi_de,S_hdmi_user,S_hdmi_last,S_hdmi_hsync,S_hdmi_vsync},
      {S_read_de,S_read_user,S_read_last,S_read_hsync,S_read_vsync});
    vision_mode_ctrl #(.CLK_HZ(HDMI_PIXEL_CLK_HZ)) u_mode_ctrl(.I_clk(S_hdmi_pixel_clk),.I_rst_n(S_hdmi_rst_n),.I_key(I_button),
      .O_mode(S_mode_request),.O_threshold_algorithm(S_algorithm_request),
      .O_invert(S_invert_request),.O_scharr(S_scharr_request),.O_edge_binary(S_edge_binary_request));
    vision_buzzer #(.CLK_HZ(HDMI_PIXEL_CLK_HZ)) u_buzzer(.I_clk(S_hdmi_pixel_clk),.I_rst_n(S_hdmi_rst_n),.I_alarm(S_vision_alarm),.O_buzzer(O_buzzer));
    vision_snapshot_cdc u_ae_status(.I_src_clk(S_24m_clk),.I_src_rst_n(S_rst_n),
      .I_data({(S_ae_fault|S_cfg_error),S_ae_state,S_ae,S_ag}),
      .I_dst_clk(S_hdmi_pixel_clk),.I_dst_rst_n(S_hdmi_rst_n),.I_request(S_read_user),.O_data(S_ae_status));
    reg capture_toggle,capture_fs_old;
    (* async_reg="true" *) reg [2:0] capture_sync;
    always @(posedge S_csi_rx_clk or negedge S_rst_n)
      if(!S_rst_n) begin capture_toggle<=0;capture_fs_old<=0;end
      else begin
        capture_fs_old<=S_csi_frame_start;
        if(S_csi_frame_start&&!capture_fs_old) capture_toggle<=~capture_toggle;
      end
    always @(posedge S_24m_clk or negedge S_rst_n)
      if(!S_rst_n) capture_sync<=0;else capture_sync<={capture_sync[1:0],capture_toggle};

    // PROC begins at CSI frame-start and ends at vision result publication.
    // Gray coding permits a coherent sample of the system timer in HDMI clock.
    reg [31:0] S_proc_ticks;
    wire [31:0] S_proc_ticks_next = S_proc_ticks + 32'd1;
    // Register the source Gray bus: a combinational binary-to-Gray encoder
    // can glitch when several binary counter bits change on the same edge.
    reg [31:0] S_proc_ticks_gray;
    (* async_reg="true" *) reg [2:0] S_proc_capture_sync;
    (* async_reg="true" *) reg [31:0] S_proc_ticks_gray_meta,S_proc_ticks_gray_hdmi;
    (* async_reg="true" *) reg [31:0] S_proc_stamp_csi_meta,S_proc_stamp_csi;
    reg [31:0] S_proc_capture_stamp;
    wire [31:0] S_proc_ticks_hdmi;
    function [31:0] gray_to_bin;
        input [31:0] value;
        integer gray_bit;
        begin
            gray_to_bin[31]=value[31];
            for(gray_bit=30;gray_bit>=0;gray_bit=gray_bit-1)
                gray_to_bin[gray_bit]=gray_to_bin[gray_bit+1]^value[gray_bit];
        end
    endfunction
    always @(posedge I_sys_clk or negedge S_rst_n) begin
        if(!S_rst_n) begin
            S_proc_ticks<=32'd0; S_proc_ticks_gray<=32'd0;
            S_proc_capture_sync<=3'd0; S_proc_capture_stamp<=32'd0;
        end else begin
            S_proc_ticks<=S_proc_ticks_next;
            S_proc_ticks_gray<=S_proc_ticks_next ^ (S_proc_ticks_next >> 1);
            S_proc_capture_sync<={S_proc_capture_sync[1:0],capture_toggle};
            if(S_proc_capture_sync[2]^S_proc_capture_sync[1]) S_proc_capture_stamp<=S_proc_ticks;
        end
    end
    always @(posedge S_csi_rx_clk or negedge S_rst_n)
        if(!S_rst_n) begin S_proc_stamp_csi_meta<=0;S_proc_stamp_csi<=0;end
        else begin S_proc_stamp_csi_meta<=S_proc_capture_stamp;S_proc_stamp_csi<=S_proc_stamp_csi_meta;end
    always @(posedge S_hdmi_pixel_clk or negedge S_hdmi_rst_n)
        if(!S_hdmi_rst_n) begin S_proc_ticks_gray_meta<=0;S_proc_ticks_gray_hdmi<=0;end
        else begin S_proc_ticks_gray_meta<=S_proc_ticks_gray;S_proc_ticks_gray_hdmi<=S_proc_ticks_gray_meta;end
    assign S_proc_ticks_hdmi=gray_to_bin(S_proc_ticks_gray_hdmi);

    wire        	S_100m_clk;
    wire        	S_24m_clk;
    wire        	S_aux_50m_clk;
	wire        	S_10m_clk;
		
	wire        	S_pll_lock;
    wire        	S_rst_n;
	
	wire [15:0] 	S_ae;
    wire [15:0] 	S_ag;
    wire 			S_cam_cfg_done;
    wire 			S_ae_cfg_done;
    wire 			S_ae_req; 
	
	wire        	S_csi_rx_clk;  
    wire        	S_hs_rx_valid;  
    wire[15:0]  	S_hs_rx_data;   
	wire[1:0]   	S_lane_error;
	
	wire        	S_csi_frame_start;       
	wire        	S_csi_frame_end;         
	wire        	S_csi_valid;             
	wire[31:0]  	S_csi_data;  
		
	wire        	S_raw10_frame_start; 
	wire        	S_raw10_frame_end;   
	wire        	S_raw10_valid;       
	wire [39:0] 	S_raw10_data;
		
	wire 			S_axis_tlast;  
	wire 			S_axis_tuser;  
	wire [39:0]		S_axis_tdata;  
	wire 			S_axis_tvalid; 
	
	wire [39:0]		S_raw_tdata ;
	wire			S_raw_tlast ;
	wire 			S_raw_tvalid;
	wire 			S_raw_tuser ;
	
	wire			S_ISP_O_tready;
	wire [127:0]	S_ISP_O_tdata ;
	wire 			S_ISP_O_tlast ;
	wire 			S_ISP_O_tuser ;
	wire 			S_ISP_O_tvalid; 
	

    wire        S_ddr_clk;
    wire        S_hdmi_pixel_clk;
    wire        S_hdmi_serial_clk;
    wire        S_hdmi_rst_n;
    wire        S_video_out_rst_n;


    wire        S_vi_128b_frame_start;
    wire        S_vi_128b_valid;      
    wire[127:0] S_vi_128b_data;    
    
    wire        S_video_out_rd_busy;
    wire        S_video_in_wr_busy; 
    wire[1:0]   S_video_out_rp;
    wire[127:0] S_frame_stamps;
    wire[31:0]  S_video_frame_stamp;

    wire        S_ddr_user_wr_en;       
    wire        S_ddr_user_rd_en;       
    wire[24:0]  S_ddr_user_addr;        
    wire[127:0] S_ddr_user_wr_data;     
    wire        S_ddr_user_ready;       
    wire        S_ddr_user_rd_valid;    
    wire[127:0] S_ddr_user_rd_data;     

    wire        S_vi_ddr_wr_en;   
    wire[24:0]  S_vi_ddr_wr_addr; 
    wire[127:0] S_vi_ddr_wr_data;
    wire        S_vi_ddr_wr_ready;

    wire        S_vo_ddr_rd_en;   
    wire[24:0]  S_vo_ddr_rd_addr; 
    wire        S_vo_ddr_rd_ready;
    wire        S_vo_dbg_fifo_rst;
    wire        S_vo_dbg_ddr_rd_valid;
    wire        S_vo_dbg_fifo_rd_en;
    wire        S_vo_dbg_fifo_empty;

    wire        S_init_calib_complete; 
    wire[24:0]  S_mc_app_addr;          
    wire[2:0]   S_mc_app_cmd;           
    wire        S_mc_app_en;            
    wire[127:0] S_mc_app_wdf_data;      
    wire        S_mc_app_wdf_end;       
    wire[15:0]  S_mc_app_wdf_mask;      
    wire        S_mc_app_wdf_wren;      
    wire[127:0] S_mc_app_rd_data;       
    wire        S_mc_app_rd_data_end;   
    wire        S_mc_app_rd_data_valid; 
    wire        S_mc_app_rdy;           
    wire        S_mc_app_wdf_rdy;       
    wire        S_mc_dbg_fifo_afull;
    wire        S_mc_dbg_app_rdy;
    wire        S_mc_dbg_wdf_rdy;
    wire        S_mc_dbg_cmd_pop;

    wire        S_hdmi_vsync;
    wire        S_hdmi_hsync;
    wire        S_hdmi_de;
    wire        S_hdmi_user;
    wire        S_hdmi_last;
    wire        S_video_out_vsync;
    wire        S_hdmi_window_rd_en;
    wire        S_hdmi_out_vsync;
    wire        S_hdmi_out_hsync;
    wire        S_hdmi_out_de;
    wire[23:0]  S_hdmi_out_data;

    wire[23:0]  S_video_rd_data;
    wire        S_vision_rd_req;
    wire        S_vision_de;
    wire        S_vision_fs;
    wire        S_vision_last;
    wire        S_vision_fe;
    wire        S_vision_hsync;
    wire        S_vision_vsync;
    wire[23:0]  S_vision_rgb;
    wire[31:0]  S_vision_area;
    wire        S_vision_present;
    wire[31:0]  S_vision_count;
    wire[31:0]  S_vision_red_count;
    wire[31:0]  S_vision_green_count;
    wire[31:0]  S_vision_blue_count;
    wire[19:0]  S_servo_red_pulse_cycles;
    wire[19:0]  S_servo_green_pulse_cycles;
    wire[19:0]  S_servo_blue_pulse_cycles;
    wire        S_servo_red_sorting;
    wire        S_servo_green_sorting;
    wire        S_servo_blue_sorting;
    wire[1:0]   S_servo_red_state;
    wire[1:0]   S_servo_green_state;
    wire[1:0]   S_servo_blue_state;
    wire[31:0]  S_servo_red_sort_count;
    wire[31:0]  S_servo_green_sort_count;
    wire[31:0]  S_servo_blue_sort_count;
    reg         S_dbg_raw_seen;
    reg         S_dbg_isp_seen;
    reg         S_dbg_ddr_wr_seen;
    reg         S_dbg_ddr_rd_seen;
    reg         S_dbg_cam_cfg_seen;
    reg         S_dbg_hs_seen;
    reg         S_dbg_csi_seen;
    reg         S_dbg_raw10_seen;
    reg         S_dbg_isp_fs_seen;
    reg         S_dbg_isp_valid_seen;
    reg         S_dbg_ddr_req_seen;
    reg         S_dbg_ddr_ready_seen;
    reg [1:0]   S_dbg_raw_seen_sync;
    reg [1:0]   S_dbg_isp_seen_sync;
    reg [1:0]   S_dbg_ddr_wr_seen_sync;
    reg [1:0]   S_dbg_ddr_rd_seen_sync;
    reg [1:0]   S_dbg_cam_cfg_seen_sync;
    reg [1:0]   S_dbg_hs_seen_sync;
    reg [1:0]   S_dbg_csi_seen_sync;
    reg [1:0]   S_dbg_raw10_seen_sync;
    reg [1:0]   S_dbg_isp_fs_seen_sync;
    reg [1:0]   S_dbg_isp_valid_seen_sync;
    reg [1:0]   S_dbg_ddr_req_seen_sync;
    reg [1:0]   S_dbg_ddr_ready_seen_sync;
    reg         S_dbg_video_nonzero_seen;
    reg         S_dbg_rd_req_seen;
    reg         S_dbg_rd_valid_seen;
    reg         S_dbg_rd_nonzero_seen;
    reg [1:0]   S_dbg_rd_req_seen_sync;
    reg [1:0]   S_dbg_rd_valid_seen_sync;
    reg [1:0]   S_dbg_rd_nonzero_seen_sync;
    reg         S_dbg_mc_init_seen;
    reg         S_dbg_mc_app_rdy_seen;
    reg         S_dbg_mc_wdf_rdy_seen;
    reg         S_dbg_mc_cmd_pop_seen;
    reg [1:0]   S_dbg_mc_init_seen_sync;
    reg [1:0]   S_dbg_mc_app_rdy_seen_sync;
    reg [1:0]   S_dbg_mc_wdf_rdy_seen_sync;
    reg [1:0]   S_dbg_mc_cmd_pop_seen_sync;
    wire[3:0]   S_hdmi_debug_status;
    wire        S_lane_error_any;



    assign S_video_out_vsync = ~S_hdmi_vsync;
	
	
    assign S_rst_n 		= S_pll_lock;
    assign S_hdmi_rst_n = S_pll_lock;

    always @(posedge S_csi_rx_clk or negedge S_rst_n) begin
        if(!S_rst_n)
            S_dbg_raw_seen <= 1'b0;
        else if(S_raw10_frame_start | S_axis_tvalid)
            S_dbg_raw_seen <= 1'b1;
    end

    always @(posedge S_csi_rx_clk or negedge S_rst_n) begin
        if(!S_rst_n)
            S_dbg_isp_seen <= 1'b0;
        else if(S_ISP_O_tuser | S_ISP_O_tvalid)
            S_dbg_isp_seen <= 1'b1;
    end

    always @(posedge S_ddr_clk or negedge S_rst_n) begin
        if(!S_rst_n)
            S_dbg_ddr_wr_seen <= 1'b0;
        else if(S_vi_ddr_wr_en)
            S_dbg_ddr_wr_seen <= 1'b1;
    end

    always @(posedge S_ddr_clk or negedge S_rst_n) begin
        if(!S_rst_n)
            S_dbg_ddr_rd_seen <= 1'b0;
        else if(S_ddr_user_rd_valid)
            S_dbg_ddr_rd_seen <= 1'b1;
    end

    always @(posedge S_24m_clk or negedge S_rst_n) begin
        if(!S_rst_n)
            S_dbg_cam_cfg_seen <= 1'b0;
        else if(S_cam_cfg_done)
            S_dbg_cam_cfg_seen <= 1'b1;
    end

    always @(posedge S_csi_rx_clk or negedge S_rst_n) begin
        if(!S_rst_n)
            S_dbg_hs_seen <= 1'b0;
        else if(S_hs_rx_valid)
            S_dbg_hs_seen <= 1'b1;
    end

    always @(posedge S_csi_rx_clk or negedge S_rst_n) begin
        if(!S_rst_n)
            S_dbg_csi_seen <= 1'b0;
        else if(S_csi_frame_start | S_csi_valid)
            S_dbg_csi_seen <= 1'b1;
    end

    always @(posedge S_csi_rx_clk or negedge S_rst_n) begin
        if(!S_rst_n)
            S_dbg_raw10_seen <= 1'b0;
        else if(S_raw10_frame_start | S_raw10_valid)
            S_dbg_raw10_seen <= 1'b1;
    end

    always @(posedge S_csi_rx_clk or negedge S_rst_n) begin
        if(!S_rst_n)
            S_dbg_isp_fs_seen <= 1'b0;
        else if(S_ISP_O_tuser)
            S_dbg_isp_fs_seen <= 1'b1;
    end

    always @(posedge S_csi_rx_clk or negedge S_rst_n) begin
        if(!S_rst_n)
            S_dbg_isp_valid_seen <= 1'b0;
        else if(S_ISP_O_tvalid)
            S_dbg_isp_valid_seen <= 1'b1;
    end

    always @(posedge S_ddr_clk or negedge S_rst_n) begin
        if(!S_rst_n)
            S_dbg_ddr_req_seen <= 1'b0;
        else if(S_vi_ddr_wr_en)
            S_dbg_ddr_req_seen <= 1'b1;
    end

    always @(posedge S_ddr_clk or negedge S_rst_n) begin
        if(!S_rst_n)
            S_dbg_ddr_ready_seen <= 1'b0;
        else if(S_ddr_user_ready)
            S_dbg_ddr_ready_seen <= 1'b1;
    end

    always @(posedge S_ddr_clk or negedge S_video_out_rst_n) begin
        if(!S_video_out_rst_n)
            S_dbg_rd_req_seen <= 1'b0;
        else if(S_video_out_vsync)
            S_dbg_rd_req_seen <= 1'b0;
        else if(S_vo_ddr_rd_en)
            S_dbg_rd_req_seen <= 1'b1;
    end

    always @(posedge S_ddr_clk or negedge S_video_out_rst_n) begin
        if(!S_video_out_rst_n)
            S_dbg_rd_valid_seen <= 1'b0;
        else if(S_video_out_vsync)
            S_dbg_rd_valid_seen <= 1'b0;
        else if(S_ddr_user_rd_valid)
            S_dbg_rd_valid_seen <= 1'b1;
    end

    always @(posedge S_hdmi_pixel_clk or negedge S_video_out_rst_n) begin
        if(!S_video_out_rst_n)
            S_dbg_rd_nonzero_seen <= 1'b0;
        else if(S_video_out_vsync)
            S_dbg_rd_nonzero_seen <= 1'b0;
        else if(S_hdmi_window_rd_en && (S_video_rd_data != 24'd0))
            S_dbg_rd_nonzero_seen <= 1'b1;
    end

    always @(posedge S_ddr_clk or negedge S_rst_n) begin
        if(!S_rst_n)
            S_dbg_mc_init_seen <= 1'b0;
        else if(S_init_calib_complete)
            S_dbg_mc_init_seen <= 1'b1;
    end

    always @(posedge S_ddr_clk or negedge S_rst_n) begin
        if(!S_rst_n)
            S_dbg_mc_app_rdy_seen <= 1'b0;
        else if(S_mc_dbg_app_rdy)
            S_dbg_mc_app_rdy_seen <= 1'b1;
    end

    always @(posedge S_ddr_clk or negedge S_rst_n) begin
        if(!S_rst_n)
            S_dbg_mc_wdf_rdy_seen <= 1'b0;
        else if(S_mc_dbg_wdf_rdy)
            S_dbg_mc_wdf_rdy_seen <= 1'b1;
    end

    always @(posedge S_ddr_clk or negedge S_rst_n) begin
        if(!S_rst_n)
            S_dbg_mc_cmd_pop_seen <= 1'b0;
        else if(S_mc_dbg_cmd_pop)
            S_dbg_mc_cmd_pop_seen <= 1'b1;
    end

    always @(posedge S_hdmi_pixel_clk or negedge S_hdmi_rst_n) begin
        if(!S_hdmi_rst_n) begin
            S_dbg_cam_cfg_seen_sync <= 2'b00;
            S_dbg_hs_seen_sync      <= 2'b00;
            S_dbg_csi_seen_sync     <= 2'b00;
            S_dbg_raw10_seen_sync   <= 2'b00;
            S_dbg_raw_seen_sync    <= 2'b00;
            S_dbg_isp_seen_sync    <= 2'b00;
            S_dbg_ddr_wr_seen_sync <= 2'b00;
            S_dbg_ddr_rd_seen_sync <= 2'b00;
            S_dbg_isp_fs_seen_sync  <= 2'b00;
            S_dbg_isp_valid_seen_sync <= 2'b00;
            S_dbg_ddr_req_seen_sync <= 2'b00;
            S_dbg_ddr_ready_seen_sync <= 2'b00;
            S_dbg_video_nonzero_seen <= 1'b0;
            S_dbg_rd_req_seen_sync <= 2'b00;
            S_dbg_rd_valid_seen_sync <= 2'b00;
            S_dbg_rd_nonzero_seen_sync <= 2'b00;
            S_dbg_mc_init_seen_sync <= 2'b00;
            S_dbg_mc_app_rdy_seen_sync <= 2'b00;
            S_dbg_mc_wdf_rdy_seen_sync <= 2'b00;
            S_dbg_mc_cmd_pop_seen_sync <= 2'b00;
        end
        else begin
            S_dbg_cam_cfg_seen_sync <= {S_dbg_cam_cfg_seen_sync[0], S_dbg_cam_cfg_seen};
            S_dbg_hs_seen_sync      <= {S_dbg_hs_seen_sync[0],      S_dbg_hs_seen};
            S_dbg_csi_seen_sync     <= {S_dbg_csi_seen_sync[0],     S_dbg_csi_seen};
            S_dbg_raw10_seen_sync   <= {S_dbg_raw10_seen_sync[0],   S_dbg_raw10_seen};
            S_dbg_raw_seen_sync    <= {S_dbg_raw_seen_sync[0],    S_dbg_raw_seen};
            S_dbg_isp_seen_sync    <= {S_dbg_isp_seen_sync[0],    S_dbg_isp_seen};
            S_dbg_ddr_wr_seen_sync <= {S_dbg_ddr_wr_seen_sync[0], S_dbg_ddr_wr_seen};
            S_dbg_ddr_rd_seen_sync <= {S_dbg_ddr_rd_seen_sync[0], S_dbg_ddr_rd_seen};
            S_dbg_isp_fs_seen_sync  <= {S_dbg_isp_fs_seen_sync[0],  S_dbg_isp_fs_seen};
            S_dbg_isp_valid_seen_sync <= {S_dbg_isp_valid_seen_sync[0], S_dbg_isp_valid_seen};
            S_dbg_ddr_req_seen_sync <= {S_dbg_ddr_req_seen_sync[0], S_dbg_ddr_req_seen};
            S_dbg_ddr_ready_seen_sync <= {S_dbg_ddr_ready_seen_sync[0], S_dbg_ddr_ready_seen};
            S_dbg_rd_req_seen_sync <= {S_dbg_rd_req_seen_sync[0], S_dbg_rd_req_seen};
            S_dbg_rd_valid_seen_sync <= {S_dbg_rd_valid_seen_sync[0], S_dbg_rd_valid_seen};
            S_dbg_rd_nonzero_seen_sync <= {S_dbg_rd_nonzero_seen_sync[0], S_dbg_rd_nonzero_seen};
            S_dbg_mc_init_seen_sync <= {S_dbg_mc_init_seen_sync[0], S_dbg_mc_init_seen};
            S_dbg_mc_app_rdy_seen_sync <= {S_dbg_mc_app_rdy_seen_sync[0], S_dbg_mc_app_rdy_seen};
            S_dbg_mc_wdf_rdy_seen_sync <= {S_dbg_mc_wdf_rdy_seen_sync[0], S_dbg_mc_wdf_rdy_seen};
            S_dbg_mc_cmd_pop_seen_sync <= {S_dbg_mc_cmd_pop_seen_sync[0], S_dbg_mc_cmd_pop_seen};
            if(S_hdmi_window_rd_en && (S_video_rd_data != 24'd0))
                S_dbg_video_nonzero_seen <= 1'b1;
        end
    end

    assign S_lane_error_any = |S_lane_error;

    assign S_vo_dbg_fifo_rst = 1'b0;
    assign S_vo_dbg_ddr_rd_valid = 1'b0;
    assign S_vo_dbg_fifo_rd_en = 1'b0;
    assign S_vo_dbg_fifo_empty = 1'b0;
    assign S_mc_dbg_fifo_afull = 1'b0;
    assign S_mc_dbg_app_rdy = 1'b0;
    assign S_mc_dbg_wdf_rdy = 1'b0;
    assign S_mc_dbg_cmd_pop = 1'b0;

    assign S_hdmi_debug_status = {
        (|S_ddr_user_rd_data),
        S_ddr_user_rd_valid,
        S_vo_ddr_rd_en,
        S_vi_ddr_wr_en
    };
	
	assign O_cam_rst 	= 1'b1;
    assign O_cam_24m 	= S_24m_clk;
	
	
	
	
    PLL u_PLL(
        .refclk      ( I_sys_clk         ),
        .reset    	 ( ~power_ready      ),
        
        .clk0_out    ( S_100m_clk        ),
        .clk1_out    ( S_24m_clk         ),

        .clk4_out    ( S_hdmi_pixel_clk  ),
        .clk5_out    ( S_hdmi_serial_clk ),

        .lock        ( S_pll_lock        )

    );


	

  
    // STA derives 24.074 MHz; use an upper clock bound so 100 ms is a minimum.
    vision_auto_exposure_top #(.CTRL_CLK_HZ(24100000)) u_auto_exposure(
      .I_video_clk(S_hdmi_pixel_clk),.I_video_rst_n(S_hdmi_rst_n),
      .I_rgb(S_video_rd_data),.I_pixel_valid(S_read_de),.I_frame_start(S_read_user),
      .I_roi_valid(S_ae_roi_valid),.I_fg_valid(S_ae_fg_valid),.I_target_valid(S_ae_target_valid),
      .I_ctrl_clk(S_24m_clk),.I_ctrl_rst_n(S_rst_n),.I_capture_sof(capture_sync[2]^capture_sync[1]),
      .I_cam_cfg_done(S_cam_cfg_done),.I_ae_cfg_done(S_ae_cfg_done),.I_ae_cfg_error(S_ae_cfg_error),
      .O_ae_req(S_ae_req),.O_ae(S_ae),.O_ag(S_ag),.O_ae_state(S_ae_state),.O_fault(S_ae_fault));

    uicfgcs500 #(
      .CLK_DIV(241), .CTRL_CLK_HZ(24100000) // ~98.7 kHz at actual PLL frequency
  ) u_uicfgcs500 (
      .I_clk(S_24m_clk),  //系统时钟输入
      .I_rst_n(S_rst_n),  //系统复位输入
      .I_ae_req(S_ae_req),
      .I_ae(S_ae),
      .I_ag(S_ag),
      .O_cam_scl(O_cam_scl),  //I2C总线，SCL时钟
      .IO_cam_sda(IO_cam_sda),  //I2C总线，SDA数据
      .O_cfg_done(S_cam_cfg_done),  //摄像头寄存器初始化完成
      .O_cfg_error(S_cfg_error),.O_ae_cfg_error(S_ae_cfg_error),.O_ae_busy(),
      .O_ae_cfg_done(S_ae_cfg_done)  //AE配置完成
  );
	
    mipi_dphy_rx_ph1p_mipiio_wrapper#(
        .DPHY_RX_LOCATION      ( "DPHY0" ),
        .HS_EQUALIZER          ( "0dB"   ),//"0dB","1.5dB","3dB","4.5dB","6dB","7.5dB","9dB","10.5dB"
        .HS_VGA_GAIN           ( "8dB" ),//"-3dB","-1.5dB","0dB","1.5dB","3dB","4.5dB","6dB","7.5dB"
        .LANE_NUM              ( 2       ),
        .BYTE_NUM              ( 1       )
    )u_mipi_dphy_rx_ph1p_mipiio_wrapper(
        .I_lp_clk              ( S_100m_clk       ),
        .I_rst                 ( ~S_rst_n         ),

        .I_clk_lane_in_delay   ( 6'd0             ),
        .I_data_lane0_in_delay ( 6'd0             ),
        .I_data_lane1_in_delay ( 6'd0             ),
        .I_data_lane2_in_delay ( 6'd0             ),
        .I_data_lane3_in_delay ( 6'd0             ),

        .I_lane_invert         ( 4'b0000          ),
     
        .O_hs_rx_clk           ( S_csi_rx_clk     ),
        .O_hs_rx_valid         ( S_hs_rx_valid    ),
        .O_hs_rx_data          ( S_hs_rx_data     ),
      
        .O_lp_rx_lane0_p       (  ),
        .O_lp_rx_lane0_n       (  ),
      
        .I_lp_tx_en            ( 1'b0             ),
        .I_lp_tx_lane0_p       ( 1'b1             ),
        .I_lp_tx_lane0_n       ( 1'b1             ),
      
        .O_lane_match_error    (                  ),
        .O_lane_error          ( S_lane_error     ),
      
        .IO_rx_clk_pad_n       ( IO_rx_clk_pad_n  ),
        .IO_rx_clk_pad_p       ( IO_rx_clk_pad_p  ),
        .IO_rx_data_pad_n      ( IO_rx_data_pad_n ),
        .IO_rx_data_pad_p      ( IO_rx_data_pad_p )
    );
	
	
 //  cwc cwc_inst
 //(
 //    .probe0(S_hs_rx_valid),
 //    .probe1(S_hs_rx_data),
 //    .probe2(S_lane_error),
 //    .clk(S_csi_rx_clk)
 //);

 //csi 解码为RAW数据
csi_unpacket_2lane u_csi_unpacket(
.I_clk                 ( S_csi_rx_clk       ),
.I_rst_n               ( S_rst_n        	),
.I_hs_valid            ( S_hs_rx_valid     ),
.I_hs_data             ( S_hs_rx_data      ),

.O_csi_frame_start     ( S_csi_frame_start ),
.O_csi_frame_end       ( S_csi_frame_end   ),
.O_csi_valid           ( S_csi_valid       ),
.O_csi_data            ( S_csi_data        )
);


//解码为RAW8
raw10_unpacket_2lane u_raw10_unpacket (
.I_clk  (S_csi_rx_clk),
.I_rst_n(S_rst_n),

.I_csi_frame_start(S_csi_frame_start),
.I_csi_frame_end  (S_csi_frame_end),
.I_csi_valid      (S_csi_valid),
.I_csi_data       (S_csi_data),

.O_raw10_frame_start(S_raw10_frame_start),
.O_raw10_frame_end  (S_raw10_frame_end),
.O_raw10_valid      (S_raw10_valid),
.O_raw10_data       (S_raw10_data)
  );


//将数据转为stream流
uial2axis #(
.IMG_WIDTH(1024),
.IMG_HEIGHT(600),
.INPUT_DATA_WIDTH(40)
) 
u_uial2axis (
.I_native_clk(S_csi_rx_clk),
.I_rst_n     (S_rst_n),
.I_data      (S_raw10_data       ),
.I_data_valid(S_raw10_valid      ),
.I_data_start(S_raw10_frame_start),
.I_data_end  (S_raw10_frame_end  ),
.axis_tvalid (S_axis_tvalid),
.axis_tdata  (S_axis_tdata ),
.axis_tuser  (S_axis_tuser ),
.axis_tlast  (S_axis_tlast )
);
	

image_correction #(
    .DATA_WIDTH(40)
)
u_image_correction (
    .I_clk   		(S_csi_rx_clk),
    .I_rst_n 		(S_rst_n),
					
    .I_raw_data 	(S_axis_tdata),
    .I_raw_frame_end 	(S_axis_tlast),
    .I_raw_valid	(S_axis_tvalid),
    .I_raw_frame_start 	(S_axis_tuser),
					
    .O_raw_tdata 	(S_raw_tdata ),
    .O_raw_tlast 	(S_raw_tlast ),
    .O_raw_tvalid	(S_raw_tvalid),
    .O_raw_tuser 	(S_raw_tuser )
);


//cwc1 cwc1_Inst
//  (
//      .probe0(S_axis_tuser),
//      .probe1(S_axis_tvalid),
//      .probe2(S_axis_tlast),
//      .probe3(S_axis_tdata),
//      .probe4(S_ISP_O_tuser),
//      .probe5(S_ISP_O_tvalid),
//      .probe6(S_ISP_O_tlast),
//      .probe7(S_ISP_O_tdata),
//      .probe8 (S_raw_tdata ),
//      .probe9 (S_raw_tlast ),
//      .probe10(S_raw_tvalid),
//      .probe11(S_raw_tuser ),
//      .clk(S_csi_rx_clk)
//  );


//ISP算法顶层模块
isp_top u_isp_top (
.O_wb(S_wb_camera),
.axi4s_video_aclk(S_csi_rx_clk),
.I_rst_n         (S_rst_n),
.I_tlast         (S_raw_tlast	),
.I_tuser         (S_raw_tuser	),
.I_tdata         (S_raw_tdata	),
.I_tvalid        (S_raw_tvalid	),
.I_tdest         (),
.O_tready        (S_ISP_O_tready),
.O_tdata         (S_ISP_O_tdata ),
.O_tlast         (S_ISP_O_tlast ),
.O_tuser         (S_ISP_O_tuser ),
.O_tvalid        (S_ISP_O_tvalid),
.I_tready        ()
  );


    video_in u_video_in(
        .I_rst_n              (  S_rst_n             ),

        .I_camera_clk         ( S_csi_rx_clk          ),
        .I_camera_frame_start ( S_ISP_O_tuser  ),
        .I_camera_valid       ( S_ISP_O_tvalid ),
        .I_camera_data        ( S_ISP_O_tdata  ),
        .I_camera_frame_stamp ( S_proc_stamp_csi ),
        .I_mipi_rx_error      ( 1'b0			      ),

        .I_ddr_clk            ( S_ddr_clk             ),
		.I_display_pause      ( 1'b0                  ),
        .I_video_out_rd_busy  ( S_video_out_rd_busy   ),
        .O_video_in_wr_busy   ( S_video_in_wr_busy    ),
        .O_video_out_rp       ( S_video_out_rp        ),
        .O_frame_stamps       ( S_frame_stamps        ),

        .O_ddr_user_wr_en     ( S_vi_ddr_wr_en        ),
        .O_ddr_user_addr      ( S_vi_ddr_wr_addr      ),
        .O_ddr_user_wr_data   ( S_vi_ddr_wr_data      ),
        .I_ddr_user_ready     ( S_ddr_user_ready      )
    );



    assign S_ddr_user_wr_en    = S_vi_ddr_wr_en;

    assign S_ddr_user_rd_en    = S_vo_ddr_rd_en;

    assign S_ddr_user_addr     = S_vi_ddr_wr_en ? S_vi_ddr_wr_addr :
                                 S_vo_ddr_rd_en ? S_vo_ddr_rd_addr : 'd0;

    assign S_ddr_user_wr_data  = S_vi_ddr_wr_data;


    assign S_video_out_rst_n = S_hdmi_rst_n;

    video_out u_video_out(
        .I_rst_n             ( S_video_out_rst_n    ),
        .I_ddr_clk           ( S_ddr_clk            ),
 
        .O_video_out_rd_busy ( S_video_out_rd_busy  ),
        .I_video_in_wr_busy  ( S_video_in_wr_busy   ),
        .I_video_out_rp      ( S_video_out_rp       ),
        .I_frame_stamps      ( S_frame_stamps       ),
        .O_frame_stamp       ( S_video_frame_stamp  ),
 
        .O_ddr_user_rd_en    ( S_vo_ddr_rd_en       ),
        .O_ddr_user_addr     ( S_vo_ddr_rd_addr     ),
        .I_ddr_user_ready    ( S_ddr_user_ready     ),
        .I_ddr_user_rd_valid ( S_ddr_user_rd_valid  ),
        .I_ddr_user_rd_data  ( S_ddr_user_rd_data   ),

        .I_dsi_clk           ( S_hdmi_pixel_clk     ),
        .I_video_vsync       ( S_video_out_vsync    ),
        .I_video_rd_en       ( S_hdmi_window_rd_en  ),
        .O_vdieo_data        ( S_video_rd_data      )
    );

    // The vision chain runs after DDR readback in the HDMI pixel clock domain.
    // This keeps the camera/CSI and DDR write domains unchanged.
    vision_hdmi_adapter #(
        .IMG_W(1024), .IMG_H(600), .COORD_W(11), .H_TOTAL(1344),
        .PIXEL_CLK_HZ(HDMI_PIXEL_CLK_HZ), .COLOR_ONLY(0)
    ) u_vision_hdmi_adapter (
        .I_clk          ( S_hdmi_pixel_clk ),
        .I_rst_n        ( S_hdmi_rst_n ),
        .I_de           ( S_read_de ),
        .I_frame_start  ( S_read_user ),
        .I_line_end     ( S_read_last ),
        .I_frame_end    ( 1'b0 ),
        .I_hsync        ( S_read_hsync ),
        .I_vsync        ( S_read_vsync ),
        .I_rgb          ( S_video_rd_data ),
        .I_mode(S_mode_request),.I_algorithm(S_algorithm_request),
        .I_invert(S_invert_request),.I_scharr(S_scharr_request),.I_edge_binary(S_edge_binary_request),
        .I_wb(S_wb_display),
        .I_capture_stamp(S_video_frame_stamp),.I_proc_ticks(S_proc_ticks_hdmi),
        .I_servo_red_state(S_servo_red_state),.I_servo_green_state(S_servo_green_state),.I_servo_blue_state(S_servo_blue_state),
        .I_ae_state(S_ae_status[34:32]),.I_exposure(S_ae_status[31:16]),.I_gain(S_ae_status[15:0]),.I_ae_fault(S_ae_status[35]),
        .O_alarm(S_vision_alarm),.O_ae_fg_valid(S_ae_fg_valid),.O_ae_target_valid(S_ae_target_valid),.O_ae_roi_valid(S_ae_roi_valid),
        .O_rd_req       ( ),
        .O_de           ( S_vision_de ),
        .O_frame_start  ( S_vision_fs ),
        .O_line_end     ( S_vision_last ),
        .O_frame_end    ( S_vision_fe ),
        .O_hsync        ( S_vision_hsync ),
        .O_vsync        ( S_vision_vsync ),
        .O_rgb          ( S_vision_rgb ),
        .O_area         ( S_vision_area ),
        .O_track_present( S_vision_present ),
        .O_count        ( S_vision_count ),
        .O_red_count    ( S_vision_red_count ),
        .O_green_count  ( S_vision_green_count ),
        .O_blue_count   ( S_vision_blue_count )
    );

    // Three independent color sorting channels. Each vision_sorter keeps its
    // own count history and pending action, so simultaneous or back-to-back
    // red/green/blue objects cannot consume one another's event.
    vision_sorter #(
        .CLK_HZ(HDMI_PIXEL_CLK_HZ),
        .SORT_COLOR(1),
        .PASS_ANGLE(0),          // degrees at which items pass through
        .SORT_ANGLE(100),
        .SORT_HOLD_MS(1200),
        .RETURN_MS(500)
    ) u_red_sorter (
        .I_clk          ( S_hdmi_pixel_clk ),
        .I_rst_n        ( S_hdmi_rst_n ),
        .I_enable       ( 1'b1 ),
        .I_inhibit      ( S_vision_alarm ),
        .I_sort_color   ( 2'd1 ),
        .I_red_count    ( S_vision_red_count ),
        .I_green_count  ( S_vision_green_count ),
        .I_blue_count   ( S_vision_blue_count ),
        .O_pulse_cycles ( S_servo_red_pulse_cycles ),
        .O_sorting      ( S_servo_red_sorting ),
        .O_sort_count   ( S_servo_red_sort_count ),
        .O_state        ( S_servo_red_state )
    );

    vision_sorter #(
        .CLK_HZ(HDMI_PIXEL_CLK_HZ),
        .SORT_COLOR(2),
        .PASS_ANGLE(0),
        .SORT_ANGLE(100),
        .SORT_HOLD_MS(1200),
        .RETURN_MS(500)
    ) u_green_sorter (
        .I_clk          ( S_hdmi_pixel_clk ),
        .I_rst_n        ( S_hdmi_rst_n ),
        .I_enable       ( 1'b1 ),
        .I_inhibit      ( S_vision_alarm ),
        .I_sort_color   ( 2'd2 ),
        .I_red_count    ( S_vision_red_count ),
        .I_green_count  ( S_vision_green_count ),
        .I_blue_count   ( S_vision_blue_count ),
        .O_pulse_cycles ( S_servo_green_pulse_cycles ),
        .O_sorting      ( S_servo_green_sorting ),
        .O_sort_count   ( S_servo_green_sort_count ),
        .O_state        ( S_servo_green_state )
    );

    vision_sorter #(
        .CLK_HZ(HDMI_PIXEL_CLK_HZ),
        .SORT_COLOR(3),
        .PASS_ANGLE(0),
        .SORT_ANGLE(100),
        .SORT_HOLD_MS(1200),
        .RETURN_MS(500)
    ) u_blue_sorter (
        .I_clk          ( S_hdmi_pixel_clk ),
        .I_rst_n        ( S_hdmi_rst_n ),
        .I_enable       ( 1'b1 ),
        .I_inhibit      ( S_vision_alarm ),
        .I_sort_color   ( 2'd3 ),
        .I_red_count    ( S_vision_red_count ),
        .I_green_count  ( S_vision_green_count ),
        .I_blue_count   ( S_vision_blue_count ),
        .O_pulse_cycles ( S_servo_blue_pulse_cycles ),
        .O_sorting      ( S_servo_blue_sorting ),
        .O_sort_count   ( S_servo_blue_sort_count ),
        .O_state        ( S_servo_blue_state )
    );

    servo_controller #(
        .CLK_HZ(HDMI_PIXEL_CLK_HZ)
    ) u_red_servo_controller (
        .I_clk          ( S_hdmi_pixel_clk ),
        .I_rst_n        ( S_hdmi_rst_n ),
        .I_pulse_cycles ( S_servo_red_pulse_cycles ),
        .O_pwm          ( O_servo_pwm )
    );

    servo_controller #(
        .CLK_HZ(HDMI_PIXEL_CLK_HZ)
    ) u_green_servo_controller (
        .I_clk          ( S_hdmi_pixel_clk ),
        .I_rst_n        ( S_hdmi_rst_n ),
        .I_pulse_cycles ( S_servo_green_pulse_cycles ),
        .O_pwm          ( O_servo_pwm_green )
    );

    servo_controller #(
        .CLK_HZ(HDMI_PIXEL_CLK_HZ)
    ) u_blue_servo_controller (
        .I_clk          ( S_hdmi_pixel_clk ),
        .I_rst_n        ( S_hdmi_rst_n ),
        .I_pulse_cycles ( S_servo_blue_pulse_cycles ),
        .O_pwm          ( O_servo_pwm_blue )
    );



    mc_to_user_interface u_mc_to_user_interface(
        .I_clk                   ( S_ddr_clk               ),
        .I_rst_n                 ( S_rst_n                 ),

        .I_ddr_user_wr_en        ( S_ddr_user_wr_en        ),
        .I_ddr_user_rd_en        ( S_ddr_user_rd_en        ),
        .I_ddr_user_addr         ( S_ddr_user_addr         ),
        .I_ddr_user_wr_data      ( S_ddr_user_wr_data      ),
        .O_ddr_user_ready        ( S_ddr_user_ready        ),
        .O_ddr_user_rd_valid     ( S_ddr_user_rd_valid     ),
        .O_ddr_user_rd_data      ( S_ddr_user_rd_data      ),
            
        .O_mc_app_en             ( S_mc_app_en             ),
        .O_mc_app_addr           ( S_mc_app_addr           ),
        .O_mc_app_cmd            ( S_mc_app_cmd            ),
        .I_mc_app_rdy            ( S_mc_app_rdy            ),
        .O_mc_app_wdf_wren       ( S_mc_app_wdf_wren       ),
        .O_mc_app_wdf_data       ( S_mc_app_wdf_data       ),
        .O_mc_app_wdf_end        ( S_mc_app_wdf_end        ),
        .O_mc_app_wdf_mask       ( S_mc_app_wdf_mask       ),
        .I_mc_app_wdf_rdy        ( S_mc_app_wdf_rdy        ),
        .I_mc_app_rd_data        ( S_mc_app_rd_data        ),
        .I_mc_app_rd_data_end    ( S_mc_app_rd_data_end    ),
        .I_mc_app_rd_data_valid  ( S_mc_app_rd_data_valid  )
    );



    ph1p35_324_ddr_wrapper u_ph1p35_324_ddr_wrapper(
        .I_sys_clk              ( I_sys_clk              ),
        .I_sys_rst_n            ( S_rst_n                ),

        .O_ddr_clk              ( S_ddr_clk              ),
        .O_init_calib_complete  ( S_init_calib_complete  ),
        .I_mc_app_addr          ( S_mc_app_addr          ),
        .I_mc_app_cmd           ( S_mc_app_cmd           ),
        .I_mc_app_en            ( S_mc_app_en            ),
        .I_mc_app_wdf_data      ( S_mc_app_wdf_data      ),
        .I_mc_app_wdf_end       ( S_mc_app_wdf_end       ),
        .I_mc_app_wdf_mask      ( S_mc_app_wdf_mask      ),
        .I_mc_app_wdf_wren      ( S_mc_app_wdf_wren      ),
        .O_mc_app_rd_data       ( S_mc_app_rd_data       ),
        .O_mc_app_rd_data_end   ( S_mc_app_rd_data_end   ),
        .O_mc_app_rd_data_valid ( S_mc_app_rd_data_valid ),
        .O_mc_app_rdy           ( S_mc_app_rdy           ),
        .O_mc_app_wdf_rdy       ( S_mc_app_wdf_rdy       ),

        .ddr_addr               ( ddr_addr               ),
        .ddr_ba                 ( ddr_ba                 ),
        .ddr_cke                ( ddr_cke                ),
        .ddr_odt                ( ddr_odt                ),
        .ddr_cs_n               ( ddr_cs_n               ),
        .ddr_ras_n              ( ddr_ras_n              ),
        .ddr_cas_n              ( ddr_cas_n              ),
        .ddr_we_n               ( ddr_we_n               ),
        .ddr_ck_p               ( ddr_ck_p               ),
        .ddr_ck_n               ( ddr_ck_n               ),
        .ddr_dm                 ( ddr_dm                 ),
        .ddr_dq                 ( ddr_dq                 ),
        .ddr_dqs_p              ( ddr_dqs_p              ),
        .ddr_dqs_n              ( ddr_dqs_n              )
    );



    uivtc #(
        .H_ActiveSize ( 1024 ),
        .H_FrameSize  ( 1344 ),
        .H_SyncStart  ( 1184 ),
        .H_SyncEnd    ( 1208 ),
        .V_ActiveSize ( 600  ),
        .V_FrameSize  ( 635  ),
        .V_SyncStart  ( 612  ),
        .V_SyncEnd    ( 614  )
    )u_hdmi_vtc(
        .I_vtc_rstn    ( S_hdmi_rst_n    ),
        .I_vtc_clk     ( S_hdmi_pixel_clk ),
        .O_vtc_vs      ( S_hdmi_vsync     ),
        .O_vtc_hs      ( S_hdmi_hsync     ),
        .O_vtc_de_valid( S_hdmi_de        ),
        .O_vtc_user    ( S_hdmi_user      ),
        .O_vtc_last    ( S_hdmi_last      )
    );

    hdmi_mixer #(
        .H_OFFSET   ( 0    ),
        .V_OFFSET   ( 0    ),
        .IMG_WIDTH  ( 1024 ),
        .IMG_HEIGHT ( 600  ),
        .DEBUG_MODE ( 0    )
    )u_hdmi_mixer(
        .I_clk           ( S_hdmi_pixel_clk   ),
        .I_rst_n         ( S_hdmi_rst_n       ),
        .I_video_vsync   ( S_vision_vsync     ),
        .I_video_hsync   ( S_vision_hsync     ),
        .I_video_de      ( S_vision_de        ),
        .I_video_user    ( S_vision_fs        ),
        .I_video_last    ( S_vision_last      ),
        .I_video_rd_req  ( S_vision_rd_req    ),
        .I_debug_status  ( S_hdmi_debug_status),
        .O_video_rd_en   ( S_hdmi_window_rd_en),
        .I_video_rd_data ( S_vision_rgb       ),
        .O_hdmi_vsync    ( S_hdmi_out_vsync   ),
        .O_hdmi_hsync    ( S_hdmi_out_hsync   ),
        .O_hdmi_de       ( S_hdmi_out_de      ),
        .O_hdmi_data     ( S_hdmi_out_data    )
    );

    hdmi_tx u_hdmi_tx(
        .I_pixel_clk        ( S_hdmi_pixel_clk  ),
        .I_serial_clk       ( S_hdmi_serial_clk ),
        .I_rst              ( ~S_hdmi_rst_n     ),
        .I_key_in           ( 1'b0              ),
        .I_edid_read_trig   ( 1'b0              ),
        .O_edid_read_valid  (                   ),
        .O_edid_read_data   (                   ),
        .I_video_rgb_enable ( 1'b1              ),
        .I_video_in_vs      ( S_hdmi_out_vsync  ),
        .I_video_in_de      ( S_hdmi_out_de     ),
        .I_video_in_user    ( 1'b0              ),
        .I_video_in_valid   ( 1'b0              ),
        .I_video_in_last    ( 1'b0              ),
        .O_video_in_ready   (                   ),
        .I_video_in_data    ( S_hdmi_out_data   ),
        .I_audio_valid      ( 1'b0              ),
        .I_audio_left_data  ( 24'd0             ),
        .I_audio_right_data ( 24'd0             ),
        .I_i2s_BCLK         ( 1'b0              ),
        .I_i2s_LRCK         ( 1'b0              ),
        .I_i2s_DOUT         ( 1'b0              ),
        .O_ddc_scl          (                   ),
        .O_hdmi_clk_p       (                   ),
        .O_hdmi_tx_p        (                   ),
        .O_tmds_ch0_p       ( O_tmds_ch0_p      ),
        .O_tmds_ch1_p       ( O_tmds_ch1_p      ),
        .O_tmds_ch2_p       ( O_tmds_ch2_p      ),
        .O_tmds_clk_p       ( O_tmds_clk_p      )
    );


    
endmodule
