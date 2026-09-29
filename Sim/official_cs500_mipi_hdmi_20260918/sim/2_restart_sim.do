vlog ./3_tb_top.v
vlog ../src/*.v
vlog ../td/al_ip/pll_ip/*.v

restart -force
run 10us

wave zoom full
#wave zoom range 295us 350us




