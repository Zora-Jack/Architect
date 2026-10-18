# 实验 12：系统调用异常支持

在 exp11 的 46 条指令基础上，新增 `csrrd`、`csrwr`、`csrxchg`、`syscall`、`ertn`，累计支持 51 条指令。已通过官方 n1～n47 功能仿真及参考写回轨迹比对；Vivado 2025.1 布线后满足当前设置的时序约束，CPU 时钟为 50 MHz。2026-10-18，用户确认上板测试通过。

本目录为独立 Git 仓库，开发分支为 `exp12`，远程仓库为 [Zora-Jack/Architect](https://github.com/Zora-Jack/Architect)。

## 指导书依据与实验范围

依据《CPU 设计实战：LoongArch 版》第 7 章：

- 7.5.1：实践任务 12，规定新增指令、CSR 及仿真和上板验收范围。
- 7.3.2：异常标记随指令传递，到 WB 统一报出异常；提前抑制年轻 store 的内存写入。
- 7.3.3：集中实现 CSR，按字段维护更新来源、优先级和写掩码，再拼接读出值。
- 7.3.4：CSR 统一在 WB 访问，处理 CSR 返回值相关；ertn 在 WB 恢复状态并清空流水线。

本实验实现 CRMD、PRMD、ESTAT、ERA、EENTRY、SAVE0～3。中断响应、定时器、其他异常以及 MMU 不属于本次新增功能。n1～n47 是测试点编号，不是指令数量；n47 系统调用异常测试及其处理程序共同检验本次新增功能。

## 起始基线与开发过程

1. **迁移环境**：CPU 最初原样迁自 exp11 的 `8b12d05`，来源仓库 HEAD 为 `3c48a5c`。同步时钟、指令 RAM、数据 RAM、乘法和除法五份 XCI，保留 exp12 自己的 func、gettrace、SoC、testbench 和约束。
2. **整理流水线（`4a474f2`）**：统一 valid/ready_go/allowin 控制，使用指令白名单生成源寄存器使用及写回控制；整理互斥前递选择，取消 EX 乘法前递，分离分支操作数通路，优化分支取指和备用缓冲恢复。
3. **实现 CSR（`eb75a73`）**：从 CRMD.PLV、PRMD.PPLV 的保存与恢复开始，扩展 IE/PIE、ERA、EENTRY、SAVE0～3、ESTAT，并完成编号选择和读出拼接。
4. **接入指令与异常（`35c6369`）**：新增五条指令译码，将 CSR 编号、写使能、掩码、数据及 syscall/ertn 标记沿流水线传递；连接 WB 访问、写回、前递、依赖等待和清空重定向。
5. **抑制错误路径副作用（`a24f4ad`、`7a3464f`）**：在 EX 检查 MEM/WB 的异常或返回状态，阻止年轻 store 写内存，也阻止注定被取消的年轻除法启动。
6. **统一验证**：设计过程中逐段静态检查，主体设计完成后生成 exp12 参考轨迹，进行完整功能仿真、综合实现、bitstream 生成和上板测试。

开发开始时曾核对 exp11 与 exp12 的 CPU：三个辅助文件逐字节一致，顶层仅相差一个空格；exp11 最新日志已通过 n1～n46，因此复用该功能基线。此结论仅针对当时的基线，新增异常功能由后续 exp12 测试验证。

## CSR 与指令数据通路

`myCPU/csr.v` 集中维护 CSR，软件访问接口与异常硬件接口分开：

| CSR | 更新与读取规则 |
| --- | --- |
| CRMD | PLV、IE 在复位及异常时清零，ertn 时从 PRMD 恢复；支持掩码写。当前 DA=1，PG、DATF、DATM=0 |
| PRMD | 异常时保存旧 PLV、IE；支持软件掩码写 PPLV、PIE |
| ESTAT | IS[1:0] 复位清零并支持软件掩码写，其余 IS 位本阶段为零；Ecode/EsubCode 仅在异常时由硬件记录 |
| ERA | 异常时保存 WB 指令 PC，支持完整 32 位掩码写 |
| EENTRY | 保存地址 [31:6]，低 6 位读零，入口按 64 字节对齐 |
| SAVE0～3 | 四个独立的 32 位软件可读写寄存器 |

未要求复位初始化的字段沿用指导书示例，须先由软件或异常事件赋值后再使用。软件写入采用 `(mask & value) | (~mask & old)`，不同字段按其位范围取掩码。

- `csrrd` 只读 CSR；`csrwr` 使用全 1 写掩码；`csrxchg` 使用 rj 的值作为写掩码。
- 两条写指令使用执行前 rd 的值作为写数据，三条 CSR 指令均将 CSR 旧值写回 rd。
- ID 使用经过前递的 `rj_value`、`rkd_value` 准备操作数，CSR 访问统一在 WB 执行。
- `wb_result` 在 CSR 读出值和普通指令结果间选择，统一供寄存器写回、四处 WB 操作数前递及 debug trace 使用。
- ID 若依赖 EX/MEM 中 CSR 指令的目的寄存器则等待，生产者到 WB 后通过 WB 前递获得结果。

## 精确异常与返回

syscall 在 ID 译码后携带标记前进，到 WB 产生 `wb_ex`，记录 Ecode=0x0b、EsubCode=0 和异常 PC，保存旧运行状态并进入最高特权等级。ERA 保存 syscall 自身的 PC；需要跳过 syscall 时，由异常处理软件修改 ERA，硬件不自动加 4。ertn 在 WB 恢复 PLV、IE，并使用 ERA 作为返回地址。

`pipeline_flush = wb_ex || ertn_flush`，异常入口和返回地址分别来自 EENTRY、ERA。清空当拍不发出新取指请求；时钟沿更新 PC，清除在途取指标记、备用缓冲及各级有效位，下一拍请求目标地址。清空优先于普通接收和分支控制，三个级间传递有效信号也在清空当拍被抑制。

store 在 EX 就会修改内存，不能只等 WB 清空：写使能同时检查复位、EX 有效性及自身标记、MEM 中有效的 syscall/ertn，以及 WB 的清空事件。禁止的是被取消指令的副作用，不要求将该 store 留在 EX 等待。

除法采用**提前禁止启动**方案：`div_start` 要求 MEM 没有待处理的 syscall/ertn，且 WB 没有清空事件。因此当前顺序流水线中不会启动随后被老 syscall/ertn 取消的除法；更年轻的 syscall/ertn 则必须等待老除法完成。IP 仍仅由系统复位控制，不增加废弃请求状态。后续新增异常或重取来源时，必须扩展判断并重新检查“启动前可发现取消原因”的前提。

## 验证结果（2026-10-18）

| 项目 | 结果 |
| --- | --- |
| 官方 gettrace | n1～n47 全部 PASS，输出 `Succeed in generating trace file!`，结束于 1,089,125 ns |
| 参考轨迹 | `gettrace/golden_trace.txt`，87,100 行，由本实验的指令 MIF 生成 |
| myCPU 功能仿真 | n1～n47 全部 PASS，最终 PASS，结束于 1,389,525 ns |
| 布线后时序 | CPU 50 MHz，WNS +0.560 ns，TNS 0；WHS +0.034 ns，THS 0；setup/hold 违例端点均为 0 |
| Bitstream | 日志确认 `Bitgen Completed Successfully`，生成 `soc_lite_top.bit` |
| 上板 | 用户确认测试通过；本次未独立采集板卡照片或硬件运行日志 |

时序报告明确显示 `All user specified timing constraints are met.`，该结论限于当前器件和已设置的约束。报告仍包含配置电压属性、DSP 流水化、CDC/时钟约束相关警告，另有 15 个输入和 71 个输出未设置 I/O 延迟。官方测试通过不代表所有异常交错情况已被穷尽；本次未另行运行独立的边界用例集。

可核对的本地生成文件（按规则忽略，不随源码提交）：

- 参考模型日志：`gettrace/gettrace.sim/sim_1/behav/xsim/simulate.log`。
- myCPU 日志：`soc_verify/soc_bram/run_vivado/project/loongson.sim/sim_1/behav/xsim/simulate.log`。
- 实现日志及报告：`soc_verify/soc_bram/run_vivado/project/loongson.runs/impl_1/` 下的 `runme.log`、`soc_lite_top_timing_summary_routed.rpt`、`soc_lite_top_drc_routed.rpt`。
- 位流：上述 `impl_1/` 下的 `soc_lite_top.bit`。
- 本机参考轨迹备份及批处理脚本：`D:/architect/verification/exp12_gettrace_20261018/`。

## 复现步骤

使用 Vivado 2025.1。重新生成参考轨迹时，打开 `gettrace/gettrace.xpr`，启动行为仿真并执行 `run all`，等待成功结束提示。该工程使用官方参考 CPU，而非 `myCPU`，读取 `func/obj/inst_ram.mif` 并覆盖 `gettrace/golden_trace.txt`；需要保留旧轨迹时先备份。

在 `soc_verify/soc_bram/run_vivado/` 中创建 myCPU 工程：

```tcl
source create_project.tcl
```

脚本加入 `myCPU/` 源文件；已有工程应确认包含新增的 `csr.v`。生成 IP Output Products 后启动行为仿真，执行 `run all`，确认 n47 和最终 PASS。指令 RAM 的 COE 使用相对路径指向本实验 `func/obj/inst_ram.coe`，数据 RAM 保留不加载 COE 的配置。首次生成多个 IP 的综合产物可能需要数分钟，后续可复用未变化的产物。

功能仿真通过后运行综合、实现，检查布线后时序报告，再生成 bitstream 并上板。如果重新编译测试程序，应明确使用 `make EXP=12`（需要 LoongArch32r 工具链），同步更新指令镜像、RAM 生成产物和参考轨迹，避免混用 exp11 测试环境。后续修改 RTL 后须重新验证，不能直接沿用本次结果。
