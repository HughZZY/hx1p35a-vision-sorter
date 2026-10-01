`timescale 1ns/1ps
module tb_vision_auto_threshold_fullframe;
    reg clk=0;always #5 clk=~clk;
    reg rst=0,de=0,fs=0;reg[10:0] x=0,y=0;reg[7:0] gray=0;
    wire[7:0] otsu,iterative;wire valid,timeout;
    integer px,py,watchdog,failures=0;
    vision_auto_threshold #(.ROI_X0(0),.ROI_Y0(0),.ROI_X1(1023),.ROI_Y1(599)) dut(
        .I_clk(clk),.I_rst_n(rst),.I_de(de),.I_frame_start(fs),.I_x(x),.I_y(y),.I_gray(gray),
        .O_otsu(otsu),.O_iterative(iterative),.O_valid(valid),.O_timeout(timeout));
    task boundary;
        begin @(negedge clk);fs=1;de=0;@(negedge clk);fs=0;end
    endtask
    task check;input ok;input[799:0] label_text;
        begin if(!ok)begin $display("FAIL threshold fullframe %0s",label_text);failures=failures+1;end end
    endtask
    initial begin
        repeat(5)@(negedge clk);rst=1;repeat(260)@(negedge clk);
        for(py=0;py<600;py=py+1)begin
            for(px=0;px<1344;px=px+1)begin
                @(negedge clk);x=px;y=py;fs=px==0&&py==0;de=px<1024;gray=px<512?17:239;
            end
        end
        @(negedge clk);fs=0;de=0;
        check(dut.sample_count==38400&&dut.sample_sum==4915200,"38400 samples and 24-bit luminance sum");
        boundary;watchdog=0;
        while(dut.state!=1&&watchdog<50000)begin @(negedge clk);watchdog=watchdog+1;end
        check(watchdog<50000,"full-size histogram analysis cycle budget");
        check(otsu==96&&iterative==96&&!valid,"thresholds await boundary");
        boundary;
        check(otsu==17&&iterative==128&&valid&&!timeout,"large Otsu products and intermeans match exact two-peak golden");
        if(failures==0)$display("PASS vision_auto_threshold fullframe samples=38400 analysis_cycles=%0d",watchdog);
        $finish;
    end
endmodule
