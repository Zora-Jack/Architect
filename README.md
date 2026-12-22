# 实验 22 · 集成 DCache 与脏行写回

以实验 21 的 ICache 和 AXI 桥为基线，数据端改接独立的 DCache。两份 Cache 共用一个 AXI 桥，按写、数据读、指令读的顺序仲裁。

新版功能程序在 [start.S](func/start.S) 中启用分页。DMW0 将普通内存映射为可缓存区域，DMW1 让外设访问绕过 Cache。功能工程和性能工程共用同一份 CPU，分别使用课程包 exp22_new.zip 和 perf.zip 的程序、RAM 封装及参考轨迹。

| 验收项目 | 复现入口 | 72 号箱实测（CPU 50 MHz） |
| --- | --- | --- |
| [功能测试](#功能测试) | 直接使用本分支 | 72/72，调节访存延迟后仍显示 `48000048` |
| [性能测试](#性能测试) | 导出独立性能工程 | 2.09 CoreMark/MHz，0.73 DMIPS/MHz |

相对上一版 `9ad982f`，本次更新了测试程序、参考轨迹和工程配置，`myCPU/` 保持不变。查看 DCache 接入和启动修复请见[代码检查](#代码检查)。

## 功能测试

在 Vivado 2025.1 命令行中使用干净的检出目录。课程程序、参考 trace 和五个 IP 的 XCI 均已包含。只需克隆一次。功能测试使用当前目录，性能测试从同一提交导出到新目录。

```sh
git clone -b exp22 --single-branch https://github.com/Zora-Jack/Architect.git exp22
cd exp22/soc_verify/soc_axi/run_vivado
vivado -mode batch -source verify.tcl
```

脚本创建工程，升级锁定的 IP，生成乘除法 IP 的仿真依赖，依次运行两个测试。分别检查 `DIRECTED PASS` 和 `----PASS!!!`。结果保存在 `project/loongson.sim/<仿真集>/behav/xsim/simulate.log`。

| 仿真集 | 顶层 | 检查内容 |
| --- | --- | --- |
| cache_sim | cache_check | [定向测试](verification/cache_check.sv) 配置 CRMD，施加总线反压并改变 AW、W 握手顺序 |
| sim_1 | tb_top | 课程 AXI SoC 逐条对比写回 trace，检查 n1 至 n72 |

已有工程直接打开 `project/loongson.xpr`，选择对应的仿真集后运行 Run All。生成 bit 时选择 `soc_lite_top`，执行 Generate Bitstream。若只需创建工程，可在同一目录的 Vivado Tcl Console 执行 `source create_project.tcl`。工程创建脚本会拒绝覆盖已有工程。Vivado 升级 IP 可能改写本地 XCI，提交前请检查差异。

Windows 下建议使用短英文路径。若 IP 子进程报告目录创建错误，可在启动 Vivado 前将当前终端的 TEMP 和 TMP 指向已有的可写英文目录。

## 代码检查

在仓库根目录运行以下命令，跳过课程环境和继承的 RTL，只看本次改动。重点检查数据端接线和写通道复位。单独执行 `git show 8acf8fa` 可查看启动修复。

```sh
git log --reverse --oneline 59b7855..HEAD
git diff 59b7855 HEAD -- myCPU
```

- [mycpu_top.v](myCPU/mycpu_top.v) 把原来的数据直通路径换成 u_dcache。写请求在 LOOKUP 提前应答，CPU 收到 data_ok 时外部写事务可能尚未结束。
- [cache.v](myCPU/cache.v) 采用写回、写分配。命中写经过单项写缓冲，缺失写在填充时按字节合并。替换脏行时用旧 Tag 拼出写回地址，再用新 Tag 读入新行。旁路写不分配。
- [sram_axi_bridge.v](myCPU/sram_axi_bridge.v) 在 B 响应前阻止后续读越过写回。复位清 mask_q，WVALID 无效时输出零掩码，受反压时保持有效数据和掩码。

定向测试先修改 0x1000 的字节和半字，再读同组不同标签的 0x2000 和 0x3000，迫使旧行写回。重读 0x1000 应得 0x00555578。随后将 DATM 改为旁路，向偏移 3 写入 0x55，内存应为 0x55555578。

## 启动回归

旧版 RTL 通过功能测试，但布线后网表在 0x1C000000 首次读到 0x00000000。保持原布局布线，仅将 mask_q 四位 INIT 从 1 改成 0，首字恢复为 0x02BFFC0C。修复后网表首次计分为 0x01000001。此对照确认初值影响启动，无法单凭 WSTRB 推断发生了 AXI 写事务。网表检查覆盖启动和第一项，完整 72 项使用 RTL 仿真。

## 验证结果

| 项目 | 结果 |
| --- | --- |
| 课程功能仿真 | 无延迟、短延迟、长延迟均为 72/72。仿真结束时间依次为 5,226,255、9,239,745、14,740,475 ns。 |
| Cache 定向仿真 | 5 次指令整行读、16 次指令命中、4 次数据整行读、1 次脏行写回、2 次总线写，7 项数据检查通过。 |
| 已上板版本的 50 MHz 实现 | WNS +0.668 ns，WHS +0.049 ns。重新实现的时序可能有差异。 |
| FPGA | XC7A200T 上板通过。调节访存延迟并复位后，数码管稳定显示 `48000048`，高、低字节均为十进制 72。 |

新版功能网表的首字为 `02BFFC0C`，第三字为 `04060020`，首次计分为 `01000001`。复位时高四位拨下、低四位拨上为无延迟，全上为短延迟，全下为长延迟。释放复位后可全部拨下缩短软件等待。

## 性能测试

在仓库根目录使用 Python 3.9 或更高版本运行以下命令。[导出脚本](verification/export_perf.py) 从本地 HEAD 取文件，忽略未提交的修改，目标目录必须尚不存在。脚本保留功能工程，单独导出性能固件、启用 RUN_PERF_TEST 的 RAM 封装和两份参考轨迹。

```sh
python verification/export_perf.py ../exp22-perf
cd ../exp22-perf/soc_verify/soc_axi/run_vivado
vivado -mode batch -source verify.tcl
```

默认运行 CoreMark。在性能工程中打开生成的 XPR，确认当前仿真已关闭。在 Vivado Tcl Console 中切换为 Dhrystone 每 MHz 显示，查看日志中对应的 `short simulation PASS` 和最终 `----PASS!!!`。

```tcl
set_property xsim.simulate.xsim.more_options {-testplusarg "PERF_BENCH=1" -testplusarg "PERF_DISPLAY=1"} [get_filesets sim_1]
set_property xsim.simulate.runtime all [get_filesets sim_1]
launch_simulation -simset sim_1
```

仿真结束后执行 `close_sim`，再执行 `reset_property xsim.simulate.xsim.more_options [get_filesets sim_1]` 恢复默认参数。PERF_BENCH 取 0 或 1 分别选择 CoreMark 或 Dhrystone，PERF_DISPLAY 取 0 或 1 分别显示绝对成绩或每 MHz 成绩。

| 测试 | 100 MHz 短仿真 | 50 MHz FPGA 实测 |
| --- | --- | --- |
| CoreMark | 203.96 iterations/s，2.04 CoreMark/MHz | 104.47 iterations/s，2.09 CoreMark/MHz |
| Dhrystone 2.1 | 104761.41 Dhrystones/s，0.60 DMIPS/MHz | 63694.23 Dhrystones/s，0.73 DMIPS/MHz |

两种显示模式均通过短仿真。CoreMark 对齐 446,998 次写回并通过 CRC 校验，Dhrystone 对齐 6,831 次写回并通过校验和检查。性能版布线后 WNS +0.399 ns，WHS +0.023 ns。实板使用长测试，迭代次数与仿真不同。

### 72 号箱操作

在性能工程生成并下载 `soc_lite_top.bit`。八位数码管按十进制读，末两位为小数。以下方向以本实验箱实测为准，拨下对应原始输入高电平。保持 6～1 位全下，改变第 0 位后复位，完成测试后只切换第 7 位即可查看另一项成绩。

| 第 0 位 | 第 7 位下，绝对成绩 | 第 7 位上，每 MHz 成绩 |
| --- | --- | --- |
| 下，CoreMark | `00010447` | `00000209` |
| 上，Dhrystone | `06369423` | `00000073` |

固件按 [perf_main.c](func/perf/perf_main.c) 读取低有效开关。Dhrystone 的换算公式为 `DMIPS/MHz = Dhrystones/s ÷ 1757 ÷ CPU 主频（MHz）`，本次实测换算后四舍五入为 0.73。
