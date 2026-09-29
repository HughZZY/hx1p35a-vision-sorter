`timescale 1ns/1ps

module tb_top();

reg r_clk = 1'b1;
localparam CLK_FREQ = 25;//Mhz
always #(1000/CLK_FREQ/2) r_clk = !r_clk;

wire w_led;
top u_top(
    .i_clk(r_clk),
    .o_led(w_led)
);

glbl glbl();
PH1P_PHY_GSR PH1P_PHY_GSR();

endmodule

