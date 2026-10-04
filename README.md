# 实验 8：阻塞技术解决相关引发的冲突

当前分支为 `exp8`，本地开发目录为 `D:/architect/exp8`。
CPU 在基础五级流水线上增加 RAW 数据相关检测和阻塞控制，
使无 NOP 间隔的相关指令能够正确执行。

官方任务：[实践任务 8](https://bookdown.org/loongson/_book3/chapter-simple-pipeline-cpu.html#subsec-exp8)。

## 实现特点

核心逻辑位于 `myCPU/mycpu_top.v`，保留前序实验的 20 条基本指令。

- 根据当前指令实际使用的源寄存器检测相关，排除无效流水级、不写寄存器的指令和目的寄存器 r0。
- 分别检测 ID 与 EX、MEM、WB 的 RAW 相关，总阻塞条件为
  `stall_ex || stall_mem || stall_wb`。
- 阻塞时保持 PC、译码级 PC 和 IF/ID 有效位，并通过 `inst_sram_en = !stall`
  保持同步指令 RAM 输出。
- 阻塞时向 EX 注入气泡，MEM、WB 继续推进，等待生产者完成写回。
- 分支发出受 `if_id_valid && !stall` 限定，跳转后清除下一拍 ID 有效位。
- 寄存器堆直接提供读值；本阶段使用等待写回的方式解决数据相关。

支持的指令为 `add.w`、`sub.w`、`addi.w`、`slt`、`sltu`、`and`、`or`、`xor`、
`nor`、`lu12i.w`、`slli.w`、`srli.w`、`srai.w`、`ld.w`、`st.w`、`beq`、`bne`、
`b`、`bl`、`jirl`。

## 目录

| 路径 | 用途 |
| --- | --- |
| `myCPU/` | CPU 顶层、ALU、寄存器堆和译码器 |
| `func/` | 功能测试源码；`obj/` 提供程序镜像和反汇编 |
| `gettrace/` | 参考模型及 `golden_trace.txt` |
| `soc_verify/soc_bram/rtl/` | SoC、桥接、配置寄存器和时钟/RAM IP |
| `soc_verify/soc_bram/testbench/` | CPU 功能验证平台 |
| `soc_verify/soc_bram/run_vivado/` | Vivado 工程创建入口和约束 |

## 创建与运行 Vivado 工程

已有验证使用 Vivado XSim 2025.1。本机安装目录为
`D:/vivado/2025.1/Vivado`，工程目标器件为 `xc7a200tfbg676-1`。

在分支根目录打开 PowerShell：

```powershell
Set-Location soc_verify/soc_bram/run_vivado
& 'D:/vivado/2025.1/Vivado/bin/vivado.bat' -mode batch -source create_project.tcl
```

打开生成的 `project/loongson.xpr`，运行 Behavioral Simulation，仿真顶层为 `tb_top`。
使用 Run All 运行完整功能测试，检查功能测试点和参考 trace 比对结果。

本分支的 SoC XCI 已采用 Vivado 2025.1 配置。核对 IP 状态、Output Products
和 `inst_ram` 指向的 `func/obj/inst_ram.coe`；综合实现时将 `sources_1` 的顶层
设为 `soc_lite_top`。板级时钟与功能仿真时钟分别按 PLL 和 testbench 配置核对。
Vivado 工程、缓存、日志、波形和 IP 生成文件由 `.gitignore` 管理，保留 XCI 配置。

## 功能测试配置

`func/obj/` 与 `gettrace/golden_trace.txt` 为配套测试材料。
需要重新编译时，在已安装 LoongArch32r 交叉工具链的 Linux/WSL 环境中执行：

```sh
cd func
make clean
make EXP=8
```

`EXP=8` 对应 `SHORT_TEST1=0`、`NOP_INSERT=0`、`TEST1=1`、`TEST2` 至 `TEST9=0`，
测试范围为 n1–n20。原 Makefile 默认 `EXP=0`，构建时显式指定实验编号。
程序镜像变化后，同步更新 RAM 初始化内容和完整参考 trace。

## 已有验证与性能记录

2026-09-16 保存的性能测试使用 Vivado XSim 2025.1，在 100 MHz CPU 仿真时钟下，
对 exp8/exp9 使用相同程序、SoC 和 RAM 行为模型。
2026-09-28 波形复核时，两个版本再次通过 20/20 功能测试点，写回轨迹与保存结果一致。

| 指标 | exp8 | exp9 |
| --- | ---: | ---: |
| 功能测试点 | 20/20 | 20/20 |
| 参考 trace 匹配的寄存器写回记录 | 46,534 | 46,534 |
| 有效统计区间 CPU 周期数 | 132,035 | 60,241 |
| RAW 阻塞周期数 | 71,836 | 40 |
| 有效 WB 指令数（含不写寄存器的指令） | 56,608 | 56,608 |
| CPI | 2.33244 | 1.06418 |

统计从内部复位解除后的第一个 CPU 上升沿开始，包含原 testbench 检测到结束的上升沿。
写回 trace 记录数与程序总指令数是不同口径。
上述结果来自已有保存记录，本次文档更新没有重新运行仿真；固定仿真频率下的周期结果
不能代表综合后的最高频率或板上性能。

其他实验：[main / exp7](https://github.com/Zora-Jack/Architect/tree/main) ·
[exp9](https://github.com/Zora-Jack/Architect/tree/exp9) ·
[exp10](https://github.com/Zora-Jack/Architect/tree/exp10)。
