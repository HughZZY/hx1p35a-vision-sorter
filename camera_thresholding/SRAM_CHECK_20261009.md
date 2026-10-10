# 二值化高分辨率检查与 SRAM 下载（2026-10-09）

当前工程：D:/FPGA/Project/camera_thresholding
当前构建：build/integrated_20261009_190816_844_701da5
默认：Thresholding / 改进迭代 / Normal。
KEY4：迭代 → 固定96 → Otsu → 迭代；KEY3：黑白翻转；KEY1/KEY2保持二值化模式。
Otsu源码及硬件入口均保留。两个自适应算法使用相同色度差特征，固定96仍使用灰度。

## 时序与验证

- HDMI 1280×720，总时序1650×750，75 MHz像素时钟、375 MHz TMDS，约60.606 Hz。
- 摄像头/DDR 1024×600，居中偏移(128,60)；没有放大传感器图像。
- Routed、Slow/Fast双角建立和保持检查通过：Setup WNS +0.100 ns，Hold WNS +0.020 ns，TNS均为0；覆盖率94.66%。
- tb_iterative_threshold、tb_iterative_controls通过，包含暗红保留、亮度变化、单色保持、算法切换和极性。
- tb_thresholding_fullframe通过：1228800像素、4440二值背景抽查、9919拍显示对齐，同步和坐标正确。
- tb_vision_integration通过，参考五模式路径保持正常。
- tb_thresholding_scene通过：当前Color采集的近似回放，加连续RGB=000700绿色底部噪声，三个矩形、色度阈值1、分析147095拍/1961微秒。
- 回放由MJPEG、LIFT4反算和OSD去除生成，属于近似输入；现场结果以下方实拍为准。

## 资源

布线后的QoR比较（均取各自console.log最后一次route统计）：

|资源|此前按键修正版171839|当前色度迭代版190816|
|---|---:|---:|
|Slice|19064 / 21216 (89.86%)|20028 / 21216 (94.40%)|
|RAM|84 / 108|76 / 108|
|DSP|35 / 40|34 / 40|

迭代阈值核心：1 DSP、2块RAM；Otsu参考核心：4 DSP、2块RAM。
缓存压缩减少RAM；两算法、形状分析及布局优化仍有较高逻辑占用，Slice并未降低。继续调整宜复用当前模块，避免叠加第二套完整分析引擎。

## 现场实拍

sim/thresholding_scene/chroma_stable.png 与 chroma_stable.mkv（回读结束后的稳定实拍），另存启动后chroma_after.png：1280×720采集卡接收正常，显示OBJECTS:3、三个Rectangle、ALARM:OK；实时色度阈值7，PROC约1528微秒。三个原始绿色、蓝色、红色矩形均形成清晰二值前景；右侧白纸保留显示，但不参加目标分析。不画框、十字、颜色或ID标签。

形状分析复用已有游程/连通域引擎，前景输入由自适应二值特征产生。PROC为与Color相同定义的目标分析耗时，不是摄像头到HDMI总延迟。

已知限制：当前AE仍显示LIMIT，计数因曝光故障保护暂停；形状标注已经正常。画面上方带外区域仍有少量噪声，不作为目标分析区域。自适应色度路径针对当前彩色目标，不用于灰白目标通用识别。参考区域为原图x≥803，后续改变摆放时需同步调整。

## SRAM与文件标识

Bitstream SHA256：5470EA9898CE01B3DAEE725A56CDF25B4CAA4CDEC1F105CFF7C655C315B00E96。
JTAG下载与x_rdbk掩码回读均完成，ExitCode=0，LogChecksPassed=true；人工确认日志存在finish command download -mode x_rdbk完成行、无ERROR/failed/mismatch。记录位于该构建board/sram.log与board/sram_result.json。
仅操作易失SRAM，未写Flash。

较早170256、171839版本为迁移/按键阶段记录；180144及后续灰度实验镜像不能作为当前识别改进的最终版本。最终源码与当前镜像对应关系由source_sha256.json和timing_qualification.json保存。
