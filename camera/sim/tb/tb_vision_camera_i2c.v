`timescale 1ns/1ps
// A pin-level SC500CS write responder: decode SCL/SDA and drive only ACK slots.
module tb_sc500_i2c_slave(input wire scl, inout wire sda, input wire nack_all,
    output reg [31:0] writes=0, output reg [31:0] starts=0);
    reg drive_ack=0, active=0;
    integer bits=0, bytes=0;
    reg [7:0] byte_shift=0;
    reg [31:0] packet=0;
    reg [7:0] registers[0:65535];
    reg bad_address=0;
    assign sda=drive_ack ? 1'b0:1'bz;
    always @(negedge sda) if(scl===1'b1) begin
        active=1; bits=0; bytes=0; packet=0; starts=starts+1;
    end
    always @(posedge sda) if(scl===1'b1) active=0;
    always @(posedge scl) if(active) begin
        if(bits<8) begin
            byte_shift={byte_shift[6:0],sda}; bits=bits+1;
            if(bits==8) begin
                packet={packet[23:0],byte_shift}; bytes=bytes+1;
                if(bytes==4 && !nack_all) begin
                    if(packet[31:24]!=8'h6c || packet[23:8]==0) bad_address=1;
                    registers[packet[23:8]]=packet[7:0]; writes=writes+1;
                end
            end
        end else bits=0;
    end
    always @(negedge scl) drive_ack=active && bits==8 && !nack_all;
endmodule

module tb_vision_camera_i2c;
    reg clk=0, rst=0, req=0, nack=0;
    always #5 clk=~clk;
    reg [15:0] ae=2244,ag=80;
    tri1 sda;
    wire scl,cfg,done,cfgerr,aeerr,busy;
    wire [31:0] writes,starts;
    integer start_mark;
    uicfgcs500 #(.CLK_DIV(7),.WRITE_TIMEOUT_CYCLES(1000),.BATCH_TIMEOUT_CYCLES(10000)) dut(
        .I_clk(clk),.I_rst_n(rst),.I_ae_req(req),.I_ae(ae),.I_ag(ag),
        .O_cam_scl(scl),.IO_cam_sda(sda),.O_cfg_done(cfg),.O_ae_cfg_done(done),
        .O_cfg_error(cfgerr),.O_ae_cfg_error(aeerr),.O_ae_busy(busy));
    tb_sc500_i2c_slave sensor(scl,sda,nack,writes,starts);
    task check;
        input condition; input [639:0] message;
        begin if(!condition) begin $display("FAIL %0s",message); $fatal(1); end end
    endtask
    task request;
        input [15:0] expval,gainval;
        begin @(negedge clk); ae=expval;ag=gainval;req=1; @(negedge clk);req=0; end
    endtask
    initial begin
        #23 rst=1;
        wait(done); #20;
        check(cfg && !cfgerr && !aeerr,"startup must ACK all writes");
        check(writes==135,"127 initialization + 8 default AE writes only");
        check(!sensor.bad_address,"no default address 0000 and correct camera slave address");
        check(sensor.registers[16'h3e01]==8'h8c && sensor.registers[16'h3e02]==8'h40,"startup exposure must be 2244");
        check(sensor.registers[16'h3e08]==8'h0f && sensor.registers[16'h3e09]==8'h20,"startup gain must be legal 4x");
        check(sensor.registers[16'h3800]==8'h60,"startup grouped batch must release");
        request(0,0);
        ae=65535; ag=65535; // Mutate source while transfer is in flight.
        wait(!done);wait(done);#20;
        check(writes==143,"one request creates one 8-register group");
        check(sensor.registers[16'h3e01]==0 && sensor.registers[16'h3e02]==8'h30,"latched exposure clamps to 3");
        check(sensor.registers[16'h3e08]==8'h03 && sensor.registers[16'h3e09]==8'h20,"latched gain clamps to 1x");
        request(65535,65535);wait(!done);wait(done);#20;
        check(sensor.registers[16'h3e01]==8'h8c && sensor.registers[16'h3e02]==8'h40,"exposure upper clamp");
        check(sensor.registers[16'h3e08]==8'h0f && sensor.registers[16'h3e09]==8'h20,"gain upper clamp");
        start_mark=starts; nack=1;
        request(1000,32);wait(aeerr);#20;
        check(!done && cfg && !cfgerr,"NACK cannot become successful batch");
        check(starts-start_mark==2,"failed request must retry exactly once");
        nack=0; repeat(1000) @(negedge clk);
        check(starts-start_mark==2,"terminal fault must not retry indefinitely");
        // Reset, then inject completion loss. The per-transfer watchdog must stop it.
        rst=0;repeat(5) @(negedge clk);rst=1;wait(done);
        force dut.tx_done=1'b0;
        request(1000,32);wait(aeerr);#20;
        check(!done,"single-write timeout must fault rather than report success");
        release dut.tx_done;
        $display("PASS tb_vision_camera_i2c"); $finish;
    end
    initial begin #3000000; $fatal(1,"watchdog"); end
endmodule

module tb_vision_camera_batch_timeout;
    reg clk=0,rst=0;
    always #5 clk=~clk;
    tri1 sda;
    wire scl,cfg,done,cfgerr,aeerr,busy;
    wire [31:0] writes,starts;
    uicfgcs500 #(.CLK_DIV(7),.WRITE_TIMEOUT_CYCLES(1000),.BATCH_TIMEOUT_CYCLES(1000)) dut(
        .I_clk(clk),.I_rst_n(rst),.I_ae_req(1'b0),.I_ae(16'd2244),.I_ag(16'd80),
        .O_cam_scl(scl),.IO_cam_sda(sda),.O_cfg_done(cfg),.O_ae_cfg_done(done),
        .O_cfg_error(cfgerr),.O_ae_cfg_error(aeerr),.O_ae_busy(busy));
    tb_sc500_i2c_slave sensor(scl,sda,1'b0,writes,starts);
    initial begin
        #23 rst=1;wait(aeerr);#20;
        if(!cfg || done || cfgerr || !dut.retry_used) $fatal(1,"batch watchdog contract");
        $display("PASS tb_vision_camera_batch_timeout");$finish;
    end
    initial begin #1500000;$fatal(1,"watchdog");end
endmodule
