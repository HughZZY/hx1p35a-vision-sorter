//========================================================================
// tb_morphology.v  --  二值形态学（开-闭-开）黄金对照 testbench
// 读入 input_binary.hex（每像素 0/1），逐像素驱动，输出 rtl_morph.hex。
// 6 级 3x3 流水约 6 拍延迟，比对时由 golden_adv.py 做 2D 偏移搜索。
//========================================================================
`timescale 1ns/1ps

module tb_morphology;

    parameter IMG_W = 32;
    parameter IMG_H = 24;
    parameter N     = IMG_W * IMG_H;

    reg        clk, rst_n, de, frame_start;
    reg        mask_in;
    wire       mask_out;

    morphology #(.IMG_W(IMG_W), .IMG_H(IMG_H)) u_dut (
        .I_clk(clk), .I_rst_n(rst_n), .I_de(de),
        .I_frame_start(frame_start),
        .I_mask(mask_in), .O_mask(mask_out)
    );

    reg [0:0]  mem [0:N-1];
    integer    fout, i;

    initial clk = 0;
    always #5 clk = ~clk;

    initial begin
        rst_n = 0; de = 0; frame_start = 0; mask_in = 0;
        $readmemh("data/input_binary.hex", mem);
        fout = $fopen("data/rtl_morph.hex", "w");

        #20 rst_n = 1;
        #20;

        // 第 1 帧：初始化行缓存与 6 级流水（丢弃输出），帧首置 frame_start
        de = 1;
        frame_start = 1;  mask_in = mem[0][0];
        @(posedge clk);  #1;  frame_start = 0;
        for (i = 1; i < N; i = i + 1) begin
            mask_in = mem[i][0];
            @(posedge clk);
        end

        // 第 2 帧：采集输出，帧首再次置 frame_start
        frame_start = 1;  mask_in = mem[0][0];
        @(posedge clk);  #1;  frame_start = 0;
        for (i = 1; i < N; i = i + 1) begin
            mask_in = mem[i][0];
            @(posedge clk);
            #1;
            $fwrite(fout, "%0d\n", mask_out);
        end

        // 冲尾部，保证末级流水排空
        de = 0;
        repeat (16) begin
            @(posedge clk);
            #1;
            $fwrite(fout, "%0d\n", mask_out);
        end

        $fclose(fout);
        $display("tb_morphology done: %0d pixels", N);
        $stop;
    end

endmodule