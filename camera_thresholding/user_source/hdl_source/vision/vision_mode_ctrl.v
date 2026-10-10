// Board KEY1..4, active low. Settings are requests; the adapter commits them
// atomically at a frame boundary. No key also changes sensor exposure.
module vision_mode_ctrl #(
    parameter integer CLK_HZ = 52002000,
    parameter integer DEBOUNCE_CYCLES = CLK_HZ / 50,
    parameter integer FIXED_THRESHOLDING = 0,
    parameter integer ITERATIVE_ONLY = 0,
    parameter integer KEEP_OTSU = 0
)(
    input wire I_clk, I_rst_n,
    input wire [3:0] I_key,
    output reg [2:0] O_mode,
    output reg [1:0] O_threshold_algorithm,
    output reg O_invert,
    output reg O_scharr,
    output reg O_edge_binary
);
    reg [3:0] sync1, sync2, stable;
    reg [31:0] count [0:3];
    reg [3:0] press;
    integer k;
    always @(posedge I_clk or negedge I_rst_n) begin
        if (!I_rst_n) begin
            sync1<=4'hf; sync2<=4'hf; stable<=4'hf; press<=0;
            for(k=0;k<4;k=k+1) count[k]<=0;
        end else begin
            sync1<=I_key; sync2<=sync1; press<=0;
            for(k=0;k<4;k=k+1) begin
                if(sync2[k]==stable[k]) count[k]<=0;
                else if(count[k]>=DEBOUNCE_CYCLES-1) begin
                    stable[k]<=sync2[k]; count[k]<=0;
                    if(!sync2[k]) press[k]<=1;
                end else count[k]<=count[k]+1'b1;
            end
        end
    end
    always @(posedge I_clk or negedge I_rst_n) begin
        if(!I_rst_n) begin
            O_mode<=FIXED_THRESHOLDING ? 3'd3 : 3'd0;
            // Otsu is the cleaner default for stable lighting; iterative remains
            // available for dim/rightmost targets through KEY4.
            O_threshold_algorithm<=(KEEP_OTSU ? 2'd0 : (ITERATIVE_ONLY ? 2'd1 : 2'd0)); O_invert<=0;
            O_scharr<=1; O_edge_binary<=1;
        end else if(!FIXED_THRESHOLDING && press[1]) O_mode <= O_mode==4 ? 0 : O_mode+1'b1;
        else if(!FIXED_THRESHOLDING && press[0]) O_mode <= O_mode==0 ? 4 : O_mode-1'b1;
        else begin
            if(O_mode==3) begin
                if(press[2]) O_invert<=~O_invert;
                if(press[3]) O_threshold_algorithm<=O_threshold_algorithm==2 ? ((ITERATIVE_ONLY && !KEEP_OTSU) ? 2'd1 : 2'd0) : O_threshold_algorithm+1'b1;
            end
            if(O_mode==4) begin
                if(press[2]) O_edge_binary<=~O_edge_binary;
                if(press[3]) O_scharr<=~O_scharr;
            end
        end
    end
endmodule
