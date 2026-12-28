// Exact CYCLES-clock delay. All clocks advance, including video blanking.
// CYCLES=0 is combinational. RAM is never reset; the warm-up guard masks
// its undefined contents until CYCLES input samples have been captured.
module vision_delay #(
    parameter integer WIDTH = 8,
    parameter integer CYCLES = 1
)(
    input wire I_clk,
    input wire I_rst_n,
    input wire [WIDTH-1:0] I_data,
    output wire [WIDTH-1:0] O_data
);
    function integer clog2;
        input integer value;
        integer v;
        begin
            v = value - 1;
            clog2 = 0;
            while (v > 0) begin clog2 = clog2 + 1; v = v >> 1; end
            if (clog2 < 1) clog2 = 1;
        end
    endfunction
    generate
        if (CYCLES == 0) begin : g_wire
            assign O_data = I_data;
        end else if (CYCLES == 1) begin : g_reg
            reg [WIDTH-1:0] data_r;
            always @(posedge I_clk or negedge I_rst_n)
                if (!I_rst_n) data_r <= 0;
                else data_r <= I_data;
            assign O_data = data_r;
        end else begin : g_ram
            // The synchronous read register contributes the last cycle.
            localparam integer DEPTH = CYCLES - 1;
            localparam integer PW = clog2(DEPTH);
            localparam integer CW = clog2(CYCLES + 1);
            reg [WIDTH-1:0] memory [0:DEPTH-1];
            reg [PW-1:0] ptr;
            reg [CW-1:0] filled;
            reg [WIDTH-1:0] read_data;
            always @(posedge I_clk) begin
                if (I_rst_n) begin
                    read_data <= memory[ptr];
                    memory[ptr] <= I_data;
                end
            end
            always @(posedge I_clk or negedge I_rst_n) begin
                if (!I_rst_n) begin ptr <= 0; filled <= 0; end
                else begin
                    ptr <= (ptr == DEPTH-1) ? 0 : ptr + 1'b1;
                    if (filled < CYCLES) filled <= filled + 1'b1;
                end
            end
            assign O_data = (filled == CYCLES) ? read_data : {WIDTH{1'b0}};
        end
    endgenerate
endmodule
