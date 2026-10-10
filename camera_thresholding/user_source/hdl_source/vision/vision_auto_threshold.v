// Two histogram banks. Sample one pixel in each 4x4 block; the inactive
// bank is analysed serially while the next frame is collected. All arithmetic
// is unsigned integer; Otsu ties after integer score quantisation choose the
// lowest threshold. New thresholds become visible only on I_frame_start.
module vision_auto_threshold #(
    parameter integer COORD_W=11,
    parameter integer IMG_W=1024, IMG_H=600,
    parameter integer ROI_X0=1, ROI_Y0=1,
    parameter integer ROI_X1=IMG_W-2, ROI_Y1=IMG_H-2,
    parameter integer USE_SAMPLE_MASK=0
)(
    input wire I_clk,I_rst_n,I_de,I_frame_start,
    input wire [COORD_W-1:0] I_x,I_y,
    input wire [7:0] I_gray,
    input wire I_sample_enable,
    output reg [7:0] O_otsu,O_iterative,
    output reg O_valid,O_timeout
);
    reg [15:0] hist0[0:255],hist1[0:255];
    reg active_bank,calc_bank,collecting,pending,pixel_bank;
    reg [7:0] pixel_bin;
    reg [15:0] hist0_q,hist1_q;
    reg [15:0] sample_count,total_count;
    reg [23:0] sample_sum,total_sum;
    reg [8:0] index;
    wire [15:0] bin_count=calc_bank ? hist1_q : hist0_q;
    reg [15:0] low_count;
    reg [23:0] low_sum;
    reg [39:0] prod_left,prod_right,delta;
    reg [79:0] numerator,best_score;
    reg [39:0] square_operand;reg [79:0] square_shift;reg [5:0] square_bit;
    reg [31:0] denominator;
    reg [7:0] best_t,iter_t,mean_low,pending_otsu,pending_iter;
    reg [4:0] iteration;
    reg result_pending,have_best;
    reg [4:0] state;
    reg div_start;
    wire div_busy,div_done,div_zero;
    wire [79:0] quotient;
    localparam INIT=0,IDLE=1,READ_BIN=2,ACC_BIN=3,PRODUCTS=4,
        DELTA=5,SQUARE=6,START_SCORE=7,WAIT_SCORE=8,NEXT_BIN=9,
        START_MEAN=10,WAIT_MEAN=11,ITER_READ=12,ITER_ACC=13,
        ITER_LOW_START=14,ITER_LOW_WAIT=15,ITER_HIGH_START=16,
        ITER_HIGH_WAIT=17,CLEAR_BANK=18,SQUARE_RUN=19;
    wire sample_location=I_de && (!USE_SAMPLE_MASK || I_sample_enable) && I_x[1:0]==0 && I_y[1:0]==0
        && I_x>=ROI_X0 && I_x<=ROI_X1 && I_y>=ROI_Y0 && I_y<=ROI_Y1;
    wire start_sample=I_frame_start && state==IDLE && sample_location;
    wire sample=(!I_frame_start && collecting && sample_location)||start_sample;
    wire sample_bank=start_sample && collecting ? ~active_bank : active_bank;
    wire [15:0] count_next=low_count+bin_count;
    wire [23:0] sum_next=low_sum+bin_count*index[7:0];
    wire [8:0] next_mean_sum={1'b0,mean_low}+{1'b0,quotient[7:0]};
    wire [7:0] next_iter=next_mean_sum[8:1];
    wire [7:0] iter_diff=next_iter>=iter_t ? next_iter-iter_t : iter_t-next_iter;
    vision_unsigned_divider u_div(I_clk,I_rst_n,div_start,numerator,denominator,
        div_busy,div_done,div_zero,quotient);
    // One explicit synchronous read and write port per bank. Collection and
    // analysis own opposite banks; mux addresses before the RAM, never infer
    // multiple array ports and rely on the mapper to rediscover exclusivity.
    wire zero0=state==INIT || (state==CLEAR_BANK&&!calc_bank);
    wire zero1=state==INIT || (state==CLEAR_BANK&&calc_bank);
    wire write0=zero0 || (pending&&!pixel_bank);
    wire write1=zero1 || (pending&&pixel_bank);
    wire [7:0] wa0=zero0 ? index[7:0] : pixel_bin;
    wire [7:0] wa1=zero1 ? index[7:0] : pixel_bin;
    wire [15:0] wd0=zero0 ? 16'd0 : hist0_q+16'd1;
    wire [15:0] wd1=zero1 ? 16'd0 : hist1_q+16'd1;
    wire [7:0] ra0=sample&&!sample_bank ? I_gray : index[7:0];
    wire [7:0] ra1=sample&&sample_bank ? I_gray : index[7:0];
    always @(posedge I_clk) begin
        if(write0) hist0[wa0]<=wd0;
        if(write1) hist1[wa1]<=wd1;
        hist0_q<=hist0[ra0];hist1_q<=hist1[ra1];
    end
    always @(posedge I_clk or negedge I_rst_n) begin
        if(!I_rst_n) begin
            state<=INIT;index<=0;active_bank<=0;calc_bank<=0;collecting<=0;
            pending<=0;pixel_bin<=0;pixel_bank<=0;sample_count<=0;sample_sum<=0;
            total_count<=0;total_sum<=0;low_count<=0;low_sum<=0;
            prod_left<=0;prod_right<=0;delta<=0;numerator<=0;denominator<=1;
            square_operand<=0;square_shift<=0;square_bit<=0;
            best_score<=0;best_t<=96;iter_t<=96;mean_low<=0;iteration<=0;
            pending_otsu<=96;pending_iter<=96;result_pending<=0;have_best<=0;
            div_start<=0;O_otsu<=96;O_iterative<=96;O_valid<=0;O_timeout<=0;
        end else begin
            div_start<=0;pending<=sample;
            if(sample) begin
                pixel_bin<=I_gray;pixel_bank<=sample_bank;sample_count<=sample_count+1'b1;
                sample_sum<=sample_sum+I_gray;
            end
            case(state)
                INIT: if(index==255) begin index<=0;state<=IDLE;end else index<=index+1'b1;
                READ_BIN: state<=ACC_BIN;
                ACC_BIN: begin
                    low_count<=count_next;low_sum<=sum_next;
                    if(count_next!=0&&count_next<total_count) state<=PRODUCTS;
                    else state<=NEXT_BIN;
                end
                PRODUCTS: begin
                    prod_left<=total_count*low_sum;
                    prod_right<=total_sum*low_count;
                    denominator<=low_count*(total_count-low_count);state<=DELTA;
                end
                DELTA: begin delta<=prod_right>=prod_left ? prod_right-prod_left : prod_left-prod_right;state<=SQUARE;end
                // A square is needed only once per histogram bin, not per pixel.
                // Forty shift/add cycles save the wide parallel DSP cascade.
                SQUARE: begin
                    numerator<=0;square_operand<=delta;square_shift<={40'd0,delta};square_bit<=0;state<=SQUARE_RUN;
                end
                SQUARE_RUN: begin
                    if(square_operand[0]) numerator<=numerator+square_shift;
                    square_operand<=square_operand>>1;square_shift<=square_shift<<1;
                    if(square_bit==39) state<=START_SCORE;else square_bit<=square_bit+1'b1;
                end
                START_SCORE: if(!div_busy) begin div_start<=1;state<=WAIT_SCORE;end
                WAIT_SCORE: if(div_done) begin
                    if(!div_zero&&(!have_best||quotient>best_score)) begin
                        best_score<=quotient;best_t<=index[7:0];have_best<=1;
                    end
                    state<=NEXT_BIN;
                end
                NEXT_BIN: if(index==254) begin
                    pending_otsu<=have_best ? best_t : O_otsu;
                    numerator<={56'd0,total_sum};denominator<={16'd0,total_count};
                    state<=START_MEAN;
                end else begin index<=index+1'b1;state<=READ_BIN;end
                START_MEAN: if(!div_busy) begin div_start<=1;state<=WAIT_MEAN;end
                WAIT_MEAN: if(div_done) begin
                    iter_t<=quotient[7:0];iteration<=0;low_count<=0;low_sum<=0;
                    index<=0;state<=ITER_READ;
                end
                ITER_READ: state<=ITER_ACC;
                ITER_ACC: begin
                    if(index<=iter_t) begin low_count<=count_next;low_sum<=sum_next;end
                    if(index==255) state<=ITER_LOW_START;
                    else begin index<=index+1'b1;state<=ITER_READ;end
                end
                ITER_LOW_START: begin
                    if(low_count==0||low_count==total_count) begin
                        pending_iter<=O_iterative;result_pending<=have_best;
                        index<=0;state<=CLEAR_BANK;
                    end else if(!div_busy) begin
                        numerator<={56'd0,low_sum};denominator<={16'd0,low_count};
                        state<=ITER_LOW_WAIT;
                    end
                end
                ITER_LOW_WAIT: begin
                    if(!div_busy&&!div_start&&!div_done) div_start<=1;
                    if(div_done) begin mean_low<=quotient[7:0];state<=ITER_HIGH_START;end
                end
                ITER_HIGH_START: if(!div_busy) begin
                    numerator<={56'd0,(total_sum-low_sum)};
                    denominator<={16'd0,(total_count-low_count)};state<=ITER_HIGH_WAIT;
                end
                ITER_HIGH_WAIT: begin
                    if(!div_busy&&!div_start&&!div_done) div_start<=1;
                    if(div_done) begin
                        if(iter_diff<=1||iteration==15) begin
                            pending_iter<=next_iter;result_pending<=have_best;index<=0;state<=CLEAR_BANK;
                        end else begin
                            iter_t<=next_iter;iteration<=iteration+1'b1;
                            low_count<=0;low_sum<=0;index<=0;state<=ITER_READ;
                        end
                    end
                end
                CLEAR_BANK: if(index==255) begin state<=IDLE;index<=0;end else index<=index+1'b1;
                default: begin end
            endcase
            if(I_frame_start && state!=INIT) begin
                if(state==IDLE) begin
                    if(result_pending) begin
                        O_otsu<=pending_otsu;O_iterative<=pending_iter;
                        O_valid<=1;O_timeout<=0;result_pending<=0;
                    end
                    if(collecting) begin
                        calc_bank<=active_bank;active_bank<=~active_bank;
                        total_count<=sample_count;total_sum<=sample_sum;
                        index<=0;low_count<=0;low_sum<=0;best_score<=0;have_best<=0;
                        state<=sample_count>0 ? READ_BIN : CLEAR_BANK;
                    end
                    collecting<=1;
                    sample_count<=start_sample?16'd1:16'd0;
                    sample_sum<=start_sample?{16'd0,I_gray}:24'd0;
                    pending<=start_sample;
                end else begin
                    // Analysis exceeded a whole frame: drop this result and
                    // restart cleanly, retaining the last committed thresholds.
                    O_timeout<=1;state<=INIT;index<=0;collecting<=0;pending<=0;
                    result_pending<=0;active_bank<=0;sample_count<=0;sample_sum<=0;
                end
            end
        end
    end
endmodule
