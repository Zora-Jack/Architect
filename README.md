# 实验十四：类 SRAM 握手接口与随机延迟验证

本分支保存实验十四的 CPU 源码、SoC 验证环境、功能测试镜像和 Vivado 工程重建输入。开发与验证依据配套指导书第 8 章中的实验十四任务，以及“上板验证的要求”“拨码开关的功能”等说明；完整工作目录中的指导书位于上一级 `book.txt`，单独克隆本仓库时需另行准备。

本实验使用 `soc_hs_bram` 验证环境，通过取指和访存的随机延迟检查 CPU 的握手、等待及流水线控制。指导书要求覆盖 58 个功能点，并在上板时覆盖长延迟、短延迟和无延迟三类情况。

## 目录结构

| 路径 | 用途 |
| --- | --- |
| `myCPU/` | CPU 源码 |
| `soc_verify/soc_hs_bram/rtl/` | SoC 顶层、桥、配置寄存器及 RAM 接口 |
| `soc_verify/soc_hs_bram/rtl/xilinx_ip/` | 时钟、RAM、乘除法 IP 的 `.xci` 配置 |
| `soc_verify/soc_hs_bram/testbench/mycpu_tb.v` | 仿真测试平台，模块名为 `tb_top` |
| `soc_verify/soc_hs_bram/run_vivado/create_project.tcl` | Vivado 工程重建脚本 |
| `soc_verify/soc_hs_bram/run_vivado/constraints/` | 引脚及时序约束 |
| `func/` | 功能测试源码与预编译镜像 |
| `func/obj/inst_ram.coe` | 指令 RAM 初始化文件 |
| `gettrace/golden_trace.txt` | 功能仿真的参考轨迹 |

## 在另一台电脑上重建工程

当前 IP 配置记录的 Vivado 版本为 **2025.1**，目标器件为 **xc7a200tfbg676-1**。建议使用相同版本，并安装相应的 Artix-7 器件支持。使用其他版本时，应先检查 IP 状态，必要时按指导书处理升级；不要假定旧版本能够直接读取新版 IP 配置。

首次获取仓库：

```powershell
git clone --branch exp14 --single-branch https://github.com/Zora-Jack/Architect.git exp14
```

保留仓库内部目录结构。仓库可以放在不同盘符下，但不要只复制 `myCPU/`。指令 RAM 的 `.xci` 使用相对路径引用 `func/obj/inst_ram.coe`，测试平台也按工程目录结构定位参考轨迹。

打开 Vivado，在 Tcl Console 执行下列命令。第一行替换为本机实际路径：

```tcl
cd E:/architect/exp14/soc_verify/soc_hs_bram/run_vivado
source create_project.tcl

set_property top soc_lite_top [get_filesets sources_1]
set_property top tb_top [get_filesets sim_1]

generate_target all [get_ips]
update_compile_order -fileset sources_1
update_compile_order -fileset sim_1
```

必须先进入 `run_vivado` 目录，因为脚本中的相对路径以当前工作目录为基准。脚本使用 `create_project -force`，适合首次重建；已有本地工程时直接打开下面的文件，不必每次重新执行脚本：

```text
soc_verify/soc_hs_bram/run_vivado/project/loongson.xpr
```

与 exp11～exp13 相同，本分支通过源码、Tcl 和 `.xci` 重建工程。目录名由 `soc_bram` 改为 `soc_hs_bram`。exp13 中额外提供的 `verification/run_vivado.tcl` 自动化入口不在本分支中，不要直接套用该命令。

## 功能仿真

1. 完成工程重建和 IP 输出文件生成。
2. 确认仿真顶层为 `tb_top`。
3. 选择 **Run Simulation → Run Behavioral Simulation**。
4. 进入仿真后选择 **Run All**，或在仿真 Tcl Console 执行 `run all`。
5. 检查 58 个功能点的 PASS 输出、参考轨迹比对情况，以及末尾的 `----PASS!!!`；出现 `Error!!!` 或功能点错误时应先定位问题，不能只凭仿真窗口正常打开判断通过。

仿真默认使用仓库内已有镜像和参考轨迹，无需为首次打开工程重新编译功能测试。若修改功能测试程序，需使用配套 LoongArch 工具链选择实验十四配置（`make EXP=14`），并同步更新初始化文件和参考轨迹，避免新旧版本混用。

随机种子位于 `soc_verify/soc_hs_bram/rtl/CONFREG/confreg.v` 的 `RANDOM_SEED` 宏。当前值为：

```verilog
`define RANDOM_SEED {7'b1010101,16'h01FF}
```

该值属于短延迟类型。需要覆盖其他类型时，可使用以下种子低 16 位，并重新启动仿真：

| 种子低 16 位示例 | 延迟类型 |
| --- | --- |
| `16'h0000` | 长延迟 |
| `16'h01ff` | 短延迟 |
| `16'h00ff` | 无延迟 |

每类的单个示例只覆盖一个种子；还应按指导书尝试更多种子。仿真种子由宏控制，上板种子由复位期间的拨码状态控制。

## 综合、实现与 bit 文件

确认综合顶层为 `soc_lite_top`，按顺序执行：

1. **Run Synthesis**。
2. **Run Implementation**。
3. 检查实现日志、DRC 和时序报告，处理错误并记录剩余警告。
4. **Generate Bitstream**。

默认输出位置为：

```text
soc_verify/soc_hs_bram/run_vivado/project/loongson.runs/impl_1/soc_lite_top.bit
```

通过 Hardware Manager 连接开发板并下载 bit 文件。生成 bit 文件、满足时序、功能仿真通过和上板通过是不同的验证结论，应分别确认。

## 上板拨码测试

以下按指导书的显示约定：**拨上记为 1，拨下记为 0**。实际硬件输入电平与此相反，验证环境已有相应处理。表中按 `switch[7:0]` 编号排列，不代表开发板上从左到右的物理位置；先核对板上编号。

| 类型 | 7～4 号开关 | 3～0 号开关 | 按显示约定的拨码值 | 复位时种子对应的 LED 状态 |
| --- | --- | --- | --- | --- |
| 无延迟 | 全下 | 全上 | `8'h0f` | 高 8 位灭、低 8 位亮 |
| 短延迟 | 全上 | 全上 | `8'hff` | 16 个全亮 |
| 长延迟 | 全下 | 全下 | `8'h00` | 16 个全灭 |

每一组都按“拨好开关 → 按下复位 → 松开复位 → 等待测试完成”操作，并确认功能点通过。三组覆盖三种类型后，还应切换更多组合，检查不同随机种子下的行为。

每个开关复制成两位参与种子设置，所以拨码 `8'h0f` 对应种子低 16 位 `16'h00ff`。全上对应 `16'hffff`，属于短延迟，不是无延迟。

拨码在两个阶段有不同作用：

- **复位期间**：设定本轮内存访问随机延迟的初始种子。
- **松开复位后**：控制功能点之间的软件等待循环，影响数码管推进速度；等待函数位于 `func/start.S` 的 `idle_1s`。

因此，全下时数码管可能最快、全上时最慢，不能根据显示速度推断内存延迟类型。要缩短软件等待，可以先按目标组合复位，再将开关全部拨下，且不要再次复位；本轮仍使用复位时选定的随机种子。

## Git 管理约定

提交 CPU/SoC 源码、测试平台、约束、Tcl、IP `.xci`、必要的初始化文件及参考轨迹。`.gitignore` 忽略本地编辑器设置、生成的 Vivado 工程、IP 输出产物、缓存、日志、波形和 bit 文件。

- 新电脑首次使用需要重建工程和 IP 输出文件。
- 本地已有的工程和生成文件可以继续使用，忽略规则不会删除它们。
- 波形、bit 和实现报告若需归档，应另行保存；不要用 `git add -f` 把大型生成文件重新放回仓库。
- `.gitignore` 不会自动停止跟踪已经提交的文件。本分支已完成一次生成文件的取消跟踪及未推送大波形提交清理。

## 本文验证范围

编写本文时已静态核对工程脚本、源码与约束入口、5 个 IP 配置、指令 RAM 初始化文件及参考轨迹的跟踪状态，并确认 IP 初始化文件的相对路径可解析。

本次 README 编写未重新执行全新检出目录下的完整仿真、综合实现或上板测试。上述步骤是复现操作说明，不代表这些验证已在本次文档更新中全部通过。
