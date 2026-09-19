`timescale 1ns/1ps
// 快速 smoke test：color_seg 的颜色判据 + binary_threshold
module tb_smoke;

    reg clk, rst_n;
    // color_seg
    reg [7:0] cr, cg, cb;
    wire cred, cgreen, cblue, chit;
    wire [1:0] ccolor;
    // binary
    reg de; reg [7:0] gray; reg [7:0] thr; reg roi_en, inv;
    reg [10:0] bx, by;
    wire [7:0] bin;

    color_seg u_cs(.I_r(cr),.I_g(cg),.I_b(cb),
                   .O_red(cred),.O_green(cgreen),.O_blue(cblue),
                   .O_hit(chit),.O_color(ccolor));

    binary_threshold #(.X0(0),.Y0(0),.X1(1023),.Y1(599))
        u_bt(.I_clk(clk),.I_rst_n(rst_n),.I_de(de),.I_x(bx),.I_y(by),
             .I_gray(gray),.I_threshold(thr),.I_roi_en(roi_en),.I_invert(inv),
             .O_binary(bin));

    initial clk=0; always #5 clk=~clk;

    integer err;
    task check(input a, input b, input [255:0] name);
        begin
            if (a !== b) begin
                $display("FAIL %0s: got %0b expect %0b", name, a, b);
                err = err + 1;
            end
        end
    endtask

    initial begin
        err = 0; rst_n=0; de=0; roi_en=0; inv=0; bx=0; by=0; gray=0; thr=0;
        #20 rst_n=1; #10;

        // color_seg 测试
        cr=200; cg=60; cb=60;  #10;  // 红：R-G=140>40, R-B=140>40
        check(cred, 1'b1, "red"); check(chit, 1'b1, "red hit");
        cr=40; cg=200; cb=40;  #10;  // 绿：G-R=160>30, G-B=160>30
        check(cgreen, 1'b1, "green");
        cr=40; cg=40; cb=200;  #10;  // 蓝：B-R=160>40, B-G=160>30
        check(cblue, 1'b1, "blue");
        cr=100; cg=100; cb=100;#10;  // 灰：无
        check(chit, 1'b0, "gray no hit");

        // binary_threshold 测试
        gray=100; thr=50; de=1; @(posedge clk); #1;   // 100>=50 -> 255
        check(bin, 8'd255, "bin bright");
        gray=10; de=1; @(posedge clk); #1;            // 10<50 -> 0
        check(bin, 8'd0, "bin dark");
        de=0;

        if (err == 0) $display("SMOKE PASS");
        else $display("SMOKE FAIL: %0d errors", err);
        $stop;
    end

endmodule