@echo off
chcp 65001 > nul
REM 端到端链路（S4）一键验证：场景黄金 -> 编译 -> 仿真 -> 比对 -> 出图
REM 用法（在 camera\sim 目录下运行）：run_pipeline.bat
setlocal

echo [1/5] 生成演示序列与端到端黄金...
python scripts\golden_pipeline.py || goto :err

echo [2/5] 编译自研 RTL 与 testbench...
if not exist work vlib work
vmap work work > nul
vlog -sv +acc ..\user_source\hdl_source\vision\rgb_to_gray.v ..\user_source\hdl_source\vision\line_buffer_3x3.v ..\user_source\hdl_source\vision\sobel_edge.v ..\user_source\hdl_source\vision\color_seg.v ..\user_source\hdl_source\vision\morphology.v ..\user_source\hdl_source\vision\blob_feature.v ..\user_source\hdl_source\vision\tracker.v ..\user_source\hdl_source\vision\osd_mixer.v ..\user_source\hdl_source\vision\vision_pipeline.v || goto :err
vlog -sv +acc .\tb\tb_vision_pipeline.v || goto :err

echo [3/5] 运行端到端 testbench（8 帧连续视频流）...
vsim -c -novopt work.tb_vision_pipeline -do "run -all; quit -f" || goto :err

echo [4/5] 比对 RTL 输出与黄金...
python scripts\golden_pipeline.py --compare || goto :err

echo [5/5] 渲染演示图...
python scripts\render_pipeline.py || goto :err

echo.
echo === 端到端验证完成，演示图：data\pipeline_demo.png ===
goto :eof

:err
echo 端到端验证出错，见上方输出。
exit /b 1