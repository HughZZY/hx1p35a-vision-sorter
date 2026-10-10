//========================================================================
// line_buffer_3x3.v  --  3x3 邻域窗口生成（供 Sobel / 形态学使用）
//
// 采用"两段行移位寄存器 + 3 列滑动寄存器"的教科书式结构，无 RAM 读写
// 冒险，坐标语义完全确定。综合器会把大移位寄存链映射为 BRAM/Dis-RAM。
//
// 数据路径（每个像素 I_pix 在 I_de 有效时前进一拍）：
//
//   I_pix ──┬─► [列滑动: z2->z1->z0] ──► 行2 窗口 (p20,p21,p22)
//           │
//           └─► [行缓冲1: 延迟 LINE_WORDS 拍] ──► [列滑动] ──► 行1 (p10,p11,p12)
//                   │
//                   └─► [行缓冲2: 再延迟 LINE_WORDS 拍] ──► [列滑动] ──► 行0 (p00,p01,p02)
//
// 输出语义：当 I_pix = 图像 (x, y) 处像素时，
//   p11 = (x,   y-1)   <-- Sobel 中心（延迟 1 行 + 2 拍）
//   p12 = (x,   y)     （当前像素经 1 拍后出现在中心列右邻）
//   行2 = 当前行(y)，行1 = y-1，行0 = y-2
//   列：*1 = 当前列 x，*0 = x-1，*2 = x+1（由滑动寄存器方向决定，见下）
//
// 列方向说明：z2->z1->z0 右移，z2 是最新进入的像素。因此对同一行，
//   z2 = 最新 = 列 x，z1 = x-1，z0 = x-2。
//   本模块以 z1 为"中心列"（= 上一拍的输入像素），输出一个已结算的
//   3 列窗口：O_*1 = z1（中心），O_*0 = z0（左），O_*2 = z2（右=最新）。
//
// 使用者约定（BORDER_REPLICATE）：顶层喂入像素流时在图像四边各复制一行
// 边缘像素，使中心像素覆盖 0..W-1 / 0..H-1 全范围；见 sim/scripts/README。
//========================================================================

module line_buffer_3x3 #(
    parameter integer DATA_W     = 8,        // 像素位宽
    parameter integer LINE_WORDS = 1024      // 每行字数（= 图像行宽）
)(
    input  wire              I_clk,
    input  wire              I_rst_n,
    input  wire              I_de,
    input  wire [DATA_W-1:0] I_pix,
    output wire [DATA_W-1:0] O_p00, O_p01, O_p02,
    output wire [DATA_W-1:0] O_p10, O_p11, O_p12,
    output wire [DATA_W-1:0] O_p20, O_p21, O_p22
);

    //---------------------- 行移位寄存器缓冲 ------------------------------
    // 两段行缓冲，每段延迟 LINE_WORDS 拍。
    reg [DATA_W-1:0] linebuf1 [0:LINE_WORDS-1];
    reg [DATA_W-1:0] linebuf2 [0:LINE_WORDS-1];

    reg [10:0] wptr;                       // 行缓冲写指针（0..LINE_WORDS-1）

    // 行缓冲：入口 I_pix，逐拍流水到 linebuf1/2
    reg [DATA_W-1:0] dly1;                 // linebuf1 的移位输入端
    reg [DATA_W-1:0] dly2;                 // linebuf2 的移位输入端
    reg [DATA_W-1:0] row2_in;              // 当前行（实时，无延迟）

    always @(posedge I_clk or negedge I_rst_n) begin
        if (!I_rst_n)
            wptr <= 11'd0;
        else if (I_de)
            wptr <= (wptr == LINE_WORDS-1) ? 11'd0 : wptr + 11'd1;
    end

    always @(posedge I_clk) begin
        if (I_de) begin
            // linebuf2 存放"最老一行"：从 linebuf1 读出的值推入 linebuf2
            linebuf2[wptr] <= linebuf1[wptr];       // linebuf1 旧值 = 前一个像素行
            // linebuf1 存放"当前行的上一行"：实时像素推入
            linebuf1[wptr] <= I_pix;
        end
    end

    // 各行的输出：行缓冲读指针同 wptr（读旧值 = 该地址上一次写入 = 上一行同列）
    // 这里以"写前读旧值"得到上一行/上上行同列像素：
    reg [DATA_W-1:0] row1_c;   // 上上行同列（延2行）
    reg [DATA_W-1:0] row2_c;   // 上一行同列（延1行）

    always @(posedge I_clk) begin
        if (I_de) begin
            row1_c <= linebuf1[wptr];     // linebuf1 旧值 = 上一行同列
            row2_c <= linebuf2[wptr];     // linebuf2 旧值 = 上上行同列
        end
    end

    //---------------------- 3 列滑动寄存器 --------------------------------
    // 每个像素行一条 3 深移位链。z2 最新，z1 中心，z0 最旧（左）。
    reg [DATA_W-1:0] r0z0, r0z1, r0z2;   // 行0（上上行）
    reg [DATA_W-1:0] r1z0, r1z1, r1z2;   // 行1（上一行）
    reg [DATA_W-1:0] r2z0, r2z1, r2z2;   // 行2（当前行）

    always @(posedge I_clk or negedge I_rst_n) begin
        if (!I_rst_n) begin
            r0z0<=0; r0z1<=0; r0z2<=0;
            r1z0<=0; r1z1<=0; r1z2<=0;
            r2z0<=0; r2z1<=0; r2z2<=0;
        end
        else if (I_de) begin
            // 行2（当前行）：实时像素直接进链
            r2z2 <= I_pix;  r2z1 <= r2z2;  r2z0 <= r2z1;
            // 行1（上一行）：row1_c 进链
            r1z2 <= row1_c; r1z1 <= r1z2; r1z0 <= r1z1;
            // 行0（上上行）：row2_c 进链
            r0z2 <= row2_c; r0z1 <= r0z2; r0z0 <= r0z1;
        end
    end

    // 输出映射：中心列 = z1（= 上一拍输入），左 = z0（更早），右 = z2（最新）
    assign O_p00 = r0z0; assign O_p01 = r0z1; assign O_p02 = r0z2;
    assign O_p10 = r1z0; assign O_p11 = r1z1; assign O_p12 = r1z2;
    assign O_p20 = r2z0; assign O_p21 = r2z1; assign O_p22 = r2z2;

endmodule