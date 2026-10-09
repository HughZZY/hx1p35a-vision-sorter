`timescale 1ns/1ps
module tb_vision_objects_fullframe;
    localparam W=1024,H=600,C=11;
    reg clk=0;always #5 clk=~clk;
    reg rst=0,de=0,fs=0,fe=0;
    reg [C-1:0] x=0,y=0;reg [23:0] rgb=0;
    wire [3:0] valid;wire [4*C-1:0] cx,cy;
    wire [7:0] colours,shapes;wire [31:0] frame_number;
    wire analysis,overflow,deadline;
    integer px,py,f,failures=0,work_cycles=0,max_cycles=0;
    reg was_busy=0;
    vision_objects #(.IMG_W(W),.IMG_H(H),.COORD_W(C)) dut(
        .I_clk(clk),.I_rst_n(rst),.I_de(de),.I_frame_start(fs),.I_frame_end(fe),.I_x(x),.I_y(y),.I_rgb(rgb),
        .O_valid(valid),.O_cx(cx),.O_cy(cy),.O_color(colours),.O_shape(shapes),.O_result_frame(frame_number),
        .O_analysis_valid(analysis),.O_overflow(overflow),.O_deadline_miss(deadline),
        .O_x_min(),.O_y_min(),.O_x_max(),.O_y_max(),.O_id(),.O_angle(),.O_alarm(),
        .O_alarm_any(),.O_count(),.O_clipped(),.O_target_overflow());
    function [23:0] pixel;
        input integer a,b;
        integer dx,dy;
        begin
            pixel=0;
            if(a>=80&&a<240&&b>=120&&b<360) pixel=24'hff0000;
            if(a>=280&&a<430&&b>=140&&b<350) pixel=24'hff0000;
            if(a>=500&&a<640&&b>=180&&b<360) pixel=24'h00ff00;
            dx=a-800;dy=b-260;
            if(dx*dx+dy*dy<=8100) pixel=24'h0000ff;
        end
    endfunction
    always @(posedge clk) begin
        if(dut.busy) work_cycles=work_cycles+1;
        if(was_busy&&!dut.busy) begin
            $display("FULL frame=%0d analysis_cycles=%0d valid=%b colours=%h shapes=%h",frame_number,work_cycles,valid,colours,shapes);
            if(work_cycles>max_cycles) max_cycles=work_cycles;
            work_cycles=0;
        end
        was_busy=dut.busy;
        if(deadline) begin $display("FAIL full-resolution analysis missed deadline");failures=failures+1;$finish;end
    end
    initial begin
        repeat(5) @(negedge clk);rst=1;
        for(f=0;f<4;f=f+1) begin
            for(py=0;py<635;py=py+1) begin
                for(px=0;px<1344;px=px+1) begin
                    @(negedge clk);de=px<W&&py<H;fs=px==0&&py==0;fe=px==W-1&&py==H-1;
                    x=px;y=py;rgb=de?pixel(px,py):0;
                end
            end
        end
        @(negedge clk);de=0;fs=0;fe=0;
        if(!analysis||overflow||valid!=4'b1111||frame_number<3) begin $display("FAIL fullframe confirmed 4-target result");failures=failures+1;end
        if(max_cycles>=853440) begin $display("FAIL fullframe cycle budget");failures=failures+1;end
        if(failures==0) $display("PASS vision_objects full 1024x600 continuous video max_analysis_cycles=%0d",max_cycles);
        $finish;
    end
endmodule
