// HX1P35A C12, PNP driver: logic 1 is silent. 200 ms on / 800 ms off.
module vision_buzzer #(parameter integer CLK_HZ=52002000)(
    input wire I_clk,I_rst_n,I_alarm,
    output wire O_buzzer
);
    reg [31:0] envelope,carrier;
    reg phase;
    always @(posedge I_clk or negedge I_rst_n) begin
        if(!I_rst_n) begin envelope<=0;carrier<=0;phase<=1;end
        else if(!I_alarm) begin envelope<=0;carrier<=0;phase<=1;end
        else begin
            envelope<=envelope==CLK_HZ-1 ? 0 : envelope+1'b1;
            if(carrier==CLK_HZ/4000-1) begin carrier<=0;phase<=~phase;end
            else carrier<=carrier+1'b1;
        end
    end
    assign O_buzzer=I_alarm && envelope<CLK_HZ/5 ? phase : 1'b1;
endmodule
