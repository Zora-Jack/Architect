# 实验 9：前递技术解决相关引发的冲突

当前分支为 `exp9`，本地开发目录为 `D:/architect/exp9`。
CPU 在五级流水线中加入 EX、MEM、WB 到 ID 的数据前递，
使已就绪的结果能够直接供后续指令使用，并保留必要的 load-use 阻塞。

官方任务：[实践任务 9](https://bookdown.org/loongson/_book3/chapter-simple-pipeline-cpu.html#subsec-exp9)。

## 实现特点

核心逻辑位于 `myCPU/mycpu_top.v`，支持前序实验的 20 条基本指令。

- 为 `rj_value` 和 `rkd_value` 两路操作数分别选择前递数据，优先级为
  EX、MEM、WB、寄存器堆。
- EX 前递使用 `alu_result`，MEM 前递使用 `final_result`，WB 前递使用
  `mem_wb_final_result`。
- 数据相关匹配仍要求当前指令实际读取该源寄存器、生产者有效、开启写回且目的非零。
- 总阻塞条件缩减为 `stall_ex && id_ex_res_from_mem`。
  紧邻 load 的消费者暂停一拍，待 load 结果进入 MEM 后通过前递继续执行。
- 暂停时保持前端并向 EX 注入气泡，下游流水级继续推进。
- 分支判断和存储写数据使用选定的操作数，分支发出受有效位和阻塞条件限定。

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

本分支提交的 XCI 来自 Vivado 2019.2；使用较新 Vivado 时，先检查 Report IP Status，
按需升级 IP 并重新生成 Output Products。确认 `inst_ram` 的初始化文件仍指向
本分支的 `func/obj/inst_ram.coe`。综合实现时将 `sources_1` 的顶层设为 `soc_lite_top`。
板级时钟与功能仿真时钟分别按 PLL 和 testbench 配置核对。
Vivado 工程、缓存、日志、波形和 IP 生成文件由 `.gitignore` 管理，保留 XCI 配置。

## 功能测试配置

`func/obj/` 与 `gettrace/golden_trace.txt` 为配套测试材料。
需要重新编译时，在已安装 LoongArch32r 交叉工具链的 Linux/WSL 环境中执行：

```sh
cd func
make clean
make EXP=9
```

`EXP=9` 对应 `SHORT_TEST1=0`、`NOP_INSERT=0`、`TEST1=1`、`TEST2` 至 `TEST9=0`，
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

exp9 的统计周期比 exp8 减少 71,794 拍，在相同仿真频率下约为 **2.19 倍加速**，
执行时间减少约 **54.37%**。
统计从内部复位解除后的第一个 CPU 上升沿开始，包含原 testbench 检测到结束的上升沿；
写回 trace 记录数与程序总指令数是不同口径。
上述结果来自已有保存记录，本次文档更新没有重新运行仿真，也不据此声明最高实现频率
或板上性能。

其他实验：[main / exp7](https://github.com/Zora-Jack/Architect/tree/main) ·
[exp8](https://github.com/Zora-Jack/Architect/tree/exp8) ·
[exp10](https://github.com/Zora-Jack/Architect/tree/exp10)。
