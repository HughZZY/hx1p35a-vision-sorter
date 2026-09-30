# ModelSim 仿真脚本：编译自研 RTL 并跑黄金对照 testbench
# 用法（在 camera/sim 目录下）：
#   vsim -c -do run_sim.do
# 运行前先执行：  python scripts/golden_check.py && python scripts/golden_adv.py
# 运行后比对：    python scripts/golden_check.py --compare && python scripts/golden_adv.py --compare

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
vlog -sv +acc ../user_source/hdl_source/vision/logo_osd.v
vlog -sv +acc ../user_source/hdl_source/vision/vision_pipeline.v
vlog -sv +acc ../user_source/hdl_source/vision/vision_hdmi_adapter.v

# 按键切换所需：板卡现成消抖模块 + 新增模式控制器
vlog -sv +acc ../user_source/hdl_source/key_remove_shakes.v
vlog -sv +acc ../user_source/hdl_source/vision/vision_mode_ctrl.v

# 编译 testbench
vlog -sv +acc ./tb/tb_rgb_to_gray.v
vlog -sv +acc ./tb/tb_sobel_edge.v
vlog -sv +acc ./tb/tb_smoke.v
vlog -sv +acc ./tb/tb_morphology.v
vlog -sv +acc ./tb/tb_blob.v
vlog -sv +acc ./tb/tb_tracker.v
vlog -sv +acc ./tb/tb_osd.v
vlog -sv +acc ./tb/tb_mode_switch.v

quit -f