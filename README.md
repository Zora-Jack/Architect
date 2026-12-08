# 实验 20：Cache 模块设计

按指导书第 10.4.1 节实现独立 Cache。两路组相联，共 8 KiB，每行 16 B，采用 LRU、写回写分配和硬件初始化。写命中由独立 Write Buffer 写入，同 Bank 访问按冲突停顿。Store 在 LOOKUP 应答，读缺失在目标字返回时应答。Tag/V 和 Data Bank 使用定制的单端口同步 Block RAM。

在 `run_vivado/` 目录下打开 Vivado Tcl Console，执行 `source create_project.tcl`。以 `tb_top` 为仿真顶层运行行为仿真，点击 `Run All`。生成 bitstream 时设计顶层为 `cache_top`。

| 验证项目 | 结果 |
| --- | --- |
| 官方模块仿真 | Vivado 2025.1 XSim 跑完 `00` 到 `ff`，在 `498255 ns` 输出 `----PASS!!!`。 |
| 本地定向仿真 | 17 个请求均完成，覆盖连续命中、Bank 冲突、提前响应和脏行回写。 |
| 50 MHz 实现 | WNS 为 `+7.378 ns`，WHS 为 `+0.146 ns`，建立和保持违例端点均为 0，已生成 bitstream。 |
| FPGA 上板 | 教材版 bitstream 待上板验证。 |
