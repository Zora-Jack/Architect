# Architect：实验 7 基础五级流水线 CPU

本仓库保存《CPU 设计实战：LoongArch 版》的实验代码。当前 `main` 分支对应
**实验 7：不考虑相关冲突处理的简单流水线 CPU**，本地开发目录为 `D:/architect/exp7`。

官方任务：[实践任务 7](https://bookdown.org/loongson/_book3/chapter-simple-pipeline-cpu.html#subsec-exp7)。

## 实验分支

| 分支 | 实验 | 主要内容 |
| --- | --- | --- |
| [main](https://github.com/Zora-Jack/Architect/tree/main) | exp7 | 基础五级流水线，使用插入 NOP 的测试程序 |
| [exp8](https://github.com/Zora-Jack/Architect/tree/exp8) | exp8 | RAW 数据相关检测、前端阻塞和跳转冲刷 |
| [exp9](https://github.com/Zora-Jack/Architect/tree/exp9) | exp9 | EX/MEM/WB 数据前递，保留 load-use 阻塞 |
| [exp10](https://github.com/Zora-Jack/Architect/tree/exp10) | exp10 | 扩展算术逻辑与乘除法指令，目前处于开发起点 |

各分支的根目录直接保存对应实验文件，查看其他实验时切换到相应分支。

## 当前实现

CPU 使用 Verilog 实现，划分为 IF、ID、EX、MEM、WB 五级。
`myCPU/mycpu_top.v` 负责译码、流水寄存器、访存控制和写回；
`alu.v`、`regfile.v`、`tools.v` 分别提供运算、寄存器堆和译码器。

- 使用 IF/ID、ID/EX、EX/MEM、MEM/WB 的有效位控制流水推进，并在复位时清零。
- 使用同步指令 RAM，`pc_reg` 保存与译码指令对应的 PC。
- 数据 RAM 请求在 EX 发出，同步读结果在 MEM 选择后送往 WB。
- 寄存器写回和存储写使能受对应流水级的有效位控制。
- 本阶段尚未实现硬件 RAW 阻塞和数据前递，使用实验 7 配套的 NOP 间隔测试程序。

支持 20 条基本指令：

| 类别 | 指令 |
| --- | --- |
| 算术、比较和逻辑 | `add.w`、`sub.w`、`addi.w`、`slt`、`sltu`、`and`、`or`、`xor`、`nor`、`lu12i.w` |
| 立即数移位 | `slli.w`、`srli.w`、`srai.w` |
| 访存 | `ld.w`、`st.w` |
| 转移 | `beq`、`bne`、`b`、`bl`、`jirl` |

## 目录

| 路径 | 用途 |
| --- | --- |
| `myCPU/` | CPU RTL |
| `func/` | 功能测试源码、预编译镜像和反汇编 |
| `gettrace/` | 参考模型工程和 `golden_trace.txt` |
| `soc_verify/soc_bram/rtl/` | SoC、桥接、配置寄存器和 XCI IP 配置 |
| `soc_verify/soc_bram/testbench/` | CPU 功能验证平台 |
| `soc_verify/soc_bram/run_vivado/` | 工程创建脚本和板级约束 |

## 创建与运行 Vivado 工程

已使用的本机工具为 Vivado/XSim 2025.1，安装目录为
`D:/vivado/2025.1/Vivado`。工程目标器件为 `xc7a200tfbg676-1`。

在分支根目录打开 PowerShell，执行：

```powershell
Set-Location soc_verify/soc_bram/run_vivado
& 'D:/vivado/2025.1/Vivado/bin/vivado.bat' -mode batch -source create_project.tcl
```

打开生成的 `project/loongson.xpr`，运行 Behavioral Simulation，仿真顶层为
`tb_top`，使用 Run All 完成功能测试和参考 trace 比对。

本分支提交的 XCI 来自 Vivado 2019.2；使用较新 Vivado 时，先检查 Report IP Status，
按需升级 IP 并重新生成 Output Products。确认 `inst_ram` 的初始化文件仍指向
本分支的 `func/obj/inst_ram.coe`。综合实现时将 `sources_1` 的顶层设为 `soc_lite_top`。
板级时钟与功能仿真计时应分别按 PLL 和 testbench 配置核对。

Vivado 工程、缓存、日志、波形和 IP 生成文件按 `.gitignore` 规则忽略，XCI 配置保留。

## 功能测试配置

已有的 `func/obj/` 和 `gettrace/golden_trace.txt` 是配套测试材料。
若修改测试源码，在已安装 LoongArch32r 交叉工具链的 Linux/WSL 环境中重新编译：

```sh
cd func
make clean
make EXP=7
```

`EXP=7` 对应 `SHORT_TEST1=0`、`NOP_INSERT=1`、`TEST1=1`、`TEST2` 至 `TEST9=0`。
原 Makefile 默认 `EXP=0`，重新构建时显式指定实验编号。
程序镜像改变后，应同步更新 RAM 初始化内容并重新生成完整的参考 trace。

## 已有验证记录

2026-09-05 保存的实验 7 审查记录显示：四级有效位复位调整后，全量功能仿真通过
**20/20 个测试点**并输出 `PASS!!!`，结束时间为 **2,024,465 ns**。
该时间对应实验 7 的 NOP 间隔测试程序，不用于直接比较 exp8/exp9 的性能。

以上为已有仿真记录；本次 README 更新没有重新运行仿真，也不据此声明板级综合、
实现、时序或上板验收通过。
