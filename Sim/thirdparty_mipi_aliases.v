module rx_byte_aligner(input clk_i,input reset_i,input [7:0] byte_i,output [7:0] byte_o,output byte_valid_o);
  mipi_rx_byte_aligner u(.clk_i(clk_i),.reset_i(reset_i),.byte_i(byte_i),.byte_o(byte_o),.byte_valid_o(byte_valid_o));
endmodule
module rx_lane_aligner(input clk_i,input reset_i,input [3:0] bytes_valid_i,input [31:0] byte_i,output lane_valid_o,output [31:0] lane_byte_o);
  mipi_rx_lane_aligner u(.clk_i(clk_i),.reset_i(reset_i),.bytes_valid_i(bytes_valid_i),.byte_i(byte_i),.lane_valid_o(lane_valid_o),.lane_byte_o(lane_byte_o));
endmodule
