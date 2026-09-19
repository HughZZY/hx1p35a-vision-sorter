//========================================================================
// tb_sobel_edge.v  --  sobel_edge 黄金对照 testbench
// 读入 input_gray.hex（8bit 灰度，逐像素），按 IMG_W x IMG_H 逐帧驱动，
// 输出 rtl_sobel.hex（O_edge）。
//
// sobel_edge 输出延迟 1 拍，且窗口中心对应 (x-1,y-1)。golden_check.py 做
// 坐标对齐 + 内部区域比对（边界 2 像素以内屏蔽）。
//========================================================================
`timescale 1ns/1ps

module tb_sobel_edge;

    parameter IMG_W = 32;
    parameter IMG_H = 24;
    parameter N     = IMG_W * IMG_H;

    reg        clk;
    reg        rst_n;
    reg        de;
    reg        frame_start;
    reg [7:0]  gray_in;
    wire [7:0] edge_out;
    wire [9:0] mag;

    sobel_edge #(
        .DATA_W(8), .IMG_W(IMG_W), .IMG_H(IMG_H)
    ) u_dut (
        .I_clk(clk), .I_rst_n(rst_n), .I_de(de),
        .I_frame_start(frame_start),
        .I_gray(gray_in),
        .I_threshold(10'd120),
        .O_edge(edge_out), .O_mag(mag)
    );

    reg [7:0]  mem [0:N-1];
    reg [7:0]  edge_cap;
    integer fout, i;

    initial clk = 0;
    always #5 clk = ~clk;

    initial begin
        rst_n = 0; de = 0; frame_start = 0; gray_in = 0;
        $readmemh("data/input_gray.hex", mem);
        fout = $fopen("data/rtl_sobel.hex", "w");

        #20 rst_n = 1;
        #20;

        // 第 1 帧：初始化流水线（丢弃输出），模拟真实连续视频中已有历史
        de = 1;
        for (i = 0; i < N; i = i + 1) begin
            gray_in = mem[i];
            @(posedge clk);
        end

        // 第 2 帧：采集输出（此时行缓存已充满，无 X 垃圾）
        for (i = 0; i < N; i = i + 1) begin
            gray_in = mem[i];
            @(posedge clk);
            edge_cap = edge_out;
            #1;
            $fwrite(fout, "%02X\n", edge_cap);
        end

        // 冲尾部
        de = 0;
        @(posedge clk);
        edge_cap = edge_out;
        #1;
        $fwrite(fout, "%02X\n", edge_cap);

        #40;
        $fclose(fout);
        $display("tb_sobel_edge done");
        $stop;
    end

endmodule