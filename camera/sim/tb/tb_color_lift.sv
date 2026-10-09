`timescale 1ns/1ps
module tb_color_lift;
 vision_pipeline #(.IMG_W(64),.IMG_H(64),.H_TOTAL(80),.COORD_W(7),.COLOR_ONLY(1),.BELT_ENABLE(0)) dut(
  .I_clk(1'b0),.I_rst_n(1'b0),.I_de(1'b0),.I_frame_start(1'b0),.I_frame_end(1'b0),
  .I_x(7'd0),.I_y(7'd0),.I_rgb(24'd0),.I_mode(3'd1),.I_algorithm(2'd0),
  .I_invert(1'b0),.I_scharr(1'b1),.I_edge_binary(1'b1),.I_wb(44'd0),
  .I_ae_state(3'd0),.I_exposure(16'd0),.I_gain(16'd0),.I_ae_fault(1'b0));
 integer value,gain,product,expected;
 initial begin
  for(value=0;value<256;value=value+1)for(gain=0;gain<128;gain=gain+1)begin
   product=value*gain+8;expected=product>=4096?255:product>>4;
   if(dut.lift(value,gain)!==8'(expected))$fatal(1,"lift mismatch value=%0d gain=%0d",value,gain);
  end
  $display("PASS color_lift exhaustive 32768 input pairs, rounding and saturation unchanged");$finish;
 end
endmodule
