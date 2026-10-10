// SC500CS sequencer. Mode table remains the supplied MiLianKe reference.
module uicfgcs500 #(
    parameter integer CLK_DIV=239,
    parameter integer CTRL_CLK_HZ=24000000,
    parameter integer WRITE_TIMEOUT_CYCLES=CTRL_CLK_HZ/500,
    parameter integer BATCH_TIMEOUT_CYCLES=CTRL_CLK_HZ/50
)(
    input wire I_clk, input wire I_rst_n,
    input wire I_ae_req, input wire [15:0] I_ae, input wire [15:0] I_ag,
    output wire O_cam_scl, inout wire IO_cam_sda,
    output reg O_cfg_done, output reg O_ae_cfg_done,
    output reg O_cfg_error, output reg O_ae_cfg_error, output wire O_ae_busy
);
    localparam BOOT=0, PREP=1, LAUNCH=2, WAIT_WRITE=3, NEXT=4, IDLE=5, FAIL=6;
    reg [2:0] state;
    reg [8:0] index;
    reg [15:0] boot_count;
    reg init_batch, retry_used;
    reg [15:0] ae_snapshot, ag_snapshot;
    reg [23:0] tx_data;
    reg tx_start, tx_reset_n;
    wire tx_busy, tx_done, tx_error;
    reg [31:0] write_timer, batch_timer;
    wire [31:0] init_data, ae_data;
    wire [8:0] init_size, ae_size;
    wire [15:0] gain_value;
    assign O_ae_busy = !init_batch && state!=IDLE && state!=FAIL;
    uics500reg init_rom(.REG_INDEX(index),.REG_DATA(init_data),.REG_SIZE(init_size));
    SC500GainTbl gain_rom(.I_clk(I_clk),.I_rstn(I_rst_n),.I(ag_snapshot[6:0]-7'd16),.O(gain_value));
    uics500regAE ae_rom(.REG_INDEX(index),.REG_DATA(ae_data),.REG_SIZE(ae_size),.I_AE(ae_snapshot),.I_AG(gain_value));
    vision_i2c_write #(.CLK_DIV(CLK_DIV)) writer(
        .I_clk(I_clk),.I_rst_n(I_rst_n && tx_reset_n),.I_start(tx_start),.I_reg_data(tx_data),
        .O_busy(tx_busy),.O_done(tx_done),.O_error(tx_error),.O_scl(O_cam_scl),.IO_sda(IO_cam_sda));
    function [15:0] clamp_ae;
        input [15:0] value;
        begin clamp_ae=value<3 ? 16'd3 : (value>2244 ? 16'd2244:value); end
    endfunction
    function [15:0] clamp_ag;
        input [15:0] value;
        begin clamp_ag=value<16 ? 16'd16 : (value>80 ? 16'd80:value); end
    endfunction
    always @(posedge I_clk or negedge I_rst_n) begin
        if(!I_rst_n) begin
            state<=BOOT; index<=0; boot_count<=0; init_batch<=1; retry_used<=0;
            ae_snapshot<=2244; ag_snapshot<=80; tx_data<=0; tx_start<=0; tx_reset_n<=1;
            write_timer<=0; batch_timer<=0; O_cfg_done<=0; O_ae_cfg_done<=0;
            O_cfg_error<=0; O_ae_cfg_error<=0;
        end else begin
            tx_start<=0; tx_reset_n<=1;
            if(state!=IDLE && state!=BOOT && state!=FAIL && !init_batch) batch_timer<=batch_timer+1'b1;
            case(state)
                BOOT: if(boot_count==16'd255) begin index<=0; state<=PREP; end
                      else boot_count<=boot_count+1'b1;
                PREP: begin tx_data<=init_batch ? init_data[23:0] : ae_data[23:0]; state<=LAUNCH; end
                LAUNCH: begin tx_start<=1; write_timer<=0; state<=WAIT_WRITE; end
                WAIT_WRITE: begin
                    write_timer<=write_timer+1'b1;
                    if(tx_done) begin if(tx_error) state<=FAIL; else state<=NEXT; end
                    else if(write_timer>=WRITE_TIMEOUT_CYCLES-1) begin tx_reset_n<=0; state<=FAIL; end
                end
                NEXT: begin
                    if(index+1 == (init_batch ? init_size : ae_size)) begin
                        index<=0;
                        if(init_batch) begin
                            // Reset the table index before changing ROMs; no 391 default-register writes.
                            init_batch<=0; O_cfg_done<=1; retry_used<=0; batch_timer<=0;
                            ae_snapshot<=2244; ag_snapshot<=80; state<=PREP;
                        end else begin O_ae_cfg_done<=1; state<=IDLE; end
                    end else begin index<=index+1'b1; state<=PREP; end
                end
                IDLE: if(I_ae_req && O_cfg_done) begin
                    ae_snapshot<=clamp_ae(I_ae); ag_snapshot<=clamp_ag(I_ag);
                    index<=0; retry_used<=0; batch_timer<=0;
                    O_ae_cfg_done<=0; O_ae_cfg_error<=0; state<=PREP;
                end
                FAIL: begin
                    tx_reset_n<=0;
                    if(!retry_used) begin
                        retry_used<=1; index<=0; batch_timer<=0; state<=BOOT; boot_count<=0;
                    end else begin
                        if(init_batch) O_cfg_error<=1; else O_ae_cfg_error<=1;
                    end
                end
                default: state<=FAIL;
            endcase
            // Full mode initialization exceeds 20 ms at 100 kHz; this watchdog covers AE batches.
            if(!init_batch && state!=IDLE && state!=BOOT && state!=FAIL && batch_timer>=BATCH_TIMEOUT_CYCLES-1) begin
                tx_reset_n<=0; state<=FAIL;
            end
        end
    end
endmodule
