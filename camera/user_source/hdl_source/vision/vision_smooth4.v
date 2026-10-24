// Causal 2x2 RGB mean, four adjacent pixels/clock. One previous row only.
// First row/column replicate their boundary pixel; frame tokens remain aligned.
module vision_smooth4 #(parameter integer IMG_W=1024, EDGE_RANGE=16)(
 input wire I_clk,I_rst_n,I_valid,I_user,I_last,input wire [95:0] I_data,
 output reg O_valid,O_user,O_last,output reg [95:0] O_data);
 localparam integer WORDS=IMG_W/4;
 reg [95:0] line_memory[0:WORDS-1];reg [9:0] address;
 wire [9:0] access=I_user?10'd0:address;
 reg first_row;
 reg [95:0] current_d,previous_d;reg [23:0] left_current,left_previous;
 reg valid_d,user_d,last_d,first_d,column_d;
 reg valid_m,user_m,last_m;
 reg [95:0] low_m,high_m,mean_m,raw_m;
 integer i,c;
 reg [7:0] now_pixel,left_pixel,above_pixel,diagonal,low_pixel,high_pixel;
 reg [7:0] low_pair0,low_pair1,high_pair0,high_pair1;
 reg [9:0] sum;
 always @(posedge I_clk)if(I_valid)begin
  previous_d<=line_memory[access];line_memory[access]<=I_data;
 end
 always @(posedge I_clk or negedge I_rst_n)begin
  if(!I_rst_n)begin
   address<=0;first_row<=1;current_d<=0;left_current<=0;left_previous<=0;
   valid_d<=0;user_d<=0;last_d<=0;first_d<=1;column_d<=1;
   valid_m<=0;user_m<=0;last_m<=0;low_m<=0;high_m<=0;mean_m<=0;raw_m<=0;
   O_valid<=0;O_user<=0;O_last<=0;O_data<=0;
  end else begin
   if(I_user)begin address<=0;first_row<=1;end
   if(I_valid)begin
    address<=access==WORDS-1?0:access+1'b1;
    if(access==WORDS-1)first_row<=0;
    current_d<=I_data;first_d<=I_user||first_row;column_d<=access==0;
   end
   valid_d<=I_valid;user_d<=I_user;last_d<=I_last;
   valid_m<=valid_d;user_m<=user_d;last_m<=last_d;
   O_valid<=valid_m;O_user<=user_m;O_last<=last_m;
   for(i=0;i<12;i=i+1)
    O_data[i*8+:8]<=!valid_m?8'd0:
      ({1'b0,high_m[i*8+:8]}-{1'b0,low_m[i*8+:8]}>EDGE_RANGE?raw_m[i*8+:8]:mean_m[i*8+:8]);
   if(valid_d)begin
    left_current<=current_d[23:0];left_previous<=previous_d[23:0];
    for(i=0;i<4;i=i+1)for(c=0;c<3;c=c+1)begin
     now_pixel=current_d[i*24+c*8+:8];
     left_pixel=i==3 ? (column_d?now_pixel:left_current[c*8+:8]):current_d[(i+1)*24+c*8+:8];
     above_pixel=first_d?now_pixel:previous_d[i*24+c*8+:8];
     diagonal=first_d?left_pixel:(i==3 ? (column_d?above_pixel:left_previous[c*8+:8]):previous_d[(i+1)*24+c*8+:8]);
     sum={2'b0,now_pixel}+{2'b0,left_pixel}+{2'b0,above_pixel}+{2'b0,diagonal}+10'd2;
     low_pair0=now_pixel<left_pixel?now_pixel:left_pixel;
     low_pair1=above_pixel<diagonal?above_pixel:diagonal;
     low_pixel=low_pair0<low_pair1?low_pair0:low_pair1;
     high_pair0=now_pixel>left_pixel?now_pixel:left_pixel;
     high_pair1=above_pixel>diagonal?above_pixel:diagonal;
     high_pixel=high_pair0>high_pair1?high_pair0:high_pair1;
     // Smooth low-amplitude noise, preserve high-contrast workpiece edges.
     low_m[i*24+c*8+:8]<=low_pixel;high_m[i*24+c*8+:8]<=high_pixel;
     raw_m[i*24+c*8+:8]<=now_pixel;mean_m[i*24+c*8+:8]<=sum>>2;
    end
   end
  end
 end
endmodule
