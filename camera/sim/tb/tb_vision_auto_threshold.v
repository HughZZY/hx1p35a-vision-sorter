`timescale 1ns/1ps
module tb_vision_auto_threshold;
    reg clk=0;always #5 clk=~clk;
    reg rst=0,de=0,fs=0;reg[7:0] x=0,y=0,gray=0;
    wire[7:0] otsu,iterative;wire valid,timeout;
    reg[7:0] pixels[0:1535];reg[15:0] expected[0:7];
    reg[7:0] old_o,old_i;
    integer c,px,py,failures=0,watchdog,sample_index;
    vision_auto_threshold #(.COORD_W(8),.IMG_W(64),.IMG_H(48),.ROI_X0(0),.ROI_Y0(0),.ROI_X1(63),.ROI_Y1(47)) dut(
        .I_clk(clk),.I_rst_n(rst),.I_de(de),.I_frame_start(fs),.I_x(x),.I_y(y),.I_gray(gray),
        .O_otsu(otsu),.O_iterative(iterative),.O_valid(valid),.O_timeout(timeout));
    task check;input ok;input[799:0] label_text;
        begin if(!ok)begin $display("FAIL threshold %0s case=%0d Otsu=%0d iterative=%0d",label_text,c,otsu,iterative);failures=failures+1;end end
    endtask
    task wait_idle;
        begin
            watchdog=0;
            while(dut.state!=1&&watchdog<100000)begin @(negedge clk);watchdog=watchdog+1;end
            check(watchdog<100000,"bounded analysis completion");
        end
    endtask
    task boundary;
        begin @(negedge clk);fs=1;de=0;@(negedge clk);fs=0;end
    endtask
    initial begin
        $readmemh("data/threshold_validation/samples.hex",pixels);
        $readmemh("data/threshold_validation/expected.hex",expected);
        repeat(5)@(negedge clk);rst=1;wait_idle;
        for(c=0;c<8;c=c+1)begin
            old_o=otsu;old_i=iterative;
            for(py=0;py<48;py=py+1)begin
                for(px=0;px<64;px=px+1)begin
                    @(negedge clk);x=px;y=py;fs=px==0&&py==0;de=c!=6;
                    sample_index=c*192+(py/4)*16+px/4;gray=pixels[sample_index];
                end
                @(negedge clk);fs=0;de=0;repeat(4)@(negedge clk);
            end
            check(otsu==old_o&&iterative==old_i,"no midframe threshold changes");
            if(c!=6)check(dut.sample_count==192,"including first sampled pixel");
            else check(dut.sample_count==0,"empty frame has no samples");
            boundary;wait_idle;
            check(otsu==old_o&&iterative==old_i,"computed thresholds wait for frame boundary");
            boundary;
            check({otsu,iterative}==expected[c],"integer Otsu and intermeans golden");
            check(valid,"valid committed threshold retained for empty/constant frame");
            check(!timeout,"normal frame no timeout");
            $display("THRESHOLD case=%0d Otsu=%0d iterative=%0d",c,otsu,iterative);
            wait_idle;
        end
        // Retain committed thresholds on an analysis deadline, then recover.
        old_o=otsu;old_i=iterative;
        @(negedge clk);fs=1;de=1;x=0;y=0;gray=0;
        @(negedge clk);fs=0;de=0;repeat(4)@(negedge clk);
        x=4;y=0;de=1;gray=255;@(negedge clk);de=0;repeat(4)@(negedge clk);
        boundary;repeat(8)@(negedge clk);boundary;
        check(timeout&&otsu==old_o&&iterative==old_i,"timeout holds last committed result");
        wait_idle;
        // Four 4x4 samples; the final sample immediately precedes frame start.
        @(negedge clk);fs=1;de=1;x=0;y=0;gray=10;
        @(negedge clk);fs=0;de=0;repeat(4)@(negedge clk);
        x=4;y=0;de=1;gray=10;@(negedge clk);de=0;repeat(4)@(negedge clk);
        x=0;y=4;de=1;gray=200;@(negedge clk);de=0;repeat(4)@(negedge clk);
        x=4;y=4;de=1;gray=200;
        @(negedge clk);fs=1;de=0;@(negedge clk);fs=0;
        wait_idle;boundary;
        check(otsu==10&&iterative==105&&!timeout,"last pending histogram update and recovery");
        if(failures==0)$display("PASS vision_auto_threshold golden and boundary tests");
        else $display("FAIL vision_auto_threshold failures=%0d",failures);
        $finish;
    end
endmodule
