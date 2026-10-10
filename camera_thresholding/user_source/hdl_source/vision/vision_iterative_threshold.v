// Low-cost intermeans: dual 256-bin histograms and one 32/16 serial divider.
// No Otsu variance score, square, or 80-bit division. Masked 4x4 sampling
// keeps paper/reflections out of the workpiece histogram. Commit at SOF only.
module vision_iterative_threshold #(
 parameter integer IMG_W=1024,IMG_H=600,COORD_W=11,MAX_ITERATIONS=16
)(
 input wire I_clk,I_rst_n,I_de,I_frame_start,I_sample_enable,
 input wire [COORD_W-1:0] I_x,I_y,input wire [7:0] I_gray,
 output reg [7:0] O_threshold,output reg O_valid,O_timeout,
 output reg [31:0] O_latency_cycles
);
 localparam INIT=0,IDLE=1,MEAN_START=2,MEAN_WAIT=3,
  READ_BIN=4,ACC_BIN=5,NEXT_BIN=6,LOW_START=7,LOW_WAIT=8,
  HIGH_START=9,HIGH_WAIT=10,CLEAR=11;
 reg [3:0] state;
 reg [15:0] hist0[0:255],hist1[0:255];
 reg [15:0] q0,q1;
 reg active_bank,calc_bank,collecting,pending,pixel_bank;
 reg [7:0] pixel_bin,index,threshold,mean_low,candidate;
 reg [15:0] sample_count,total_count,low_count;
 reg [7:0] sample_min,total_min;
 reg [23:0] sample_sum,total_sum,low_sum;
 reg [4:0] iteration;
 reg result_pending;
 reg [31:0] elapsed,numerator;
 reg [15:0] denominator;
 reg div_start;
 wire div_done;wire [31:0] quotient;
 wire sample=collecting&&!I_frame_start&&I_de&&I_sample_enable&&
  I_x[1:0]==0&&I_y[1:0]==0&&I_x>0&&I_x<IMG_W-1&&I_y>0&&I_y<IMG_H-1;
 wire zero0=state==INIT||(state==CLEAR&&!calc_bank);
 wire zero1=state==INIT||(state==CLEAR&&calc_bank);
 wire [7:0] ra0=sample&&!active_bank?I_gray:index;
 wire [7:0] ra1=sample&&active_bank?I_gray:index;
 wire [15:0] bin_count=calc_bank?q1:q0;
 wire [8:0] mean_sum={1'b0,mean_low}+{1'b0,quotient[7:0]};
 wire [7:0] next_threshold=mean_sum[8:1];
 wire [7:0] difference=next_threshold>threshold?next_threshold-threshold:threshold-next_threshold;
 // Dark foreground (especially red) can overlap the low intermeans class.
 // Use its background-side boundary, not the midpoint of the two classes.
 // This offset follows exposure and needs only subtraction and a shift.
 wire [7:0] class_gap=quotient[7:0]>mean_low?quotient[7:0]-mean_low:8'd0;
 wire [7:0] foreground_threshold=mean_low+(class_gap>>3);
 wire [7:0] commit_difference=candidate>O_threshold?candidate-O_threshold:O_threshold-candidate;
 always @(posedge I_clk)begin
  if(zero0)hist0[index]<=0;
  else if(pending&&!pixel_bank)hist0[pixel_bin]<=q0+1'b1;
  if(zero1)hist1[index]<=0;
  else if(pending&&pixel_bank)hist1[pixel_bin]<=q1+1'b1;
  q0<=hist0[ra0];q1<=hist1[ra1];
 end
 vision_unsigned_divider #(.NUM_W(32),.DEN_W(16)) u_div(
  .I_clk(I_clk),.I_rst_n(I_rst_n),.I_start(div_start),.I_numerator(numerator),
  .I_denominator(denominator),.O_busy(),.O_done(div_done),.O_zero(),.O_quotient(quotient));
 always @(posedge I_clk or negedge I_rst_n)begin
  if(!I_rst_n)begin
   state<=INIT;index<=0;active_bank<=0;calc_bank<=1;collecting<=0;pending<=0;
   pixel_bank<=0;pixel_bin<=0;sample_count<=0;sample_sum<=0;
   sample_min<=255;total_min<=255;
   total_count<=0;total_sum<=0;low_count<=0;low_sum<=0;iteration<=0;
   threshold<=96;mean_low<=0;candidate<=96;result_pending<=0;elapsed<=0;
   numerator<=0;denominator<=1;div_start<=0;O_threshold<=96;O_valid<=0;O_timeout<=0;O_latency_cycles<=0;
  end else begin
   div_start<=0;pending<=sample;
   if(state!=INIT&&state!=IDLE)elapsed<=elapsed+1'b1;
   if(sample)begin
    pixel_bank<=active_bank;pixel_bin<=I_gray;
    sample_count<=sample_count+1'b1;sample_sum<=sample_sum+I_gray;
    if(I_gray<sample_min)sample_min<=I_gray;
   end
   case(state)
    INIT:if(index==255)begin index<=0;state<=IDLE;end else index<=index+1'b1;
    MEAN_START:begin numerator<={8'd0,total_sum};denominator<=total_count;div_start<=1;state<=MEAN_WAIT;end
    // Bias the seed toward the dark belt, relative to its minimum. Starting
    // at the overall mean can trap dim red material in the background class.
    // This seed shifts with exposure instead of using an absolute dark cutoff.
    MEAN_WAIT:if(div_done)begin threshold<=total_min+((quotient[7:0]-total_min)>>1);index<=0;low_count<=0;low_sum<=0;iteration<=0;state<=READ_BIN;end
    READ_BIN:state<=ACC_BIN;
    ACC_BIN:begin
     if(index<=threshold)begin low_count<=low_count+bin_count;low_sum<=low_sum+bin_count*index;end
     state<=NEXT_BIN;
    end
    NEXT_BIN:if(index==255)begin
     if(low_count==0||low_count==total_count)begin index<=0;state<=CLEAR;end
     else state<=LOW_START;
    end else begin index<=index+1'b1;state<=READ_BIN;end
    LOW_START:begin numerator<={8'd0,low_sum};denominator<=low_count;div_start<=1;state<=LOW_WAIT;end
    LOW_WAIT:if(div_done)begin mean_low<=quotient[7:0];state<=HIGH_START;end
    HIGH_START:begin numerator<=total_sum-low_sum;denominator<=total_count-low_count;div_start<=1;state<=HIGH_WAIT;end
    HIGH_WAIT:if(div_done)begin
     if(difference<=1||iteration==MAX_ITERATIONS-1)begin
      candidate<=foreground_threshold;result_pending<=1;O_latency_cycles<=elapsed+1'b1;index<=0;state<=CLEAR;
     end else begin
      threshold<=next_threshold;iteration<=iteration+1'b1;index<=0;low_count<=0;low_sum<=0;state<=READ_BIN;
     end
    end
    CLEAR:if(index==255)begin index<=0;state<=IDLE;end else index<=index+1'b1;
   endcase
   if(I_frame_start&&state!=INIT)begin
    if(result_pending)begin
     // Suppress one-code chatter; bound visible steps once a valid estimate exists.
     if(!O_valid)O_threshold<=candidate;
     else if(commit_difference>1 || (candidate<8 && commit_difference!=0))begin
      if(commit_difference<=8)O_threshold<=candidate;
      else O_threshold<=candidate>O_threshold?O_threshold+8'd8:O_threshold-8'd8;
     end
     O_valid<=1;result_pending<=0;
    end
    if(state==IDLE)begin
     O_timeout<=0;collecting<=1;sample_count<=0;sample_sum<=0;sample_min<=255;pending<=0;
     if(collecting)begin
      calc_bank<=active_bank;active_bank<=~active_bank;
      total_count<=sample_count;total_sum<=sample_sum;total_min<=sample_min;elapsed<=0;index<=0;
      state<=sample_count>=16?MEAN_START:CLEAR;
     end
    end else begin
     // Retain committed result if the next frame arrives before analysis finishes.
     state<=INIT;index<=0;collecting<=0;pending<=0;result_pending<=0;O_timeout<=1;
    end
   end
  end
 end
endmodule
