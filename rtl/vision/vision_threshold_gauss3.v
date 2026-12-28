module vision_threshold_gauss3 #(
    parameter integer H_TOTAL=1344
)(input wire I_clk,I_rst_n,input wire [7:0] I_gray,output reg [7:0] O_gray);
    wire [7:0] p00,p01,p02,p10,p11,p12,p20,p21,p22;
    vision_window3 #(.WIDTH(8),.H_TOTAL(H_TOTAL)) u_window(
        I_clk,I_rst_n,I_gray,p00,p01,p02,p10,p11,p12,p20,p21,p22);
    wire [11:0] weighted={4'd0,p00}+({4'd0,p01}<<1)+{4'd0,p02}
        +({4'd0,p10}<<1)+({4'd0,p11}<<2)+({4'd0,p12}<<1)
        +{4'd0,p20}+({4'd0,p21}<<1)+{4'd0,p22}+12'd8;
    always @(posedge I_clk or negedge I_rst_n)
        if(!I_rst_n) O_gray<=0; else O_gray<=weighted[11:4];
endmodule
