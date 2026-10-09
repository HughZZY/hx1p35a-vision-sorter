// HX1P35A C12, PNP driver: logic 1 is silent; SW5 must be connected.
// The detector supplies a five-frame-qualified alarm. 200 ms on / 800 ms off.
module vision_buzzer #(parameter integer CLK_HZ=52002000)(
    input wire I_clk,I_rst_n,I_alarm,
    output wire O_buzzer
);
    localparam integer ENVELOPE_W=$clog2(CLK_HZ)>0?$clog2(CLK_HZ):1;
    localparam integer CARRIER_HALF=CLK_HZ/8000>0?CLK_HZ/8000:1;
    localparam integer CARRIER_W=$clog2(CARRIER_HALF)>0?$clog2(CARRIER_HALF):1;
    reg [ENVELOPE_W-1:0] envelope;
    reg [CARRIER_W-1:0] carrier;
    reg phase;
    always @(posedge I_clk or negedge I_rst_n) begin
        if(!I_rst_n) begin envelope<=0;carrier<=0;phase<=1;end
        else if(!I_alarm) begin envelope<=0;carrier<=0;phase<=1;end
        else begin
            envelope<=envelope==CLK_HZ-1 ? 0 : envelope+1'b1;
            if(carrier==CARRIER_HALF-1) begin carrier<=0;phase<=~phase;end
            else carrier<=carrier+1'b1;
        end
    end
    assign O_buzzer=I_alarm && envelope<CLK_HZ/5 ? phase : 1'b1;
endmodule
