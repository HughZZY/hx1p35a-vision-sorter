`timescale 1ns/1ps
module tb_vision_edgecases;
    localparam W=3,H=3,N=W*H;
    reg clk=0,rst_n=0,de=0,fs=0,fe=0,mode=0;
    reg [10:0] x=0,y=0; reg [23:0] rgb=0;
    wire ode,ofs,ofe; wire [10:0] ox,oy; wire [23:0] opix;
    wire [31:0] area,count; wire [10:0] x0,y0,x1,y1,cx,cy; wire fv,present; wire [7:0] stationary;
    integer i, valid_count, fs_count, fe_count;
    always #5 clk=~clk;
    vision_pipeline #(.IMG_W(W),.IMG_H(H),.COORD_W(11)) dut(
      .I_clk(clk),.I_rst_n(rst_n),.I_de(de),.I_frame_start(fs),.I_frame_end(fe),.I_x(x),.I_y(y),.I_rgb(rgb),
      .I_display_mode(3'd0),.I_color_mode(mode),.I_gray_threshold(8'd100),.I_line_x(11'd1),.I_line_en(1'b1),.O_de(ode),.O_frame_start(ofs),.O_frame_end(ofe),
      .O_x(ox),.O_y(oy),.O_rgb(opix),.O_area(area),.O_x_min(x0),.O_y_min(y0),.O_x_max(x1),.O_y_max(y1),.O_cx(cx),.O_cy(cy),
      .O_feature_valid(fv),.O_track_present(present),.O_count(count),.O_stationary(stationary));
    always @(posedge clk) begin
      if (ode) begin valid_count=valid_count+1; if(ofs)fs_count=fs_count+1; if(ofe)fe_count=fe_count+1; end
      if (^opix===1'bx) $fatal(1,"edgecase X output");
    end
    task frame;
      input [23:0] value; integer j;
      begin for(j=0;j<N;j=j+1) begin @(negedge clk); de=1;fs=(j==0);fe=(j==N-1);x=j%W;y=j/W;rgb=value; end
        @(negedge clk);de=0;fs=0;fe=0;rgb=0; end
    endtask
    initial begin
      valid_count=0;fs_count=0;fe_count=0; #20 rst_n=1;
      frame(24'h000000); // all black
      frame(24'hFFFFFF); // all white
      // Empty frame and mid-frame reset must not create X or stale markers.
      @(negedge clk); de=1;fs=1;fe=0;x=0;y=0;rgb=24'hFFFFFF;
      @(negedge clk); rst_n=0;de=0;fs=0;fe=0;
      repeat(2) @(negedge clk); rst_n=1;
      @(negedge clk); de=0;fs=0;fe=0;
      repeat(40) @(posedge clk);
      if(valid_count < N) $fatal(1,"edgecase valid=%0d",valid_count);
      if(fs_count < 1 || fe_count < 1) $fatal(1,"edgecase markers fs=%0d fe=%0d",fs_count,fe_count);
      $display("tb_vision_edgecases PASS valid=%0d fs=%0d fe=%0d",valid_count,fs_count,fe_count); $finish;
    end
endmodule
