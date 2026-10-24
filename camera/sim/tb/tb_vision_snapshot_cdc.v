`timescale 1ns/1ps
module tb_vision_snapshot_cdc;
 parameter integer SRC_HALF=7,DST_HALF=11,DST_PHASE=3,WIDTH=36;
 reg src_clk=0,dst_clk=0,src_rst=0,dst_rst=0,request=0;
 reg [11:0] serial=0;
 reg [WIDTH-1:0] data=0;
 wire [WIDTH-1:0] snapshot;
 reg [WIDTH-1:0] previous=0;
 integer errors=0,deliveries=0,total_deliveries=0,before_count=0,i;
 integer source_cycle=0,first_source_cycle=0;
 reg [11:0] last_serial=0;
 reg [WIDTH-1:0] hold_value;
 always #(SRC_HALF) src_clk=~src_clk;
 initial begin #(DST_PHASE); forever #(DST_HALF) dst_clk=~dst_clk; end
 vision_snapshot_cdc #(.WIDTH(WIDTH)) dut(
  .I_src_clk(src_clk),.I_src_rst_n(src_rst),.I_data(data),
  .I_dst_clk(dst_clk),.I_dst_rst_n(dst_rst),.I_request(request),.O_data(snapshot));
 function [WIDTH-1:0] payload;
  input [11:0] value;
  reg [7:0] extra;
  begin
   extra=value[7:0]^8'ha6;payload={extra,value,~value,value^12'h59a};
   if(WIDTH==46)payload={value[1:0],extra,value,~value,value^12'h59a};
  end
 endfunction
 // All three fields change continuously, including while a request is busy.
 always @(posedge src_clk or negedge src_rst) begin
  if(!src_rst) begin serial<=0;data<=0;source_cycle<=0;end
  else begin serial<=serial+1'b1;data<=payload(serial+1'b1);source_cycle<=source_cycle+1;end
 end
 always @(posedge dst_clk) begin
  #1;
  if(!dst_rst) begin
   if(snapshot!==0) begin $display("CDC reset output was not zero");errors=errors+1;end
   previous=0;last_serial=0;deliveries=0;
  end else if(snapshot!==previous) begin
   if(snapshot!==payload(snapshot[35:24])||snapshot[35:24]<=last_serial||snapshot[35:24]>serial) begin
    $display("CDC torn/stale/future snapshot=%h previous_serial=%0d source_serial=%0d",snapshot,last_serial,serial);
    errors=errors+1;
   end
   deliveries=deliveries+1;total_deliveries=total_deliveries+1;
   last_serial=snapshot[35:24];previous=snapshot;
  end
 end
 task wait_idle;
  begin repeat(12)@(negedge dst_clk);end
 endtask
 initial begin
  // Assert both resets away from either clock edge; release independently.
  #2;src_rst=0;dst_rst=0;
  repeat(4)@(negedge src_clk);src_rst=1;
  repeat(4)@(negedge dst_clk);dst_rst=1;
  wait_idle;
  if(snapshot!==0||deliveries!=0) begin $display("CDC unsolicited initial delivery");errors=errors+1;end
  // First request is accepted; the following two one-cycle requests arrive
  // before the round trip can complete and must not queue more snapshots.
  before_count=deliveries;
  @(negedge dst_clk);request=1;first_source_cycle=source_cycle;
  repeat(3)@(negedge dst_clk);request=0;
  wait_idle;
  if(deliveries!=before_count+1||snapshot[35:24]<=first_source_cycle) begin
   $display("CDC busy requests were not ignored deliveries=%0d expected=%0d",deliveries,before_count+1);errors=errors+1;
  end
  hold_value=snapshot;
  repeat(25)@(negedge dst_clk);
  if(snapshot!==hold_value) begin $display("CDC held snapshot followed live source data");errors=errors+1;end
  // Back-to-back requests held high permit repeated, individually coherent
  // transactions as the CDC becomes idle; no source bus may leak through.
  before_count=deliveries;
  request=1;repeat(48)@(negedge dst_clk);request=0;wait_idle;
  if(deliveries<before_count+4) begin $display("CDC sustained requests made insufficient progress");errors=errors+1;end
  // Reset while a request is in flight, before the source can acknowledge it.
  @(negedge dst_clk);request=1;
  @(negedge dst_clk);request=0;#2;src_rst=0;dst_rst=0;
  repeat(5)@(negedge dst_clk);
  src_rst=1;repeat(2)@(negedge dst_clk);dst_rst=1;
  wait_idle;
  if(snapshot!==0||deliveries!=0) begin $display("CDC stale in-flight snapshot survived reset");errors=errors+1;end
  // Exercise sparse requests at varying phases after reset recovery.
  for(i=0;i<12;i=i+1) begin
   repeat((i%5)+1)@(negedge dst_clk);
   before_count=deliveries;request=1;
   @(negedge dst_clk);request=0;wait_idle;
   if(deliveries!=before_count+1) begin
    $display("CDC missing/duplicate recovered transaction=%0d deliveries=%0d",i,deliveries);errors=errors+1;
   end
  end
  if(errors!=0)$fatal(1,"VISION_SNAPSHOT_CDC FAIL errors=%0d",errors);
  $display("VISION_SNAPSHOT_CDC PASS snapshots=%0d asynchronous_periods=%0d/%0d busy_requests_ignored=2 reset_recovery=12",total_deliveries,2*SRC_HALF,2*DST_HALF);
  $finish;
 end
 initial begin #100000;$fatal(1,"CDC test timeout");end
endmodule
