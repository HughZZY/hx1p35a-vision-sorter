// Destination requests a coherent source-domain status snapshot. The held bus
// settles before the two-flop acknowledgement reaches the destination.
module vision_snapshot_cdc #(parameter integer WIDTH=36)(
 input wire I_src_clk,I_src_rst_n,input wire [WIDTH-1:0] I_data,
 input wire I_dst_clk,I_dst_rst_n,I_request,output reg [WIDTH-1:0] O_data
);
 reg request_toggle,ack;reg [WIDTH-1:0] held;
 (* async_reg="true" *) reg [1:0] req_sync,ack_sync;
 reg consumed;
 always @(posedge I_src_clk or negedge I_src_rst_n)
  if(!I_src_rst_n) begin req_sync<=0;ack<=0;held<=0;end
  else begin
   req_sync<={req_sync[0],request_toggle};
   if(req_sync[1]!=ack) begin held<=I_data;ack<=req_sync[1];end
  end
 always @(posedge I_dst_clk or negedge I_dst_rst_n)
  if(!I_dst_rst_n) begin request_toggle<=0;ack_sync<=0;consumed<=0;O_data<=0;end
  else begin
   ack_sync<={ack_sync[0],ack};
   if(ack_sync[1]!=consumed) begin O_data<=held;consumed<=ack_sync[1];end
   if(I_request&&ack_sync[1]==request_toggle) request_toggle<=~request_toggle;
  end
endmodule
