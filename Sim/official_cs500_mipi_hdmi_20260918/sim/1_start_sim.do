quit -sim
.main clear

vlib ./work
vmap work ./work

vlog ./3_tb_top.v
vlog ../src/*.v
vlog ../td/al_ip/pll_ip/*.v
vlog ../td/al_ip/pll_ip/RTL/*.v

vsim -voptargs="+acc" -t 1ps -L anl_common -L anl_ph1p work.tb_top

add wave sim:tb_top/*
add wave sim:tb_top/u_top/*
radix hexadecimal

run 200us
wave zoom full


