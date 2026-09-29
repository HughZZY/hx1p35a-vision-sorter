if {[file exists work]} { vdel -lib work -all }
vlib work
vmap work work
vlog -sv ../RTL/rgb_to_gray.sv ../RTL/threshold.sv ../RTL/pixel_chain.sv ../TB/tb_pixel_chain.sv
vsim -c work.tb_pixel_chain
run -all
quit -f
