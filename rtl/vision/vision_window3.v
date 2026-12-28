// Raster 3x3 window, advancing on EVERY clock. H_TOTAL includes blanking.
// The combinational center O_p11 is delayed H_TOTAL+1 sample clocks.
// Invalid/border pixels are handled by the consumer's aligned coordinates.
module vision_window3 #(
    parameter integer WIDTH = 8,
    parameter integer H_TOTAL = 1344
)(
    input wire I_clk,
    input wire I_rst_n,
    input wire [WIDTH-1:0] I_data,
    output wire [WIDTH-1:0] O_p00, O_p01, O_p02,
    output wire [WIDTH-1:0] O_p10, O_p11, O_p12,
    output wire [WIDTH-1:0] O_p20, O_p21, O_p22
);
    localparam integer CENTER_DELAY = H_TOTAL + 1;
    wire [WIDTH-1:0] row1, row2;
    reg [WIDTH-1:0] a1,a2,b1,b2,c1,c2;
    vision_delay #(.WIDTH(WIDTH),.CYCLES(H_TOTAL)) d_row1
        (I_clk,I_rst_n,I_data,row1);
    vision_delay #(.WIDTH(WIDTH),.CYCLES(H_TOTAL)) d_row2
        (I_clk,I_rst_n,row1,row2);
    always @(posedge I_clk or negedge I_rst_n) begin
        if (!I_rst_n) begin a1<=0;a2<=0;b1<=0;b2<=0;c1<=0;c2<=0; end
        else begin
            a1<=row2; a2<=a1;
            b1<=row1; b2<=b1;
            c1<=I_data; c2<=c1;
        end
    end
    assign O_p00=a2; assign O_p01=a1; assign O_p02=row2;
    assign O_p10=b2; assign O_p11=b1; assign O_p12=row1;
    assign O_p20=c2; assign O_p21=c1; assign O_p22=I_data;
endmodule
