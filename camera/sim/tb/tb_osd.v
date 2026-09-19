//========================================================================
// tb_osd.v  --  osd_mixer 黄金对照 testbench
// 读入 input_rgb.hex（24bit 每像素），驱动像素流 + 坐标 + 固定叠加配置，
// 输出 rtl_osd.hex（%06X）。
// 配置与 golden_adv.py 一致：box0=(2,2,10,8)、cross0=(24,6)、line_x=16。
//========================================================================
`timescale 1ns/1ps

module tb_osd;

    parameter IMG_W   = 32;
    parameter IMG_H   = 24;
    parameter N       = IMG_W * IMG_H;
    parameter COORD_W = 11;

    reg                 clk, rst_n, de;
    reg  [COORD_W-1:0]  x, y;
    reg  [23:0]         pix;

    reg  [COORD_W-1:0]  bx0, by0, bx1, by1;
    reg  [3:0]          box_vld;
    reg  [COORD_W-1:0]  cx0, cy0;
    reg  [3:0]          cross_vld;
    reg  [COORD_W-1:0]  line_x;
    reg                 line_en;

    wire [23:0]         opix;
    wire [COORD_W-1:0]  zero = 0;

    osd_mixer #(.IMG_W(IMG_W), .IMG_H(IMG_H), .COORD_W(COORD_W)) u_dut (
        .I_clk(clk), .I_rst_n(rst_n), .I_de(de),
        .I_x(x), .I_y(y), .I_pix(pix),
        .I_box0_x0(bx0), .I_box0_y0(by0), .I_box0_x1(bx1), .I_box0_y1(by1),
        .I_box1_x0(zero), .I_box1_y0(zero), .I_box1_x1(zero), .I_box1_y1(zero),
        .I_box2_x0(zero), .I_box2_y0(zero), .I_box2_x1(zero), .I_box2_y1(zero),
        .I_box3_x0(zero), .I_box3_y0(zero), .I_box3_x1(zero), .I_box3_y1(zero),
        .I_box_vld(box_vld),
        .I_cross0_x(cx0), .I_cross0_y(cy0),
        .I_cross1_x(zero), .I_cross1_y(zero),
        .I_cross2_x(zero), .I_cross2_y(zero),
        .I_cross3_x(zero), .I_cross3_y(zero),
        .I_cross_vld(cross_vld),
        .I_line_x(line_x), .I_line_en(line_en),
        .O_pix(opix)
    );

    reg [23:0] mem [0:N-1];
    integer    fout, i;

    initial clk = 0;
    always #5 clk = ~clk;

    initial begin
        rst_n = 0; de = 0; pix = 0; x = 0; y = 0;
        bx0 = 2; by0 = 2; bx1 = 10; by1 = 8;
        box_vld = 4'b0001;
        cx0 = 24; cy0 = 6;
        cross_vld = 4'b0001;
        line_x = 16; line_en = 1;

        $readmemh("data/input_rgb.hex", mem);
        fout = $fopen("data/rtl_osd.hex", "w");

        #20 rst_n = 1;
        #20;

        de = 1;
        for (i = 0; i < N; i = i + 1) begin
            pix = mem[i];
            x = i % IMG_W;
            y = i / IMG_W;
            @(posedge clk);   // 拍1：输入锁存，O_pix 拍末更新
            #1;
            @(posedge clk);   // 拍2：读 O_pix
            #1;
            $fwrite(fout, "%06X\n", opix);
        end
        de = 0;

        $fclose(fout);
        $display("tb_osd done: %0d pixels", N);
        $stop;
    end

endmodule