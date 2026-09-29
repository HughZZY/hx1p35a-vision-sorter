`timescale 1ns/1ps
module threshold #(parameter logic [7:0] THRESHOLD = 8'd50) (
    input logic clk, input logic rst, input logic in_valid, input logic in_sof,
    input logic in_eol, input logic in_eof, input logic [7:0] in_gray,
    output logic out_valid, output logic out_sof, output logic out_eol,
    output logic out_eof, output logic out_pixel
);
    always_ff @(posedge clk) begin
        if (rst) begin
            out_valid <= 0; out_sof <= 0; out_eol <= 0; out_eof <= 0; out_pixel <= 0;
        end else begin
            out_valid <= in_valid; out_sof <= in_sof & in_valid; out_eol <= in_eol & in_valid;
            out_eof <= in_eof & in_valid; out_pixel <= (in_gray >= THRESHOLD);
        end
    end
endmodule
