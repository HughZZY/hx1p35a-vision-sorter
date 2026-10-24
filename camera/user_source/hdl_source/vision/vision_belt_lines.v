// Sparse five-column edge capture, followed by sequential 3-of-5 consensus.
// Two boundaries are fitted independently in blanking; only a complete pair
// is published. y(x) = origin + ((signed slope_q12 * x) >>> 12).
module vision_belt_lines #(
 parameter integer IMG_W=1024,IMG_H=600,COORD_W=11,
 parameter integer GRAD_MIN=8,FIT_TOL=6,CONFIRM_FRAMES=4,HOLD_FRAMES=12
)(input wire I_clk,I_rst_n,I_de,I_frame_start,I_frame_end,
 input wire [COORD_W-1:0] I_x,I_y,input wire [7:0] I_gray,
 input wire [1:0] I_color,
 output reg signed [15:0] O_top_origin,O_bottom_origin,
 output reg signed [15:0] O_top_slope,O_bottom_slope,
 output reg O_valid,O_locked);
 localparam integer STEP=(IMG_W*3)/16, FIRST=IMG_W/8;
 reg [7:0] history1[0:4],history2[0:4],history3[0:4];
 reg [7:0] prev[0:4],top_score[0:4],bottom_score[0:4];
 reg [1:0] prev_color[0:4];
 reg [COORD_W-1:0] top_y[0:4],bottom_y[0:4];
 reg [2:0] state,a,b,j,hits,best_hits;
 reg [7:0] confirm,miss;
 reg side;
 reg signed [23:0] slope_step,base_q8,best_slope,best_base;
 reg signed [15:0] top_origin,top_slope;
 reg top_good;
 reg signed [15:0] pending_top,pending_bottom,pending_ts,pending_bs;
 // In the shared /3 path, |quotient|<=5592405, |fit_slope|<=699050,
 // and |(best_base-quotient)>>>8|<=54614. Keep generic-raster widths.
 localparam integer FIT_SLOPE_W=(STEP==192 && FIRST==128 && COORD_W<=16)?21:32;
 localparam integer FIT_ORIGIN_W=(STEP==192 && FIRST==128 && COORD_W<=16)?17:32;
 localparam integer SLOPE_DIFF_W=FIT_SLOPE_W==32?32:FIT_SLOPE_W+1;
 localparam integer ORIGIN_DIFF_W=FIT_ORIGIN_W==32?32:FIT_ORIGIN_W+1;
 reg signed [FIT_ORIGIN_W-1:0] fit_origin;
 reg signed [FIT_SLOPE_W-1:0] fit_slope;
 wire signed [ORIGIN_DIFF_W-1:0] fit_origin_delta=$signed(fit_origin)-$signed(pending_bottom);
 wire signed [SLOPE_DIFF_W-1:0] fit_slope_delta=$signed(fit_slope)-$signed(pending_bs);
 wire signed [SLOPE_DIFF_W-1:0] pair_slope_delta=$signed(fit_slope)-$signed(top_slope);
 wire signed [16:0] origin_delta=$signed({top_origin[15],top_origin})-$signed({pending_top[15],pending_top});
 wire signed [16:0] slope_delta=$signed({top_slope[15],top_slope})-$signed({pending_ts[15],pending_ts});
 wire coherent=confirm==0 || (abs17(origin_delta)<=17'd8 && abs_origin(fit_origin_delta)<=8 &&
   abs17(slope_delta)<=17'd256 && abs_slope(fit_slope_delta)<=256);
 integer i,dy,step_delta;
 reg signed [8:0] diff;
 // A signed 24-bit prediction_sum shifted right by eight always fits 16 bits.
 reg signed [15:0] pred;
 wire [COORD_W-1:0] point=side ? bottom_y[j]:top_y[j];
 wire [7:0] score=side ? bottom_score[j]:top_score[j];
 localparam integer ERROR_W=COORD_W+2>17 ? COORD_W+2:17;
 wire signed [ERROR_W-1:0] point_extended=$signed({1'b0,point});
 wire signed [ERROR_W-1:0] pred_extended=pred;
 wire signed [ERROR_W-1:0] point_error=point_extended-pred_extended;
 wire [ERROR_W-1:0] point_distance=point_error[ERROR_W-1] ? -point_error:point_error;
 wire [3:0] next_hits={1'b0,hits}+((score>=GRAD_MIN && point_distance<=FIT_TOL)?4'd1:4'd0);
 // Share the state-6/state-7 product without changing either state's timing.
 wire [2:0] slope_index=state==6 ? a:j;
 wire signed [23:0] slope_index_product=slope_step*$signed({1'b0,slope_index});
 wire signed [23:0] prediction_sum=base_q8+slope_index_product;
 wire signed [COORD_W:0] pair_dy=side ?
   $signed({1'b0,bottom_y[b]})-$signed({1'b0,bottom_y[a]}) :
   $signed({1'b0,top_y[b]})-$signed({1'b0,top_y[a]});
 wire signed [31:0] shared_step_third,shared_fit_slope,shared_fit_offset;
 generate if(STEP==192 && FIRST==128 && COORD_W<=16) begin : shared_division
   // For this raster: trunc(s*16/192)=trunc(trunc(2*s/3)/8).
   // All intermediate products in the original 32-bit expressions fit.
   wire signed [24:0] dy_extended=pair_dy;
   wire signed [24:0] slope_extended=best_slope;
   wire signed [24:0] dividend=state==1 ? (dy_extended<<<8):(slope_extended<<<1);
   // Exact /3 for |dividend|<=2^24: ceil(2^25/3)=11184811.
   // Maximum approximation error is 1/6, below the remaining 1/3 gap.
   wire [24:0] magnitude=dividend[24] ? -dividend:dividend;
   (* dsp_style="yes" *) wire [48:0] reciprocal_product;
   assign reciprocal_product=magnitude*24'd11184811;
   wire signed [24:0] quotient_magnitude={1'b0,reciprocal_product[48:25]};
   wire signed [24:0] quotient=dividend[24] ? -quotient_magnitude:quotient_magnitude;
   assign shared_step_third=quotient;
   assign shared_fit_slope=quotient/25'sd8;
   assign shared_fit_offset=quotient;
 end else begin : generic_division
   assign shared_step_third=(pair_dy*256)/3;
   assign shared_fit_slope=(best_slope*16)/STEP;
   assign shared_fit_offset=(best_slope*FIRST)/STEP;
 end endgenerate
 reg pair_good;
 function integer abs_i;
 input integer v; begin abs_i=v<0 ? -v:v; end endfunction
 function [16:0] abs17;
 input signed [16:0] v; begin abs17=v[16] ? -v:v; end endfunction
 function [23:0] abs24;
 input signed [23:0] v; begin abs24=v[23] ? -v:v; end endfunction
 function signed [ORIGIN_DIFF_W-1:0] abs_origin;
 input signed [ORIGIN_DIFF_W-1:0] v; begin abs_origin=v<0 ? -v:v; end endfunction
 function signed [SLOPE_DIFF_W-1:0] abs_slope;
 input signed [SLOPE_DIFF_W-1:0] v; begin abs_slope=v<0 ? -v:v; end endfunction
 // Symmetric deadband avoids one-pixel flicker and negative rounding drift.
 // Limit each accepted update so reacquisition cannot jump across the image.
 function signed [15:0] smooth;
 input signed [15:0] old_value,new_value;
 input integer deadband,max_step;
 // Difference of two signed 16-bit values is in [-65535,65535].
 // Magnitude+2 is at most 65537, so all intermediate values fit 17 bits.
 reg signed [16:0] delta;
 reg [16:0] magnitude,step;
 begin
  delta=$signed({new_value[15],new_value})-$signed({old_value[15],old_value});
  magnitude=abs17(delta);
  step=(magnitude+17'd2)>>2;
  if(step>max_step) step=max_step;
  if(magnitude<=deadband) smooth=old_value;
  else smooth=delta<0 ? old_value-step : old_value+step;
 end endfunction
 always @* begin
  pair_good=top_good && best_hits>=3 && fit_origin>top_origin+IMG_H/6 &&
    fit_origin<IMG_H && top_origin>=0 &&
    top_origin+(top_slope*IMG_W)/4096>=0 &&
    fit_origin+(fit_slope*IMG_W)/4096<IMG_H &&
    abs_slope(pair_slope_delta)<=512;
 end
 always @(posedge I_clk or negedge I_rst_n) begin
  if(!I_rst_n) begin
   fit_slope<=0;fit_origin<=0;pred<=0;
   state<=0;a<=0;b<=1;j<=0;hits<=0;best_hits<=0;side<=0;
   slope_step<=0;base_q8<=0;best_slope<=0;best_base<=0;
   pending_top<=0;pending_bottom<=0;pending_ts<=0;pending_bs<=0;
   top_origin<=0;top_slope<=0;top_good<=0;confirm<=0;miss<=0;
   O_top_origin<=0;O_bottom_origin<=0;O_top_slope<=0;O_bottom_slope<=0;
   O_valid<=0;O_locked<=0;
   for(i=0;i<5;i=i+1) begin history1[i]<=0;history2[i]<=0;history3[i]<=0;prev[i]<=0;prev_color[i]<=0;top_score[i]<=0;bottom_score[i]<=0;top_y[i]<=0;bottom_y[i]<=0;end
  end else begin
   if(I_frame_start) begin
    for(i=0;i<5;i=i+1) begin top_score[i]<=0;bottom_score[i]<=0;end
   end
   if(I_de) for(i=0;i<5;i=i+1) if(I_x==FIRST+i*STEP) begin
    prev[i]<=I_gray;history1[i]<=prev[i];history2[i]<=history1[i];history3[i]<=history2[i];prev_color[i]<=I_color;
    // Dark belt: upper edge falls into the belt, lower edge rises out of it.
    // Four-row gradient survives optical blur and does not discard tinted rails.
    diff=$signed({1'b0,history3[i]})-$signed({1'b0,I_gray});
    if(I_y>IMG_H/12 && I_y<IMG_H/2-8 && diff>0 && diff>$signed({1'b0,top_score[i]})) begin
     top_score[i]<=diff;top_y[i]<=I_y;
    end
    diff=$signed({1'b0,I_gray})-$signed({1'b0,history3[i]});
    if(I_y>IMG_H/2+8 && I_y<IMG_H-IMG_H/12 && diff>0 && diff>$signed({1'b0,bottom_score[i]})) begin
     bottom_score[i]<=diff;bottom_y[i]<=I_y;
    end
   end
   case(state)
    0:if(I_frame_end) begin state<=1;side<=0;a<=0;b<=1;best_hits<=0;best_slope<=0;end
    1:begin
     dy=side ? $signed({1'b0,bottom_y[b]})-$signed({1'b0,bottom_y[a]}) :
               $signed({1'b0,top_y[b]})-$signed({1'b0,top_y[a]});
     case(b-a)
      1:step_delta=dy*256;
      2:step_delta=dy*128;
      3:step_delta=shared_step_third;
      default:step_delta=dy*64;
     endcase
     slope_step<=step_delta;
     state<=6;
    end
    6:begin
     base_q8<=(side ? bottom_y[a]:top_y[a])*256-slope_index_product;
     j<=0;hits<=0;state<=7;
    end
    7:begin
     pred<=prediction_sum>>>8;
     state<=2;
    end
    2:begin
     hits<=next_hits;
     if(j==4) begin
      if(next_hits>best_hits || (next_hits==best_hits && abs24(slope_step)<abs24(best_slope))) begin
       best_hits<=next_hits;best_slope<=slope_step;best_base<=base_q8;
      end
      state<=3;
     end else begin j<=j+1'b1;state<=7;end
    end
    3:begin
     if(b<4) begin b<=b+1'b1;state<=1;end
     else if(a<3) begin a<=a+1'b1;b<=a+2;state<=1;end
     else state<=4;
    end
    4:begin
     fit_slope<=shared_fit_slope;
     fit_origin<=(best_base-shared_fit_offset)>>>8;
     state<=5;
    end
    5:begin
     if(!side) begin
      top_origin<=fit_origin;top_slope<=fit_slope;
      top_good<=best_hits>=3 && abs_i(fit_slope)<=1024;
      side<=1;a<=0;b<=1;best_hits<=0;best_slope<=0;state<=1;
     end else begin
      state<=0;
      if(pair_good && abs_i(fit_slope)<=1024) begin
       if(coherent) miss<=0;
       else if(miss<HOLD_FRAMES) miss<=miss+1'b1;
       else O_valid<=0;
       pending_top<=top_origin;pending_bottom<=fit_origin;pending_ts<=top_slope;pending_bs<=fit_slope;
       if(!coherent) begin confirm<=1;O_locked<=0;end
       else if(confirm<CONFIRM_FRAMES) confirm<=confirm+1'b1;
       if(coherent && confirm>=CONFIRM_FRAMES-1) begin
        O_valid<=1;O_locked<=1;
        if(O_valid) begin
         O_top_origin<=smooth(O_top_origin,top_origin,1,4);
         O_bottom_origin<=smooth(O_bottom_origin,fit_origin[15:0],1,4);
         O_top_slope<=smooth(O_top_slope,top_slope,8,64);
         O_bottom_slope<=smooth(O_bottom_slope,fit_slope[15:0],8,64);
        end else begin
         O_top_origin<=top_origin;O_bottom_origin<=fit_origin;
         O_top_slope<=top_slope;O_bottom_slope<=fit_slope;
        end
       end
      end else begin
       confirm<=0;O_locked<=0;
       if(miss<HOLD_FRAMES) miss<=miss+1'b1;
       else O_valid<=0;
      end
     end
    end
   endcase
  end
 end
endmodule
