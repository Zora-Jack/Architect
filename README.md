# 实验 13：异常、中断与计数器指令

在本分支原有实验十二基线上实现实验十三。保留实验十三的 func、预编译镜像、参考轨迹、SoC 环境和既有 IP 配置。

**当前仓库已通过上板验证。** 同时已完成官方 58 项功能仿真、独立 CPU 与 CSR 回归，以及布线后时序检查，具体结果见下文。

## 功能与提交顺序

| 顺序 | 功能 | 主要内容 |
| --- | --- | --- |
| 1 | 取指与译码异常 | ADEF、BRK、INE，异常码和故障 PC 传递到 WB，BADV，精确异常及后续副作用取消 |
| 2 | 访存地址非对齐 | 字、半字的 ALE 检测，记录有效地址，禁止错误访存 |
| 3 | 软件与硬件中断 | ECFG、两路软件中断、八路硬件中断、指令边界采样和中断控制 CSR 写入等待 |
| 4 | 定时器 | TCFG、TVAL、TICLR，单次和周期计数、中断置位和写一清除 |
| 5 | 计数器指令 | 64 位递增计数器、rdcntvl.w、rdcntvh.w、rdcntid、TID 和结果前递 |
| 6 | 回归测试 | CPU 边界用例、CSR 检查、真实 Xilinx IP 复核及 Vivado 重建脚本 |
| 7 | 验证说明 | 功能、时序、上板结果的证据边界及复现方法 |

这些提交从已经完成并验证的实现按功能整理，每个功能提交均单独编译并执行对应回归。最终五个 CPU 文件和 SoC 连接与本次已验证版本逐字节一致。分步检查结果见 [docs/staged_checks.json](docs/staged_checks.json)。

异常在 WB 统一提交，保存 ERA、ESTAT、CRMD、PRMD 等状态并重定向，同时抑制错误路径的通用寄存器、CSR、访存和除法启动。ALE 在 EX 检查；BADV 对 ADEF 记录故障 PC，对 ALE 记录访存有效地址。

`hw_int[7:0]` 依次对应 HWI0～HWI7。官方 SoC 没有外接硬件中断源，`soc_lite_top.v` 中将其接为 `8'b0`。软件和定时器中断在 CPU 内产生；八路外部中断通过独立测试平台验证。

## 验证结果

| 项目 | 结果与范围 |
| --- | --- |
| 官方功能仿真 | Vivado/XSim 2025.1，真实 Xilinx IP，n1～n58 全部 PASS，结束于 2,009,555 ns |
| 干净源码复现 | 从无 Vivado 工程与 IP 缓存的副本重建，58/58 PASS |
| 独立 CPU 测试 | 39/39；Icarus 行为 IP 和 XSim 真实 Xilinx IP 均通过 |
| CSR 回归 | 892 项检查通过 |
| 仓库内官方复现 | 使用本仓库的重建入口执行，58/58 PASS |
| 仓库内回归 | 在本次 Git checkout 中重新运行 39 组 CPU 用例、真实 Xilinx IP 39/39 复核和 892 项 CSR 检查通过 |
| 补丁重放 | 实际应用至实验十二副本，六个 RTL 文件与最终状态逐字节一致 |
| 布线后时序 | CPU 50 MHz；WNS +0.368 ns、TNS 0；WHS +0.037 ns、THS 0 |
| Bitstream | 已生成，目标 xc7a200tfbg676-1，9,730,777 字节 |
| 上板 | 已通过；组员于 2026-10-25 反馈通过，仓库维护者再次确认当前仓库已完成上板验证 |

汇总和源码哈希见 [docs/validation.json](docs/validation.json)。58 项全部通过时数码管应显示 `3A00003A`；上板反馈来自操作者，未将其表述为自动采集的硬件证据。

时序结论对应既有 XDC。DRC 有 0 个错误、13 项警告，涉及配置电压属性及乘法 IP 的流水寄存器设置；另有 15 个输入端口缺少 input delay、71 个输出端口缺少 output delay。未降级这些检查或修改既有板级约束。实验报告和课程平台提交不在本次代码工作范围内。

## 实验十一至实验十三的 CPU 补丁衔接

已验证仅包含 `myCPU/` 的两阶段补丁可以从实验十一完整升级到当前实验十三 CPU：

| 阶段 | 基线 | 目标 | 应用验证 |
| --- | --- | --- | --- |
| 实验十一 → 实验十二 | `3c48a5c` | `d545398` | 应用后整个 `myCPU/` 与实验十二目标版本一致 |
| 实验十二 → 实验十三 | `d545398` | `2cfac73` | 继续应用后整个 `myCPU/` 与实验十三目标版本一致 |

实验十二补丁标记的初始化基线为 `3450223`；已核对该提交的 `myCPU/` 与实验十一 `3c48a5c` 完全一致，因此两阶段可以衔接。验证在独立 Git 索引中从干净实验十一基线依次实际应用，并逐阶段比较文件内容；`myCPU/` 以外的文件保持不变。实验十二补丁原有的 4 处行尾空白警告不影响应用及内容一致性。

应用时应使用匹配基线的干净源码副本，在仓库根目录先应用实验十一到实验十二补丁，再应用实验十二到实验十三补丁。每一步先运行 `git apply --check`，通过后再运行 `git apply`；总补丁与对应分步补丁任选一种，不要重复应用。如果本地已经修改 CPU 文件，应先保留这些修改并核对基线，不能假定补丁可以直接套用。

以上结论覆盖 CPU 源码升级。仅 CPU 补丁不携带测试脚本、工程环境、指令镜像或参考轨迹；运行实验十三仍需配套本分支的实验十三环境。补丁包、截图及波形数据库在本地单独保存，本 README 不将它们作为已提交的仓库文件引用。

## 重建官方工程

使用 Vivado 2025.1，在仓库根目录执行，安装路径按本机实际情况调整：

```powershell
& 'D:\2025.1\Vivado\bin\vivado.bat' -mode batch -source .\verification\run_vivado.tcl -tclargs sim
```

脚本创建或打开 `soc_verify/soc_bram/run_vivado/project/loongson.xpr`，设置综合顶层 `soc_lite_top` 和仿真顶层 `tb_top`，生成 IP 输出文件并执行 Run All。检查日志中 n1～n58 全部 PASS，末尾有 `----PASS!!!`。

将末尾 `sim` 改为 `bit` 可重跑综合、实现并生成 bitstream；`all` 顺序执行仿真和 bitstream 生成；`prepare` 仅准备工程与 IP。`bit` 和 `all` 会重置本地生成的综合运行，不改动 RTL。生成工程、波形、回归输出和 bitstream 均被 Git 忽略。

func 的预编译镜像和 golden trace 与提供的 exp13 环境一致。如需重编译，明确使用 `make EXP=13`，同步更新 RAM 初始化文件和参考轨迹。

## 独立边界回归

在仓库根目录执行：

```powershell
.\verification\run_csr.ps1
python .\verification\run_edges.py
```

CSR 脚本可用 `-IcarusBin` 指定 Icarus 的 bin 目录，默认 `C:/iverilog/bin`；CPU 脚本使用同一路径。测试覆盖异常取消、故障地址、八路硬件中断和屏蔽、两路软件中断、除法执行期间到达中断、IE 更新边界，以及计数器前递和回绕。

`ip_models.v` 只用于独立 Icarus 回归。官方功能仿真使用真实 Xilinx IP。计数器回绕用例在测试平台中设置接近回绕的计数值以缩短等待，生产 RTL 没有测试专用接口。

先运行 `run_edges.py` 生成用例，再运行官方仿真生成 XSim 库，之后可复核相同用例：

```powershell
python .\verification\run_xsim_edges.py D:/2025.1/Vivado/bin
```

该脚本中的库名称对应当前 Vivado 2025.1 IP 版本。
