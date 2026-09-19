# ============================================================
# wave.do  --  ModelSim GUI 波形仿真（看波形用）
#
# 用法（在 camera\sim 目录下），前提：work 库已编译过（先跑 run_all.bat 即可）：
#     vsim -gui work.tb_rgb_to_gray -do wave.do
#
# 想看 sobel_edge 的波形，把上面的 tb_rgb_to_gray 换成 tb_sobel_edge，
# 并把下面的 add wave 信号改成本模块的即可。
# ============================================================

add wave -divider "clk / rst / de"
add wave -hex    /tb_rgb_to_gray/clk
add wave -hex    /tb_rgb_to_gray/rst_n
add wave -hex    /tb_rgb_to_gray/de

add wave -divider "RGB in"
add wave -unsigned /tb_rgb_to_gray/r
add wave -unsigned /tb_rgb_to_gray/g
add wave -unsigned /tb_rgb_to_gray/b

add wave -divider "gray out"
add wave -unsigned /tb_rgb_to_gray/gray
add wave -unsigned /tb_rgb_to_gray/gray_cap

run -all