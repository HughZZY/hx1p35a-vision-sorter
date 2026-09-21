//========================================================================
// morphology.v -- binary morphology: OPEN -> CLOSE -> OPEN.
//
// Each 3x3 stage keeps its pixel stream, valid and frame-start signals in
// the same pipeline.  The output value is the window centered at (x-1,y-1)
// for the preceding input pixel; invalid border centers are zero-filled.
//========================================================================

module morphology #(
    parameter integer IMG_W = 1024,
    parameter integer IMG_H = 600
)(
    input  wire I_clk,
    input  wire I_rst_n,
    input  wire I_de,
    input  wire I_frame_start,
    input  wire I_mask,
    output wire O_mask,
    output wire O_de,
    output wire O_frame_start
);

    localparam integer N_STAGE = 6;

    wire stage_mask [0:N_STAGE];
    wire stage_de   [0:N_STAGE];
    wire stage_fs   [0:N_STAGE];

    assign stage_mask[0] = I_mask;
    assign stage_de[0]   = I_de;
    assign stage_fs[0]   = I_frame_start;

    genvar s;
    generate
        for (s = 0; s < N_STAGE; s = s + 1) begin : gen_stage
            // E,D,D,E,E,D = open, close, open.
            localparam integer STAGE_ERODE =
                (s == 0 || s == 3 || s == 4) ? 1 : 0;

            morph_op_3x3 #(
                .IMG_W(IMG_W), .IMG_H(IMG_H), .OP_ERODE(STAGE_ERODE)
            ) u_stage (
                .I_clk         (I_clk),
                .I_rst_n       (I_rst_n),
                .I_de          (stage_de[s]),
                .I_frame_start (stage_fs[s]),
                .I_mask        (stage_mask[s]),
                .O_mask        (stage_mask[s+1]),
                .O_de          (stage_de[s+1]),
                .O_frame_start (stage_fs[s+1])
            );
        end
    endgenerate

    assign O_mask        = stage_mask[N_STAGE];
    assign O_de          = stage_de[N_STAGE];
    assign O_frame_start = stage_fs[N_STAGE];

endmodule

//------------------------------------------------------------------------
// One streaming 3x3 binary operation.
//------------------------------------------------------------------------
module morph_op_3x3 #(
    parameter integer IMG_W    = 1024,
    parameter integer IMG_H    = 600,
    parameter integer OP_ERODE = 1
)(
    input  wire I_clk,
    input  wire I_rst_n,
    input  wire I_de,
    input  wire I_frame_start,
    input  wire I_mask,
    output reg  O_mask,
    output reg  O_de,
    output reg  O_frame_start
);

    localparam integer XW = 11;
    localparam integer YW = 11;

    reg [XW-1:0] x;
    reg [YW-1:0] y;

    // Reading before the nonblocking write gives the previous and previous-
    // previous row at the current column.
    reg line1 [0:IMG_W-1];
    reg line2 [0:IMG_W-1];

    reg r0c0, r0c1, r0c2;
    reg r1c0, r1c1, r1c2;
    reg r2c0, r2c1, r2c2;

    reg de_dly;
    reg fs_dly;
    reg center_valid_dly;

    wire center_valid = (x >= 2) && (y >= 2) &&
                        (x <= IMG_W-1) && (y <= IMG_H-1);

    wire all9 = r0c0 & r0c1 & r0c2 &
                r1c0 & r1c1 & r1c2 &
                r2c0 & r2c1 & r2c2;
    wire any9 = r0c0 | r0c1 | r0c2 |
                r1c0 | r1c1 | r1c2 |
                r2c0 | r2c1 | r2c2;
    wire window_result = OP_ERODE ? all9 : any9;

    always @(posedge I_clk or negedge I_rst_n) begin
        if (!I_rst_n) begin
            x <= 0;
            y <= 0;
            r0c0 <= 0; r0c1 <= 0; r0c2 <= 0;
            r1c0 <= 0; r1c1 <= 0; r1c2 <= 0;
            r2c0 <= 0; r2c1 <= 0; r2c2 <= 0;
            de_dly <= 0;
            fs_dly <= 0;
            center_valid_dly <= 0;
            O_mask <= 0;
            O_de <= 0;
            O_frame_start <= 0;
        end
        else begin
            // Emit the previous input token.  The window registers already
            // contain the 3x3 neighborhood for that token.
            O_mask <= center_valid_dly ? window_result : 1'b0;
            O_de <= de_dly;
            O_frame_start <= fs_dly;

            if (I_de) begin
                // The old memory value is the previous row at this column.
                line2[x] <= line1[x];
                line1[x] <= I_mask;

                // After this update, c1 is the window center column for
                // center coordinate (x-1,y-1).
                r0c0 <= r0c1;
                r0c1 <= r0c2;
                r0c2 <= line2[x];
                r1c0 <= r1c1;
                r1c1 <= r1c2;
                r1c2 <= line1[x];
                r2c0 <= r2c1;
                r2c1 <= r2c2;
                r2c2 <= I_mask;

                de_dly <= 1'b1;
                fs_dly <= I_frame_start;
                center_valid_dly <= center_valid;

                // I_frame_start accompanies the first pixel.  Process that
                // pixel at coordinate (0,0), then advance to (1,0).
                if (I_frame_start) begin
                    x <= (IMG_W <= 1) ? 0 : 1;
                    y <= 0;
                end
                else if (x == IMG_W-1) begin
                    x <= 0;
                    y <= (y == IMG_H-1) ? 0 : y + 1'b1;
                end
                else begin
                    x <= x + 1'b1;
                end
            end
            else begin
                // Drain one final token after input deasserts.
                de_dly <= 1'b0;
                fs_dly <= 1'b0;
                center_valid_dly <= 1'b0;
            end
        end
    end

endmodule
