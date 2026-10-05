# 实验 10：算术逻辑运算指令和乘除法运算指令添加

本目录用于实验 10 开发，Git 分支为 `exp10`，最初以本目录的完整文件快照
建立独立的根提交。`exp10` 与 `exp9` 位于同一个远程仓库的不同分支，
两者的 Git 提交历史独立。
`myCPU/` 初始的四个 Verilog 文件采用 exp9 提交
`260c3abd973352c9b7097d7555674ef59fa6edb5`（`release stall`）对应的源码副本，
已有五级流水、阻塞和前递；这仅表示源码起点相同。
目前已完成 9 条普通运算和 3 条乘法指令，累计支持 32 条指令。
4 条除法/余数指令待实现，完整实验 10 的 36 项验收尚未完成。

官方任务：[实践任务 10](https://bookdown.org/loongson/_book3/chapter-add-more-user-instr.html#subsec-exp10)。
远程仓库：[Zora-Jack/Architect](https://github.com/Zora-Jack/Architect/tree/exp10)。

## 目录与测试材料

| 路径 | 用途 |
| --- | --- |
| `myCPU/` | 实验 10 独立维护的 CPU RTL |
| `func/` | 功能测试源码；`obj/` 保留本实验已有的预编译镜像和反汇编 |
| `gettrace/golden_trace.txt` | 本实验已有的参考写回轨迹，与 exp9 的 trace 不同 |
| `soc_verify/soc_bram/` | SoC 验证环境、RAM/时钟 IP、约束和工程创建脚本 |
| `module_verify/mul_verify/testbench/mul_tb.v` | 乘法模块验证平台 |
| `module_verify/div_verify/testbench/div_tb.v` | 除法模块验证平台 |

CPU 的初始实现支持前序实验的 20 条指令；本实验应新增 16 条，累计 36 条：

- 普通运算：`pcaddu12i`、`slti`、`sltui`、`andi`、`ori`、`xori`、`sll.w`、`srl.w`、`sra.w`。
- 乘除运算：`mul.w`、`mulh.w`、`mulh.wu`、`div.w`、`div.wu`、`mod.w`、`mod.wu`。

## 沿用的本机环境

- Vivado 安装目录：`D:/vivado/2025.1/Vivado`。
- 验证工程的 FPGA 型号：`xc7a200tfbg676-1`，沿用原 `create_project.tcl`。
- `soc_verify` 的 `clk_pll`、`inst_ram`、`data_ram` 配置采用 exp9 已升级的 Vivado 2025.1 XCI。
  已核对旧 XCI 中对应的组件参数一致；指令 RAM 的 COE 相对路径仍指向本目录的
  `func/obj/inst_ram.coe`。
- `.editorconfig`、`.gitattributes`、`.gitignore` 沿用 exp9；文本在 Git 中采用 LF。
- 本地 `.vscode/settings.json` 沿用前序实验的 Verilog 文件关联，并按既有规则忽略。
- Vivado 工程、缓存、日志、波形和 IP 生成文件按既有规则忽略，保留 XCI 配置。

在 PowerShell 中从工程脚本所在目录创建验证工程：

```powershell
Set-Location D:/architect/exp10/soc_verify/soc_bram/run_vivado
& 'D:/vivado/2025.1/Vivado/bin/vivado.bat' -mode batch -source create_project.tcl
```

生成的工程为 `project/loongson.xpr`。开发时使用本目录的 CPU、程序镜像和 trace。
`gettrace/gettrace.xpr` 保留官方工程；本目录已有预编译镜像和参考 trace，
无需仅为初始化重复编译 func 或生成 trace。若随后重新生成参考轨迹，等待仿真完整结束。

在已配置 LoongArch32r 交叉工具链的 Linux/WSL 环境中重新编译测试程序时，
显式指定实验编号；原 Makefile 的默认 `EXP=0` 是自定义测试配置：

```sh
cd func
make clean
make EXP=10
```

## 开发与验收

建议依次完成普通运算指令、乘法结果通路、除法接口和执行级等待，再进行完整回归。
乘除模块测试平台具有各自的接口和延迟假设，集成所选实现时需要核对。
验收时运行 exp10 对应的 func，通过全部 36 个功能测试点及参考 trace 比对；
按官方要求完成综合实现和上板验证，无硬件平台时跳过上板步骤。

## 初始化检查记录（2026-10-04）

- 四个 CPU 源文件与 exp9 基线逐字节一致，并通过 Vivado 2025.1 `xvlog` 编译。
- 预编译程序的测试入口覆盖且仅覆盖 `n1` 至 `n36`。
- 原有程序镜像、反汇编、参考 trace 和模块测试平台均保留原始文件内容。
- 验证工程已通过原 `create_project.tcl` 成功创建，仿真顶层为 `tb_top`；
  本机可直接打开 `soc_verify/soc_bram/run_vivado/project/loongson.xpr`。
- 此次检查仅验证开发起点和工程创建，尚未运行新增指令的完整功能仿真、综合或上板验证。

## 乘法阶段（2026-10-05）

已实现 `mul.w`、`mulh.w`、`mulh.wu`。独立 Multiplier IP 配置保存在
`soc_verify/soc_bram/rtl/xilinx_ip/mul_ip/mul_ip.xci`：A/B 各 33 位 Signed，
完整输出 66 位，使用 Mults/DSP，流水级数为 0。

ID 按乘法类型补符号位或补零，操作数和 `mul_op` 同时进入 ID/EX。
EX 选择乘积的低/高 32 位，通过 `op_result` 统一接入前递和后续写回。

Vivado XSim 2025.1 的官方测试子集已通过全部 32 个功能点和参考 trace 比对：
前序 n1–n29，加上原 n32/n33/n34 三个乘法测试。验证只在临时副本中跳过
四个尚未实现的除法/余数调用，并由官方参考 CPU 重新生成匹配的 trace；
原始测试镜像、参考 trace 和官方测试函数内容保留。

完整官方程序仍按 n30/n31 除法、n32–n34 乘法、n35/n36 余数的顺序执行。
后续完成除法后恢复完整 36 项验收。此阶段的功能仿真结果尚不代表综合时序或上板验收通过。
