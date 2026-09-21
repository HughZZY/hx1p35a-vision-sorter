//========================================================================
// tb_morphology.v  --  二值形态学（开-闭-开）黄金对照 testbench
// 读入 input_binary.hex（每像素 0/1），逐像素驱动，输出 rtl_morph.hex。
// 输出由 O_de/O_frame_start 标记，第二帧完整收集 N 个有效像素。
//========================================================================
`timescale 1ns/1ps

module tb_morphology;

    parameter IMG_W = 32;
    parameter IMG_H = 24;
    parameter N     = IMG_W * IMG_H;

    reg        clk, rst_n, de, frame_start;
    reg        mask_in;
    wire       mask_out;
    wire       out_de;
    wire       out_frame_start;

    morphology #(.IMG_W(IMG_W), .IMG_H(IMG_H)) u_dut (
        .I_clk(clk), .I_rst_n(rst_n), .I_de(de),
        .I_frame_start(frame_start),
        .I_mask(mask_in), .O_mask(mask_out),
        .O_de(out_de), .O_frame_start(out_frame_start)
    );

    reg [0:0]  mem [0:N-1];
    integer    fout, i;
    integer    out_frame, out_count;

    task capture_output;
        begin
            if (out_de && out_frame_start)
                out_frame = out_frame + 1;
            if (out_de && (out_frame == 2) && (out_count < N)) begin
                $fwrite(fout, "%0d\n", mask_out);
                out_count = out_count + 1;
            end
        end
    endtask

    initial clk = 0;
    always #5 clk = ~clk;

    initial begin
        rst_n = 0; de = 0; frame_start = 0; mask_in = 0;
        $readmemh("data/input_binary.hex", mem);
        fout = $fopen("data/rtl_morph.hex", "w");
        out_frame = 0;
        out_count = 0;

        #20 rst_n = 1;
        #20;

        // 第 1 帧：初始化行缓存与 6 级流水（丢弃输出），帧首置 frame_start
        de = 1;
        frame_start = 1;  mask_in = mem[0][0];
        @(posedge clk);  #1;  capture_output; frame_start = 0;
        for (i = 1; i < N; i = i + 1) begin
            mask_in = mem[i][0];
            @(posedge clk); #1; capture_output;
        end

        // 第 2 帧：采集输出，帧首再次置 frame_start
        frame_start = 1;  mask_in = mem[0][0];
        @(posedge clk);  #1;  capture_output; frame_start = 0;
        for (i = 1; i < N; i = i + 1) begin
            mask_in = mem[i][0];
            @(posedge clk);
            #1; capture_output;
        end

        // 冲尾部，保证末级流水排空
        de = 0;
        repeat (32) begin
            @(posedge clk);
            #1; capture_output;
        end

        $fclose(fout);
        $display("tb_morphology done: collected %0d/%0d pixels in frame %0d",
                 out_count, N, out_frame);
        if (out_count != N)
            $fatal(1, "tb_morphology did not collect a complete output frame");
        $stop;
    end

endmodule
