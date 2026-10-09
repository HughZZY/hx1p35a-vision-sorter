`timescale 1ns/1ps
module tb_vision_auto_exposure;
    reg vc=0, cc=0, rst=0;
    always #5 vc=~vc;
    always #7 cc=~cc;
    reg [23:0] rgb=0;
    reg valid=0, fs=0, fg=0, target=0, sof=0, cfg=0, done=0, err=0;
    wire req; wire [15:0] ae,ag; wire [2:0] status; wire fault;
    integer requests=0, n;
    vision_auto_exposure_top #(.RECOVERY_ENABLE(0),.UPDATE_INTERVAL_CYCLES(50),.SAMPLE_LOG2(1)) dut(
        .I_video_clk(vc),.I_video_rst_n(rst),.I_rgb(rgb),.I_pixel_valid(valid),.I_frame_start(fs),
        .I_roi_valid(1'b1),.I_fg_valid(fg),.I_target_valid(target),
        .I_ctrl_clk(cc),.I_ctrl_rst_n(rst),.I_capture_sof(sof),.I_cam_cfg_done(cfg),
        .I_ae_cfg_done(done),.I_ae_cfg_error(err),.O_ae_req(req),.O_ae(ae),.O_ag(ag),
        .O_ae_state(status),.O_fault(fault));
    task check;
        input condition; input [639:0] message;
        begin if(!condition) begin $display("FAIL %0s",message); $fatal(1); end end
    endtask
    task capture;
        begin @(negedge cc); sof=1; @(negedge cc); sof=0; end
    endtask
    task frame;
        input [23:0] color; input foreground; input reliable;
        begin
            capture;
            @(negedge vc); fs=1; valid=0; target=reliable;
            @(negedge vc); fs=0;
            repeat(128) @(negedge vc);
            rgb=color; fg=foreground; valid=1;
            repeat(512) @(negedge vc);
            valid=0;
        end
    endtask
    task statistics_frame;
        input integer foreground_samples, saturated_samples;
        integer pixel;
        begin
            capture;
            @(negedge vc); fs=1; valid=0; target=1;
            @(negedge vc); fs=0;
            repeat(128) @(negedge vc);
            for(pixel=0;pixel<512;pixel=pixel+1) begin
                valid=1; fg=(pixel/2)<foreground_samples;
                rgb=((pixel/2)<saturated_samples) ? 24'hfc2010:24'hb02010;
                @(negedge vc);
            end
            valid=0;
        end
    endtask
    always @(posedge cc) if(req) requests=requests+1;
    initial begin
        #31 rst=1;
        @(negedge vc); fs=1; valid=1; fg=1; rgb=24'hfc2010;
        @(negedge vc); fs=0; valid=0;
        check(dut.roi_count==1 && dut.fg_count==1 && dut.sat_count==1 && dut.through192_count==0,
              "SOF-aligned first pixel must enter the new percentile counters");
        rst=0; repeat(4) @(negedge vc); rst=1; fg=0;
        statistics_frame(1,0); check(!dut.enough,"one of 256 foreground samples is below 0.5 percent");
        statistics_frame(2,0); check(dut.enough,"two of 256 foreground samples satisfy 0.5 percent gate");
        statistics_frame(200,2);
        check(!dut.excessive_sat && dut.frame_direction==0,"exactly 1 percent saturation must not force DOWN");
        statistics_frame(200,3);
        check(dut.excessive_sat && dut.frame_direction==0,"rare saturation above 1 percent is independent of in-range P90");
        cfg=1; done=1;
        frame(24'h9f2010,1,1); check(dut.frame_direction==1,"P90=159 must request UP");
        frame(24'ha02010,1,1); check(dut.frame_direction==0,"P90=160 must HOLD");
        frame(24'hc02010,1,1); check(dut.frame_direction==0,"P90=192 must HOLD");
        frame(24'hc12010,1,1); check(dut.frame_direction==2,"P90=193 must request DOWN");
        // Empty dark belt never triggers gain/exposure increases.
        for(n=0;n<8;n=n+1) frame(24'h080808,0,0);
        check(requests==0 && ae==2244 && ag==80,"empty black belt must hold defaults");
        // Reliable bright foreground requires two measurements and a later real SOF.
        for(n=0;n<5 && requests==0;n=n+1) frame(24'hf02010,1,1);
        if(requests==0) capture;
        repeat(10) @(negedge cc);
        check(requests==1 && ag==79 && ae==2244,"non-saturated bright target reduces analog gain first");
        // Handshake must see ready fall before treating ready high as completion.
        repeat(20) @(negedge cc);
        check(dut.awaiting,"old ready-high must not acknowledge a fresh request");
        done=0; repeat(5) @(negedge cc); done=1;
        repeat(5) @(negedge cc);
        check(!dut.awaiting,"batch completion handshake");
        // Repeated display frames without real camera frames cannot advance settling.
        @(negedge vc); fs=1; @(negedge vc); fs=0;
        repeat(1000) @(negedge vc);
        check(dut.frames_since_update==0 && requests==1,"display repeats must not advance capture settling");
        for(n=0;n<7;n=n+1) frame(24'hb02010,1,1);
        check(requests==1,"in-range foreground P90 must hold");
        // Saturation only reduces exposure, including when gain is above minimum.
        for(n=0;n<5 && requests==1;n=n+1) frame(24'hfc2010,1,1);
        if(requests==1) capture;
        repeat(10) @(negedge cc);
        check(requests==2 && ag==79 && ae==2116,"saturation must reduce exposure without changing gain");
        done=0; repeat(5) @(negedge cc); done=1; repeat(5) @(negedge cc);
        for(n=0;n<7;n=n+1) frame(24'hb02010,1,1);
        check(requests==2,"in-range target holds after saturation correction");
        // Dark foreground raises exposure before considering additional gain.
        for(n=0;n<5 && requests==2;n=n+1) frame(24'h602010,1,1);
        if(requests==2) capture;
        repeat(10) @(negedge cc);
        check(requests==3 && ag==79 && ae==2244,"dark target restores exposure before gain");
        // Failed update reports fault and restores the last ACKed software parameter.
        err=1; repeat(5) @(negedge cc);
        check(fault && status==7 && ag==79 && ae==2116 && !req,"failed batch must freeze at last successful value");
        $display("PASS tb_vision_auto_exposure"); $finish;
    end
    initial begin #1000000; $fatal(1,"watchdog"); end
endmodule
