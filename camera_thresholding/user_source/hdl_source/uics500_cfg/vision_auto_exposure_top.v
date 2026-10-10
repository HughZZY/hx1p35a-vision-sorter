// Bounded AE: foreground max-channel P90, two-frame hysteresis, true capture-frame settling.
// The video input is the original RGB stream before OSD and mode-dependent transforms.
module vision_auto_exposure_top #(
    parameter integer CTRL_CLK_HZ=24000000,
    parameter integer UPDATE_INTERVAL_CYCLES=CTRL_CLK_HZ/10,
    parameter integer SAMPLE_LOG2=4, RECOVERY_ENABLE=1, COARSE_FOREGROUND=1
)(
    input wire I_video_clk, input wire I_video_rst_n,
    input wire [23:0] I_rgb, input wire I_pixel_valid, input wire I_frame_start,
    input wire I_roi_valid, input wire I_fg_valid, input wire I_target_valid,
    input wire I_ctrl_clk, input wire I_ctrl_rst_n, input wire I_capture_sof,
    input wire I_cam_cfg_done, input wire I_ae_cfg_done, input wire I_ae_cfg_error,
    output reg O_ae_req, output reg [15:0] O_ae, output reg [15:0] O_ag,
    output reg [2:0] O_ae_state, output reg O_fault
);
    // Sample 1/16 pixels by default: <=38400 samples per 1024x600 frame.
    // Only the percentile interval is consumed, so two exact cumulative
    // counts replace a full histogram: P90<160 iff 10*below160>=9*foreground;
    // P90>192 iff 10*through192<9*foreground. This preserves both boundaries.
    reg [15:0] roi_dark,roi_bright,roi_sat;
    reg [15:0] roi_count, fg_count, sat_count, below160_count, through192_count;
    reg [SAMPLE_LOG2-1:0] sample_phase;
    reg stats_toggle;
    reg [4:0] stats_payload; // target present, enough samples, saturation, direction
    reg stats_ack;
    (* ASYNC_REG="TRUE" *) reg [1:0] ack_sync;
    wire [7:0] max_rg=I_rgb[23:16]>I_rgb[15:8] ? I_rgb[23:16]:I_rgb[15:8];
    wire [7:0] max_rgb=max_rg>I_rgb[7:0] ? max_rg:I_rgb[7:0];
    wire enough=(roi_count!=0) && (fg_count!=0) && (fg_count*200 >= roi_count);
    wire recovery=RECOVERY_ENABLE && ((!I_target_valid && !COARSE_FOREGROUND) || !enough);
    wire recovery_dark=(roi_count!=0) && (roi_dark*2>=roi_count);
    wire recovery_bright=(roi_count!=0) && ((roi_bright*4>=roi_count) || roi_sat*100>roi_count);
    wire excessive_sat=(sat_count*100 > fg_count);
    wire [1:0] frame_direction=(through192_count*10 < fg_count*9) ? 2'd2 :
                               (below160_count*10 >= fg_count*9) ? 2'd1 : 2'd0;
    always @(posedge I_video_clk or negedge I_video_rst_n) begin
        if(!I_video_rst_n) begin
            roi_dark<=0;roi_bright<=0;roi_sat<=0;
            roi_count<=0; fg_count<=0; sat_count<=0;
            below160_count<=0; through192_count<=0; sample_phase<=0;
            stats_toggle<=0; stats_payload<=0; ack_sync<=0;
        end else begin
            ack_sync<={ack_sync[0],stats_ack};
            if(I_frame_start) begin
                // Hold the completed frame's payload until destination ACK.
                if(stats_toggle==ack_sync[1]) begin
                    if(recovery) stats_payload<={1'b1,(roi_count!=0),(roi_sat*100>roi_count),
                      (recovery_bright ? 2'd2 : recovery_dark ? 2'd1 : 2'd0)};
                    else stats_payload<={(I_target_valid||COARSE_FOREGROUND),enough,excessive_sat,frame_direction};
                    stats_toggle<=~stats_toggle;
                end
                // SOF accompanies the first active pixel in this pipeline.
                // Start the new counters with this pixel after snapshotting the old.
                roi_dark<=(I_pixel_valid && I_roi_valid && max_rgb<80) ? 16'd1:16'd0;
                roi_bright<=(I_pixel_valid && I_roi_valid && max_rgb>224) ? 16'd1:16'd0;
                roi_sat<=(I_pixel_valid && I_roi_valid && max_rgb>=248) ? 16'd1:16'd0;
                roi_count<=(I_pixel_valid && I_roi_valid) ? 16'd1:16'd0;
                fg_count<=(I_pixel_valid && I_roi_valid && I_fg_valid) ? 16'd1:16'd0;
                sat_count<=(I_pixel_valid && I_roi_valid && I_fg_valid && max_rgb>=248) ? 16'd1:16'd0;
                sample_phase<=I_pixel_valid ? 1'b1:1'b0;
                below160_count<=(I_pixel_valid && I_roi_valid && I_fg_valid && max_rgb<160) ? 16'd1:16'd0;
                through192_count<=(I_pixel_valid && I_roi_valid && I_fg_valid && max_rgb<=192) ? 16'd1:16'd0;
            end else if(I_pixel_valid) begin
                sample_phase<=sample_phase+1'b1;
                if(sample_phase==0 && I_roi_valid) begin
                    if(max_rgb<80 && roi_dark!=16'hffff) roi_dark<=roi_dark+1'b1;
                    if(max_rgb>224 && roi_bright!=16'hffff) roi_bright<=roi_bright+1'b1;
                    if(max_rgb>=248 && roi_sat!=16'hffff) roi_sat<=roi_sat+1'b1;
                    if(roi_count!=16'hffff) roi_count<=roi_count+1'b1;
                    if(I_fg_valid) begin
                        if(fg_count!=16'hffff) fg_count<=fg_count+1'b1;
                        if(max_rgb>=248 && sat_count!=16'hffff) sat_count<=sat_count+1'b1;
                        if(max_rgb<160 && below160_count!=16'hffff) below160_count<=below160_count+1'b1;
                        if(max_rgb<=192 && through192_count!=16'hffff) through192_count<=through192_count+1'b1;
                    end
                end
            end
        end
    end

    (* ASYNC_REG="TRUE" *) reg [1:0] stats_sync;
    reg initialized, awaiting, seen_busy, pending, previous_saturation, pending_saturation;
    reg [1:0] previous_direction, pending_direction;
    reg [2:0] frames_since_update;
    reg [31:0] interval_count;
    reg [15:0] capture_id, last_stats_capture;
    reg [15:0] applied_ae, applied_ag;
    wire [15:0] ae_step=(O_ae>>4)>128 ? 16'd128 : ((O_ae>>4)==0 ? 16'd1 : (O_ae>>4));
    wire [1:0] sample_direction=stats_payload[2] ? 2'd2 : stats_payload[1:0];
    wire eligible=initialized && !awaiting && I_ae_cfg_done && frames_since_update>=4 &&
                  interval_count>=UPDATE_INTERVAL_CYCLES;
    always @(posedge I_ctrl_clk or negedge I_ctrl_rst_n) begin
        if(!I_ctrl_rst_n) begin
            stats_sync<=0; stats_ack<=0; initialized<=0; awaiting<=0; seen_busy<=0; pending<=0;
            previous_direction<=0; pending_direction<=0; frames_since_update<=0; interval_count<=0;
            previous_saturation<=0; pending_saturation<=0;
            capture_id<=0; last_stats_capture<=0; applied_ae<=2244; applied_ag<=80;
            O_ae_req<=0; O_ae<=2244; O_ag<=80; O_ae_state<=0; O_fault<=0;
        end else begin
            stats_sync<={stats_sync[0],stats_toggle}; O_ae_req<=0;
            if(I_capture_sof) begin
                capture_id<=capture_id+1'b1;
                if(initialized && !awaiting && frames_since_update<4) frames_since_update<=frames_since_update+1'b1;
            end
            if(initialized && !awaiting && interval_count<UPDATE_INTERVAL_CYCLES) interval_count<=interval_count+1'b1;
            if(!initialized && I_cam_cfg_done && I_ae_cfg_done) begin
                initialized<=1; O_ae_state<=5; frames_since_update<=0; interval_count<=0;
            end
            if(awaiting) begin
                O_ae_state<=5;
                if(!I_ae_cfg_done) seen_busy<=1;
                if(seen_busy && I_ae_cfg_done) begin
                    applied_ae<=O_ae; applied_ag<=O_ag; awaiting<=0; seen_busy<=0;
                    frames_since_update<=0; interval_count<=0;
                end
            end
            if(stats_sync[1]!=stats_ack) begin
                stats_ack<=stats_sync[1];
                // Display repeats must not count as additional acquisition-frame confirmations.
                if(capture_id!=last_stats_capture) begin
                    last_stats_capture<=capture_id;
                    if(!stats_payload[4] || !stats_payload[3]) begin
                        previous_direction<=0; previous_saturation<=0; pending<=0;
                        if(initialized && !awaiting) O_ae_state<=1;
                    end else if(eligible && !pending) begin
                        if(sample_direction==0) begin previous_direction<=0; previous_saturation<=0; O_ae_state<=2; end
                        else if(sample_direction==previous_direction) begin
                            pending<=1; pending_direction<=sample_direction; previous_direction<=0;
                            pending_saturation<=stats_payload[2] | previous_saturation;
                            previous_saturation<=0;
                        end else begin previous_direction<=sample_direction; previous_saturation<=stats_payload[2]; end
                    end
                end
            end
            if(pending && eligible && I_capture_sof) begin
                pending<=0; seen_busy<=0;
                if(pending_direction==2) begin
                    // Saturation has exposure-only priority. At minimum exposure
                    // report LIMIT instead of changing gain on this request.
                    if(pending_saturation) begin
                        if(O_ae>3) begin
                            O_ae<=(O_ae<=3+ae_step) ? 16'd3 : O_ae-ae_step;
                            awaiting<=1; O_ae_req<=1; O_ae_state<=4;
                        end else O_ae_state<=6;
                    end else if(O_ag>16) begin O_ag<=O_ag-1'b1; awaiting<=1; O_ae_req<=1; O_ae_state<=4; end
                    else if(O_ae>3) begin
                        O_ae<=(O_ae<=3+ae_step) ? 16'd3 : O_ae-ae_step;
                        awaiting<=1; O_ae_req<=1; O_ae_state<=4;
                    end else O_ae_state<=6;
                end else begin
                    if(O_ae<2244) begin
                        O_ae<=(O_ae+ae_step>=2244) ? 16'd2244 : O_ae+ae_step;
                        awaiting<=1; O_ae_req<=1; O_ae_state<=3;
                    end else if(O_ag<80) begin O_ag<=O_ag+1'b1; awaiting<=1; O_ae_req<=1; O_ae_state<=3; end
                    else O_ae_state<=6;
                end
            end
            if(I_ae_cfg_error || O_fault) begin
                O_fault<=1; O_ae_state<=7; O_ae_req<=0; pending<=0; awaiting<=0;
                O_ae<=applied_ae; O_ag<=applied_ag;
            end
        end
    end
endmodule
