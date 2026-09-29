`timescale 1ns/1ps
module rgb_to_gray (
    input logic clk, input logic rst, input logic in_valid, input logic in_sof,
    input logic in_eol, input logic in_eof, input logic [23:0] in_rgb,
    output logic out_valid, output logic out_sof, output logic out_eol,
    output logic out_eof, output logic [7:0] out_gray
);
    logic [7:0] r, g, b;
    logic [15:0] gray_sum;
    always_comb begin
        r = in_rgb[23:16]; g = in_rgb[15:8]; b = in_rgb[7:0];
        gray_sum = r * 8'd77 + g * 8'd150 + b * 8'd29;
    end
    always_ff @(posedge clk) begin
        if (rst) begin
            out_valid <= 0; out_sof <= 0; out_eol <= 0; out_eof <= 0; out_gray <= 0;
        end else begin
            out_valid <= in_valid; out_sof <= in_sof & in_valid; out_eol <= in_eol & in_valid;
            out_eof <= in_eof & in_valid; out_gray <= gray_sum[15:8];
        end
    end
endmodule
