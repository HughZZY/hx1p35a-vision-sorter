`timescale 1ns/1ps
module tb_vision_i2c_timing;
    reg clk=0,rst=0,start=0;
    // Conservative 24.1 MHz upper bound exceeds the board's 24.074 MHz PLL.
    always #20.746888 clk=~clk;
    tri1 sda;
    wire scl,busy,done,error;
    wire [31:0] writes,starts;
    time start_time=0,stop_time=0,rise_time=0,fall_time=0;
    reg active=0,first_fall=0;
    vision_i2c_write #(.CLK_DIV(241)) dut(.I_clk(clk),.I_rst_n(rst),.I_start(start),.I_reg_data(24'h3e018c),
        .O_busy(busy),.O_done(done),.O_error(error),.O_scl(scl),.IO_sda(sda));
    tb_sc500_i2c_slave sensor(scl,sda,1'b0,writes,starts);
    always @(negedge sda) if(scl===1'b1 && rst) begin
        if(stop_time!=0 && $time-stop_time<5000) $fatal(1,"tBUF below 5us");
        start_time=$time; active=1;first_fall=1;
    end
    always @(negedge scl) if(active) begin
        if(first_fall) begin
            if($time-start_time<5000) $fatal(1,"tHD:STA below 5us");
            first_fall=0;
        end else if($time-rise_time<5000) $fatal(1,"tHIGH below 5us");
        fall_time=$time;
    end
    always @(posedge scl) if(active) begin
        if($time-fall_time<5000) $fatal(1,"tLOW below 5us");
        if(rise_time!=0 && $time-rise_time<10000) $fatal(1,"SCL exceeds 100kHz");
        rise_time=$time;
    end
    always @(posedge sda) if(scl===1'b1 && rst && active) begin
        if($time-rise_time<5000) $fatal(1,"tSU:STO below 5us");
        stop_time=$time; active=0;
    end
    task write_one;
        begin @(negedge clk); start=1; @(negedge clk);start=0;wait(done);#100;end
    endtask
    initial begin
        #101 rst=1;write_one;write_one;
        if(error || writes!=2 || sensor.registers[16'h3e01]!=8'h8c) $fatal(1,"pin-level data");
        $display("PASS tb_vision_i2c_timing");$finish;
    end
    initial begin #2000000;$fatal(1,"watchdog");end
endmodule
