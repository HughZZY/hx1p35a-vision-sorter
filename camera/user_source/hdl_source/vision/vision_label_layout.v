// Frame-blanking label placement. Resolve collisions sequentially rather than
// adding a four-label overlap search to the pixel combinational path.
module vision_label_layout #(parameter integer IMG_W=1024,IMG_H=600,COORD_W=11)(
 input wire I_clk,I_rst_n,I_start,input wire [3:0] I_valid,
 input wire [4*COORD_W-1:0] I_xmin,I_ymin,
 output reg [4*COORD_W-1:0] O_x,O_y);
 reg [3:0] valid;reg [4*COORD_W-1:0] xs,ys;
 reg [2:0] slot,scan,state;reg [6:0] attempts;
 reg [COORD_W-1:0] candidate_x,candidate_y;
 wire overlap=valid[scan] && candidate_x<O_x[scan*COORD_W+:COORD_W]+192 &&
   candidate_x+192>O_x[scan*COORD_W+:COORD_W] &&
   candidate_y<O_y[scan*COORD_W+:COORD_W]+48 && candidate_y+48>O_y[scan*COORD_W+:COORD_W];
 always @(posedge I_clk or negedge I_rst_n) begin
  if(!I_rst_n) begin O_x<=0;O_y<=0;valid<=0;xs<=0;ys<=0;slot<=0;scan<=0;state<=0;attempts<=0;candidate_x<=0;candidate_y<=0;end
  else if(I_start) begin valid<=I_valid;xs<=I_xmin;ys<=I_ymin;slot<=0;state<=1;end
  else case(state)
   1:begin
    candidate_x<=xs[slot*COORD_W+:COORD_W]+192>IMG_W ? IMG_W-192:xs[slot*COORD_W+:COORD_W];
    candidate_y<=ys[slot*COORD_W+:COORD_W]>=128 ? ys[slot*COORD_W+:COORD_W]-48:80;
    scan<=0;attempts<=0;state<=2;
   end
   2:begin
    if(scan>=slot || !valid[slot]) state<=3;
    else if(overlap) begin
     candidate_y<=candidate_y+64>=IMG_H ? 80:candidate_y+48;
     scan<=0;attempts<=attempts+1'b1;
     if(attempts>=64) state<=3;
    end else scan<=scan+1'b1;
   end
   3:begin
    O_x[slot*COORD_W+:COORD_W]<=candidate_x;O_y[slot*COORD_W+:COORD_W]<=candidate_y;
    if(slot==3) state<=0;else begin slot<=slot+1'b1;state<=1;end
   end
  endcase
 end
endmodule
