// Restoring unsigned divider: one quotient bit per clock, bounded latency.
// Only the denominator-width subtractor is on the combinational path.
module vision_unsigned_divider #(
    parameter integer NUM_W=80,
    parameter integer DEN_W=32
)(
    input wire I_clk,I_rst_n,I_start,
    input wire [NUM_W-1:0] I_numerator,
    input wire [DEN_W-1:0] I_denominator,
    output reg O_busy,O_done,O_zero,
    output reg [NUM_W-1:0] O_quotient
);
    reg [NUM_W-1:0] work;
    reg [DEN_W-1:0] denominator;
    reg [DEN_W:0] remainder;
    reg [15:0] remaining;
    wire [DEN_W:0] trial={remainder[DEN_W-1:0],work[NUM_W-1]};
    wire ge=trial>={1'b0,denominator};
    wire [NUM_W-1:0] next_work={work[NUM_W-2:0],ge};
    always @(posedge I_clk or negedge I_rst_n) begin
        if(!I_rst_n) begin
            work<=0; denominator<=0; remainder<=0; remaining<=0;
            O_busy<=0; O_done<=0; O_zero<=0; O_quotient<=0;
        end else begin
            O_done<=0;
            if(I_start&&!O_busy) begin
                work<=I_numerator; denominator<=I_denominator;
                remainder<=0; remaining<=NUM_W; O_zero<=I_denominator==0;
                if(I_denominator==0) begin O_quotient<=0; O_done<=1; end
                else O_busy<=1;
            end else if(O_busy) begin
                remainder<=ge ? trial-{1'b0,denominator} : trial;
                work<=next_work; remaining<=remaining-1'b1;
                if(remaining==1) begin O_busy<=0; O_done<=1; O_quotient<=next_work; end
            end
        end
    end
endmodule
