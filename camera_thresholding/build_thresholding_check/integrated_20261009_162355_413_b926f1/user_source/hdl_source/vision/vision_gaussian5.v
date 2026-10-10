// Exact separable [1 4 6 4 1]^T*[1 4 6 4 1], rounded once by /256.
// Center-aligned latency: 2*H_TOTAL+4 clocks. No reset on line RAMs.
// Supply zero during blanking; outer six final edge pixels are masked.
module vision_gaussian5 #(
    parameter integer H_TOTAL = 1344
)(
    input wire I_clk,
    input wire I_rst_n,
    input wire [7:0] I_gray,
    output reg [7:0] O_gray
);
    localparam integer LATENCY = 2*H_TOTAL + 4;
    reg [7:0] q1,q2,q3,q4;
    reg [11:0] horizontal;
    wire [11:0] h1,h2,h3,h4;
    wire [11:0] hsum = {4'b0,I_gray} + ({4'b0,q1} << 2)
        + ({4'b0,q2} << 2) + ({4'b0,q2} << 1)
        + ({4'b0,q3} << 2) + {4'b0,q4};
    wire [15:0] vsum = {4'b0,horizontal} + ({4'b0,h1} << 2)
        + ({4'b0,h2} << 2) + ({4'b0,h2} << 1)
        + ({4'b0,h3} << 2) + {4'b0,h4};
    always @(posedge I_clk or negedge I_rst_n) begin
        if (!I_rst_n) begin q1<=0;q2<=0;q3<=0;q4<=0;horizontal<=0;O_gray<=0; end
        else begin
            q1<=I_gray; q2<=q1; q3<=q2; q4<=q3;
            horizontal<=hsum;
            O_gray <= (vsum + 16'd128) >> 8;
        end
    end
    vision_delay #(.WIDTH(12),.CYCLES(H_TOTAL)) d1(I_clk,I_rst_n,horizontal,h1);
    vision_delay #(.WIDTH(12),.CYCLES(H_TOTAL)) d2(I_clk,I_rst_n,h1,h2);
    vision_delay #(.WIDTH(12),.CYCLES(H_TOTAL)) d3(I_clk,I_rst_n,h2,h3);
    vision_delay #(.WIDTH(12),.CYCLES(H_TOTAL)) d4(I_clk,I_rst_n,h3,h4);
endmodule
