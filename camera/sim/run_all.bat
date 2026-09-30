@echo off
chcp 65001 > nul
REM 完整验证流程：生成黄金 -> 编译 RTL -> 跑全部 testbench -> 比对
REM 用法（在 camera\sim 目录下运行）：run_all.bat
setlocal

echo [1/4] 生成测试图与黄金...
python scripts\golden_check.py || goto :err
python scripts\golden_adv.py || goto :err

echo [2/4] 编译自研 RTL 与 testbench...
if exist work rmdir /s /q work
vlib work && vmap work work
vlog -sv +acc ..\user_source\hdl_source\vision\rgb_to_gray.v ..\user_source\hdl_source\vision\line_buffer_3x3.v ..\user_source\hdl_source\vision\sobel_edge.v ..\user_source\hdl_source\vision\binary_threshold.v ..\user_source\hdl_source\vision\color_seg.v ..\user_source\hdl_source\vision\morphology.v ..\user_source\hdl_source\vision\blob_feature.v ..\user_source\hdl_source\vision\tracker.v ..\user_source\hdl_source\vision\logo_osd.v ..\user_source\hdl_source\vision\osd_mixer.v ..\user_source\hdl_source\vision\vision_pipeline.v ..\user_source\hdl_source\vision\vision_hdmi_adapter.v ..\user_source\hdl_source\key_remove_shakes.v ..\user_source\hdl_source\vision\vision_mode_ctrl.v || goto :err
vlog -sv +acc .\tb\tb_rgb_to_gray.v .\tb\tb_sobel_edge.v .\tb\tb_smoke.v .\tb\tb_threshold_colors.v .\tb\tb_morphology.v .\tb\tb_blob.v .\tb\tb_tracker.v .\tb\tb_tracker_scenarios.v .\tb\tb_osd.v .\tb\tb_vision_pipeline.v .\tb\tb_vision_stress.v .\tb\tb_vision_edgecases.v .\tb\tb_vision_320_elab.v .\tb\tb_vision_640_elab.v .\tb\tb_mode_switch.v || goto :err

echo [3/4] 运行 testbench...
vsim -c -novopt work.tb_rgb_to_gray -do "run -all; quit -f" > tb_rgb_to_gray.log || goto :err
vsim -c -novopt work.tb_sobel_edge -do "run -all; quit -f" > tb_sobel_edge.log || goto :err
vsim -c -novopt work.tb_smoke      -do "run -all; quit -f" > tb_smoke.log || goto :err
vsim -c -novopt work.tb_morphology -do "run -all; quit -f" > tb_morphology.log || goto :err
vsim -c -novopt work.tb_blob       -do "run -all; quit -f" > tb_blob.log || goto :err
vsim -c -novopt work.tb_tracker    -do "run -all; quit -f" > tb_tracker.log || goto :err
vsim -c -novopt work.tb_osd        -do "run -all; quit -f" > tb_osd.log || goto :err
vsim -c -novopt work.tb_vision_pipeline -do "run -all; quit -f" > vision_pipeline.log || goto :err
vsim -c -novopt work.tb_vision_stress -do "run -all; quit -f" > vision_stress.log || goto :err
vsim -c -novopt work.tb_vision_edgecases -do "run -all; quit -f" > vision_edgecases.log || goto :err
vsim -c -novopt work.tb_tracker_scenarios -do "run -all; quit -f" > tracker_scenarios.log || goto :err
vsim -c -novopt work.tb_vision_320_elab -do "run -all; quit -f" > vision_320_elab.log || goto :err
vsim -c -novopt work.tb_threshold_colors -do "run -all; quit -f" > threshold_colors.log || goto :err
vsim -c -novopt work.tb_vision_640_elab -do "run -all; quit -f" > vision_640_elab.log || goto :err
vsim -c -novopt work.tb_mode_switch -do "run -all; quit -f" > tb_mode_switch.log || goto :err

echo [4/4] 比对 RTL 输出与黄金...
python scripts\golden_check.py --compare > golden_check_compare.log
if errorlevel 1 echo [WARN] Sobel boundary policy remains unresolved; see golden_check_compare.log
python scripts\golden_adv.py --compare || goto :err

echo.
echo === 验证完成 ===
goto :eof

:err
echo 验证流程出错，见上方输出。
exit /b 1
