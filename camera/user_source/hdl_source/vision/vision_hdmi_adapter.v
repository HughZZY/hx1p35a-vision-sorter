// Keep the DDR request in original VTC timing. Delay only the display output.
module vision_hdmi_adapter #(parameter integer IMG_W=1024,IMG_H=600,H_TOTAL=1344,COORD_W=11,COLOR_ONLY=0,PIXEL_CLK_HZ=52002000)(
 input wire I_clk,I_rst_n,I_de,I_frame_start,I_line_end,I_frame_end,I_hsync,I_vsync,
 input wire [23:0] I_rgb,input wire [2:0] I_mode,input wire [1:0] I_algorithm,
 input wire I_invert,I_scharr,I_edge_binary,
 input wire [2:0] I_ae_state,input wire [15:0] I_exposure,I_gain,input wire I_ae_fault,
 input wire [43:0] I_wb,
 input wire [31:0] I_capture_stamp,I_proc_ticks,
 input wire [1:0] I_servo_red_state,I_servo_green_state,I_servo_blue_state,
 output wire O_rd_req,O_de,O_frame_start,O_line_end,O_frame_end,O_hsync,O_vsync,
 output wire [23:0] O_rgb,output wire [31:0] O_area,O_count,
 output wire [31:0] O_red_count,O_green_count,O_blue_count,
 output wire O_track_present,O_alarm,O_ae_fg_valid,O_ae_target_valid,O_ae_roi_valid
);
 localparam integer LATENCY=6*H_TOTAL+17;
 reg [COORD_W-1:0] x,y;
 wire [COORD_W-1:0] px=I_frame_start ? {COORD_W{1'b0}} : x;
 wire [COORD_W-1:0] py=I_frame_start ? {COORD_W{1'b0}} : y;
 wire [COORD_W-1:0] ox,oy;
 wire [31:0] red_count_int,green_count_int,blue_count_int;
 wire eof=I_de&&px==IMG_W-1&&py==IMG_H-1;
 always @(posedge I_clk or negedge I_rst_n) begin
  if(!I_rst_n) begin x<=0;y<=0;end
  else if(I_de) begin
   if(px==IMG_W-1) begin x<=0;y<=py==IMG_H-1 ? 0 : py+1'b1;end
   else begin x<=px+1'b1;y<=py;end
  end else if(I_frame_start) begin x<=0;y<=0;end
 end
 assign O_rd_req=I_de;
 assign O_area=0; // Legacy debug port; full four-object packet is inside pipeline.
 assign O_line_end=O_de&&ox==IMG_W-1;
 vision_delay #(.WIDTH(2),.CYCLES(LATENCY)) u_sync(I_clk,I_rst_n,{I_hsync,I_vsync},{O_hsync,O_vsync});
 vision_pipeline #(.IMG_W(IMG_W),.IMG_H(IMG_H),.H_TOTAL(H_TOTAL),.COORD_W(COORD_W),.COLOR_ONLY(COLOR_ONLY),.PIXEL_CLK_HZ(PIXEL_CLK_HZ)) u_pipeline(
  .I_clk(I_clk),.I_rst_n(I_rst_n),.I_de(I_de),.I_frame_start(I_frame_start),.I_frame_end(eof),.I_x(px),.I_y(py),.I_rgb(I_rgb),
  .I_mode(I_mode),.I_algorithm(I_algorithm),.I_invert(I_invert),.I_scharr(I_scharr),.I_edge_binary(I_edge_binary),
  .I_ae_state(I_ae_state),.I_exposure(I_exposure),.I_gain(I_gain),.I_ae_fault(I_ae_fault),
  .I_wb(I_wb),.I_capture_stamp(I_capture_stamp),.I_proc_ticks(I_proc_ticks),
  .I_servo_red_state(I_servo_red_state),.I_servo_green_state(I_servo_green_state),.I_servo_blue_state(I_servo_blue_state),
  .O_de(O_de),.O_frame_start(O_frame_start),.O_frame_end(O_frame_end),.O_x(ox),.O_y(oy),.O_rgb(O_rgb),
  .O_track_present(O_track_present),.O_count(O_count),
  .O_red_count(red_count_int),.O_green_count(green_count_int),.O_blue_count(blue_count_int),
  .O_alarm(O_alarm),.O_ae_fg_valid(O_ae_fg_valid),.O_ae_target_valid(O_ae_target_valid),.O_ae_roi_valid(O_ae_roi_valid));
  assign O_red_count=red_count_int; assign O_green_count=green_count_int; assign O_blue_count=blue_count_int;
endmodule
