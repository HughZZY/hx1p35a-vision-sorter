# ModelSim 仿真脚本：编译自研 RTL 并跑黄金对照 testbench
# 用法（在 camera/sim 目录下）：
#   vsim -c -do run_sim.do
# 运行前先执行：  python scripts/golden_check.py   生成输入与黄金
# 运行后比对：    python scripts/golden_check.py --compare
#
# 说明：本 do 文件编译全部 vision 模块 + 两个黄金对照 testbench。
# 其余模块的 smoke test（binary/color_seg）单独运行：
#   vlog -sv +acc ./tb/tb_smoke.v
#   vsim -c -novopt work.tb_smoke -do "run -all; quit -f"

vlib work
vmap work work

# 编译自研 RTL（vision 目录，全部模块）
vlog -sv +acc ../user_source/hdl_source/vision/rgb_to_gray.v
vlog -sv +acc ../user_source/hdl_source/vision/line_buffer_3x3.v
vlog -sv +acc ../user_source/hdl_source/vision/sobel_edge.v
vlog -sv +acc ../user_source/hdl_source/vision/binary_threshold.v
vlog -sv +acc ../user_source/hdl_source/vision/color_seg.v
vlog -sv +acc ../user_source/hdl_source/vision/morphology.v
vlog -sv +acc ../user_source/hdl_source/vision/blob_feature.v
vlog -sv +acc ../user_source/hdl_source/vision/tracker.v
vlog -sv +acc ../user_source/hdl_source/vision/osd_mixer.v

# 编译 testbench
vlog -sv +acc ./tb/tb_rgb_to_gray.v
vlog -sv +acc ./tb/tb_sobel_edge.v
vlog -sv +acc ./tb/tb_smoke.v

quit -f