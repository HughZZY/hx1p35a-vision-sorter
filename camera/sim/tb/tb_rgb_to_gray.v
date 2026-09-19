//========================================================================
// tb_rgb_to_gray.v  --  rgb_to_gray 黄金对照 testbench
// 读入 input_rgb.hex（24bit hex 每行一个，R 在高 8bit），逐像素驱动，
// 输出写回 rtl_gray.hex 供 golden_check.py 比对。
//
// 驱动协议：rgb_to_gray 输出 O_gray 滞后输入一拍。每像素固定 2 拍：
//   拍1 锁存输入（组合在 posedge 采样），拍2 O_gray 更新后读出。
// de 全程拉高（连续像素流）。
//========================================================================
`timescale 1ns/1ps

module tb_rgb_to_gray;

    parameter IM_W = 32;
    parameter IM_H = 24;
    parameter N    = IM_W * IM_H;

    reg        clk;
    reg        rst_n;
    reg        de;
    reg [7:0]  r, g, b;
    wire [7:0] gray;

    rgb_to_gray u_dut (
        .I_clk  (clk),
        .I_rst_n(rst_n),
        .I_de   (de),
        .I_r    (r),
        .I_g    (g),
        .I_b    (b),
        .O_gray (gray)
    );

    reg [23:0] mem [0:N-1];
    reg [7:0]  gray_cap;
    integer fout, i;

    initial clk = 0;
    always #5 clk = ~clk;

    initial begin
        rst_n = 0; de = 0; r = 0; g = 0; b = 0;
        $readmemh("data/input_rgb.hex", mem);
        fout = $fopen("data/rtl_gray.hex", "w");

        #20 rst_n = 1;
        #20;
        de = 1;

        for (i = 0; i < N; i = i + 1) begin
            r = mem[i][23:16];
            g = mem[i][15:8];
            b = mem[i][7:0];
            @(posedge clk);   // 拍1：采样当前输入
            gray_cap = gray;  // 锁存上一拍的输出（阻塞捕获）
            #1;
            @(posedge clk);   // 拍2：O_gray 已更新为当前输入的结果
            gray_cap = gray;
            #1;
            $fwrite(fout, "%02X\n", gray_cap);
        end
        de = 0;

        #40;
        $fclose(fout);
        $display("tb_rgb_to_gray done: %0d pixels", N);
        $stop;
    end

endmodule