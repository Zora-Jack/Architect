# 实验 13：异常、中断与计数器指令

在实验十二 CPU 基线上实现实验十三，并保持官方 SoC 环境及 CPU 顶层接口不变。`soc_verify/` 的 13 个已跟踪文件与基线逐字节一致；func、预编译镜像及参考轨迹沿用原始 exp13 环境。

## CPU 接口与实现

`myCPU/mycpu_top.v` 保留课程原始端口，作为薄封装实例化 `myCPU/mycpu_core.v`。外部硬件中断输入在封装内部接 `8'b0`，SoC 无需新增连接。`mycpu_core` 保留八路 `hw_int[7:0]` 输入，供独立验证和后续扩展使用。核心逻辑与此前实现逐字节一致，仅模块名调整。

```text
原始 soc_lite_top
  └─ mycpu_top：原始 CPU 接口
       └─ mycpu_core：完整 CPU，hw_int 在封装内接零
```

现有 Vivado 工程需要把 `mycpu_core.v` 加入源文件列表；`verification/run_vivado.tcl` 已自动处理。新建工程时，原 `create_project.tcl` 会扫描整个 myCPU 目录。

功能包括 ADEF、ALE、BRK、INE、两路软件中断、八路硬件中断、定时器中断，ECFG/BADV/TID/TCFG/TVAL/TICLR，以及 rdcntvl.w、rdcntvh.w、rdcntid。异常在 WB 统一处理，并抑制错误路径的寄存器、CSR、访存和除法副作用。

## 提交组织

保留原有五次功能提交及测试、说明提交，再追加原接口兼容改动与本次验证记录。完整顺序为：取指/译码异常、访存对齐异常、软硬件中断、定时器、计数器、回归、说明、原接口兼容、本次兼容验证。

早期分步检查见 [docs/staged_checks.json](docs/staged_checks.json)；本次 SoC/接口核对见 [docs/compatibility.json](docs/compatibility.json)。最终 PR 差异不包含 `soc_verify/` 中的任何修改。合并时使用 merge 或 rebase 可保留分步提交历史。

## 本次原接口版本验证

| 项目 | 实际结果 |
| --- | --- |
| 原样 SoC 的官方 XSim | 58/58 PASS，结束于 2009555 ns |
| 核心边界测试 | Icarus 39/39，真实 Xilinx IP 39/39 |
| 原接口封装边界测试 | Icarus 21/21，真实 Xilinx IP 21/21 |
| CSR 回归 | 892 项检查通过 |
| CPU-only 补丁重放 | 六个 CPU 文件逐字节一致，patch 不涉及 SoC |
| 综合、实现、bitstream | Vivado 2025.1，xc7a200tfbg676-1，CPU 50 MHz |
| 布线后时序 | WNS +0.186 ns、TNS 0.000 ns，WHS +0.027 ns、THS 0.000 ns |
| DRC | 0 错误、13 项警告 |
| 本次新版上板 | 尚未重新下载和验收 |

本次结果及源码哈希见 [docs/validation.json](docs/validation.json)。此前操作者反馈上板通过对应旧的直接输入接口版本，历史记录保存在 [docs/validation_direct_input_previous.json](docs/validation_direct_input_previous.json)，不计入本次新版上板结果。新版下载后应检查数码管最终显示 `3A00003A`。

外部硬件中断在当前 SoC 中没有实际信号源，八路触发及屏蔽由核心测试平台验证。封装测试使用同样的异常、软件中断及计数器指令序列。计数器回绕测试通过测试平台设置接近回绕的数值缩短等待，生产 RTL 无测试专用接口。

时序结论对应原有 XDC。保留 15 个输入端口缺少 input delay、71 个输出端口缺少 output delay，以及配置电压和乘法 IP 流水寄存器设置等警告。未降级检查或调整原有板级约束。实验报告及课程平台提交不在本次代码范围内。

## 复现

使用 Vivado 2025.1，在仓库根目录执行，安装路径按本机实际情况调整：

```powershell
& 'D:\2025.1\Vivado\bin\vivado.bat' -mode batch -source .\verification\run_vivado.tcl -tclargs sim
```

仿真顶层为 tb_top，应看到 n1～n58 全部 PASS 和最终 `----PASS!!!`。将 `sim` 改为 `bit` 可重新综合、实现并生成 bitstream；`all` 顺序运行两者，`prepare` 仅准备工程与 IP。`bit` 和 `all` 会重置本地生成的综合运行，不改变 CPU RTL。生成物被 Git 忽略。

独立回归入口：

```powershell
.\verification\run_csr.ps1
python .\verification\run_edges.py
python .\verification\run_xsim_edges.py D:/2025.1/Vivado/bin
```

Icarus 默认目录为 `C:/iverilog/bin`。真实 IP 脚本应在运行 run_edges.py 生成用例、运行官方 XSim 生成库之后执行，其库名称对应当前 Vivado 2025.1 IP 版本。

原预编译镜像和 golden trace 保持不变。如需重编译 func，明确使用 `make EXP=13` 并同步更新 RAM 初始化文件和参考轨迹。

教材逐项核对及推荐写法差异见 [docs/textbook_check.md](docs/textbook_check.md)。
