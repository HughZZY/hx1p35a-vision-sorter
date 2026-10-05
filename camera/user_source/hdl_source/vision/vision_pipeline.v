// All modes have a common latency of 6*H_TOTAL+14 clocks including blanking.
module vision_pipeline #(parameter integer IMG_W=1024,IMG_H=600,H_TOTAL=1344,COORD_W=11,MIN_AREA=256,EDGE_LOW=8,EDGE_HIGH=16)(
 input wire I_clk,I_rst_n,I_de,I_frame_start,I_frame_end,
 input wire [COORD_W-1:0] I_x,I_y,input wire [23:0] I_rgb,
 input wire [2:0] I_mode,input wire [1:0] I_algorithm,
 input wire I_invert,I_scharr,I_edge_binary,
 input wire [2:0] I_ae_state,input wire [15:0] I_exposure,I_gain,input wire I_ae_fault,
 output reg O_de,O_frame_start,O_frame_end,
 output reg [COORD_W-1:0] O_x,O_y,output reg [23:0] O_rgb,
 output wire O_track_present,output wire [31:0] O_count,
 output wire O_alarm,O_ae_fg_valid,O_ae_target_valid
);
 localparam integer EDGE_LAT=6*H_TOTAL+13,GAUSS_LAT=H_TOTAL+2;
 wire [7:0] request_cfg={I_mode,I_algorithm,I_invert,I_scharr,I_edge_binary};
 reg [7:0] frame_cfg,display_cfg;
 wire [7:0] input_cfg=I_frame_start ? request_cfg : frame_cfg;
 wire [15:0] luma=I_rgb[23:16]*16'd77+I_rgb[15:8]*16'd150+I_rgb[7:0]*16'd29;
 wire [7:0] gray=I_de ? luma[15:8] : 8'd0;
 wire edge_de,edge_bit;wire [COORD_W-1:0] ex,ey;wire [7:0] edge_mag;
 wire output_sof=edge_de&&ex==0&&ey==0;
 wire [7:0] cfg=output_sof ? frame_cfg : display_cfg;
 wire [2:0] mode=cfg[7:5];wire [1:0] algorithm=cfg[4:3];
 wire [23:0] rgb_aligned;wire [7:0] gauss,gauss_aligned;
 wire [2*COORD_W+1:0] gauss_token;
 wire [15:0] aligned_luma=rgb_aligned[23:16]*16'd77+rgb_aligned[15:8]*16'd150+rgb_aligned[7:0]*16'd29;
 vision_edge_stream #(.IMG_W(IMG_W),.IMG_H(IMG_H),.H_TOTAL(H_TOTAL),.COORD_W(COORD_W),.LOW_THRESHOLD(EDGE_LOW),.HIGH_THRESHOLD(EDGE_HIGH)) u_edge(
  .I_clk(I_clk),.I_rst_n(I_rst_n),.I_de(I_de),.I_x(I_x),.I_y(I_y),.I_gray(gray),.I_scharr(input_cfg[1]),
  .O_de(edge_de),.O_x(ex),.O_y(ey),.O_magnitude(edge_mag),.O_edge(edge_bit));
 vision_delay #(.WIDTH(24),.CYCLES(EDGE_LAT)) u_rgb(I_clk,I_rst_n,I_rgb,rgb_aligned);
 vision_threshold_gauss3 #(.H_TOTAL(H_TOTAL)) u_gauss(I_clk,I_rst_n,gray,gauss);
 vision_delay #(.WIDTH(2*COORD_W+2),.CYCLES(GAUSS_LAT)) u_gtoken(
  I_clk,I_rst_n,{I_de,I_frame_start,I_x,I_y},gauss_token);
 vision_delay #(.WIDTH(8),.CYCLES(EDGE_LAT-GAUSS_LAT)) u_gauss_align(I_clk,I_rst_n,gauss,gauss_aligned);
 wire [7:0] otsu,iterative;wire threshold_valid,threshold_timeout;
 vision_auto_threshold #(.IMG_W(IMG_W),.IMG_H(IMG_H),.COORD_W(COORD_W)) u_threshold(
  .I_clk(I_clk),.I_rst_n(I_rst_n),.I_de(gauss_token[2*COORD_W+1]),.I_frame_start(gauss_token[2*COORD_W]),
  .I_x(gauss_token[COORD_W+:COORD_W]),.I_y(gauss_token[0+:COORD_W]),.I_gray(gauss),
  .O_otsu(otsu),.O_iterative(iterative),.O_valid(threshold_valid),.O_timeout(threshold_timeout));
 reg [7:0] display_threshold;reg display_tv,display_tt;
 wire [7:0] selected_threshold=algorithm==0 ? otsu : algorithm==1 ? iterative : 8'd96;
 wire [7:0] t=output_sof ? selected_threshold : display_threshold;
 wire tv=output_sof ? threshold_valid : display_tv;
 wire tt=output_sof ? threshold_timeout : display_tt;
 wire binary_pixel=((algorithm==2 ? aligned_luma[15:8] : gauss_aligned)>t)^cfg[2];
 wire [3:0] object_valid,clipped;wire [4*COORD_W-1:0] xmin,ymin,xmax,ymax,cx,cy;
 wire [7:0] colors,shapes;wire [31:0] ids,result_frame;wire [35:0] angle;
 wire [11:0] alarms;wire analysis_valid,overflow,deadline,target_overflow;
 vision_objects #(.IMG_W(IMG_W),.IMG_H(IMG_H),.COORD_W(COORD_W),.MIN_AREA(MIN_AREA),.LINE_X((IMG_W*4)/5)) u_objects(
  .I_clk(I_clk),.I_rst_n(I_rst_n),.I_de(I_de),.I_frame_start(I_frame_start),.I_frame_end(I_frame_end),
  .I_x(I_x),.I_y(I_y),.I_rgb(I_rgb),.O_valid(object_valid),.O_x_min(xmin),.O_y_min(ymin),
  .O_x_max(xmax),.O_y_max(ymax),.O_cx(cx),.O_cy(cy),.O_color(colors),.O_shape(shapes),
  .O_id(ids),.O_angle(angle),.O_alarm(alarms),.O_alarm_any(O_alarm),.O_count(O_count),
  .O_analysis_valid(analysis_valid),.O_overflow(overflow),.O_result_frame(result_frame),
  .O_clipped(clipped),.O_deadline_miss(deadline),.O_target_overflow(target_overflow));
 assign O_track_present=|object_valid;
 wire [1:0] pixel_color;
 color_seg u_color(.I_r(I_rgb[23:16]),.I_g(I_rgb[15:8]),.I_b(I_rgb[7:0]),
  .O_red(),.O_green(),.O_blue(),.O_hit(),.O_color(pixel_color));
 assign O_ae_target_valid=analysis_valid&&!overflow&&!deadline&&!target_overflow&&|object_valid;
 reg reliable_fg;integer k;
 always @* begin
  reliable_fg=0;
  for(k=0;k<4;k=k+1)
   if(object_valid[k]&&!clipped[k]&&shapes[k*2+:2]!=0&&pixel_color==colors[k*2+:2]&&pixel_color!=0&&
      I_x>=xmin[k*COORD_W+:COORD_W]&&I_x<=xmax[k*COORD_W+:COORD_W]&&
      I_y>=ymin[k*COORD_W+:COORD_W]&&I_y<=ymax[k*COORD_W+:COORD_W]) reliable_fg=1;
 end
 assign O_ae_fg_valid=reliable_fg&&O_ae_target_valid;
 // Atomic previous-frame results, never mix geometry and classifications.
 localparam integer OBJECT_BITS=24*COORD_W+136;
 wire [OBJECT_BITS-1:0] object_packet={xmin,ymin,xmax,ymax,cx,cy,object_valid,colors,shapes,ids,alarms,
  analysis_valid,overflow,O_count,clipped,deadline,target_overflow,result_frame};
 reg [OBJECT_BITS-1:0] held_packet;
 wire [OBJECT_BITS-1:0] packet=output_sof ? object_packet : held_packet;
 wire [4*COORD_W-1:0] sx0,sy0,sx1,sy1,scx,scy;wire [3:0] sv;
 wire [7:0] scol,sshape;wire [31:0] sid,scount;wire [11:0] sa;wire sav,sov;wire [3:0] sclip;wire sdeadline,starget;wire [31:0] sframe;
 assign {sx0,sy0,sx1,sy1,scx,scy,sv,scol,sshape,sid,sa,sav,sov,scount,sclip,sdeadline,starget,sframe}=packet;
 reg [35:0] held_ae;wire [35:0] ae=output_sof ? {I_ae_fault,I_ae_state,I_exposure,I_gain} : held_ae;
 wire [175:0] decimal_digits;
 wire [15:0] decimal_count=scount>9999 ? 16'd9999 : scount[15:0];
 vision_osd_numbers u_numbers(.I_clk(I_clk),.I_rst_n(I_rst_n),.I_start(output_sof),
  .I_values({sframe[15:0],EDGE_HIGH[15:0],EDGE_LOW[15:0],8'd0,t,
    8'd0,sid[31:24],8'd0,sid[23:16],8'd0,sid[15:8],8'd0,sid[7:0],ae[15:0],ae[31:16],decimal_count}),
  .O_digits(decimal_digits));
 reg [23:0] background;wire [23:0] composited;
 always @* case(mode)
  2:background={3{aligned_luma[15:8]}};
  3:background={24{binary_pixel}};
  4:background=cfg[0] ? {24{edge_bit}} : {3{edge_mag}};
  default:background=rgb_aligned;
 endcase
 vision_text_osd #(.IMG_W(IMG_W),.IMG_H(IMG_H),.COORD_W(COORD_W)) u_osd(
  .I_digits(decimal_digits),.I_de(edge_de),.I_x(ex),.I_y(ey),.I_rgb(background),.I_mode(mode),.I_algorithm(algorithm),
  .I_invert(cfg[2]),.I_scharr(cfg[1]),.I_edge_binary(cfg[0]),.I_threshold(t),.I_threshold_valid(tv),.I_threshold_timeout(tt),
  .I_objects_valid(sv),.I_x_min(sx0),.I_y_min(sy0),.I_x_max(sx1),.I_y_max(sy1),.I_cx(scx),.I_cy(scy),
  .I_color(scol),.I_shape(sshape),.I_id(sid),.I_alarm(sa),.I_analysis_valid(sav),.I_overflow(sov),.I_count(scount),
  .I_clipped(sclip),.I_deadline_miss(sdeadline),.I_target_overflow(starget),.I_result_frame(sframe),
  .I_edge_low(EDGE_LOW[7:0]),.I_edge_high(EDGE_HIGH[7:0]),.I_ae_state(ae[34:32]),.I_exposure(ae[31:16]),.I_gain(ae[15:0]),.I_ae_fault(ae[35]),.O_rgb(composited));
 always @(posedge I_clk or negedge I_rst_n) begin
  if(!I_rst_n) begin
   frame_cfg<=8'b00000011;display_cfg<=8'b00000011;display_threshold<=96;display_tv<=0;display_tt<=0;
   held_packet<=0;held_ae<=0;O_de<=0;O_frame_start<=0;O_frame_end<=0;O_x<=0;O_y<=0;O_rgb<=0;
  end else begin
   if(I_frame_start) frame_cfg<=request_cfg;
   if(output_sof) begin
    display_cfg<=frame_cfg;display_threshold<=selected_threshold;display_tv<=threshold_valid;display_tt<=threshold_timeout;
    held_packet<=object_packet;held_ae<={I_ae_fault,I_ae_state,I_exposure,I_gain};
   end
   O_de<=edge_de;O_frame_start<=output_sof;O_frame_end<=edge_de&&ex==IMG_W-1&&ey==IMG_H-1;
   O_x<=ex;O_y<=ey;O_rgb<=composited;
  end
 end
endmodule
