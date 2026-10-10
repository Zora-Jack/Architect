# 实验 11：转移指令和访存指令添加

本目录使用独立 Git 仓库和 `exp11` 分支，提交历史与 exp10 独立。
远程分支：[Zora-Jack/Architect — exp11](https://github.com/Zora-Jack/Architect/tree/exp11)。

已完成本实验新增的 10 条指令，累计支持 46 条指令。当前 CPU 版本 `8b12d05`
加入重叠取指与备用缓冲，已通过官方 n1–n46 完整功能仿真和参考写回轨迹比对。
最新综合实现报告显示 CPU 50 MHz 下已满足所设时序约束：WNS +0.242 ns、TNS 0、
WHS +0.061 ns，建立时间与保持时间违例端点均为 0。exp11 上板验证尚未确认完成。

## 开发基线与目录

CPU 初始源码及五个 XCI 配置复制自 exp10 提交
`2e17b028d1f4255cd25e75f6502a0c7a5032bd30`。用户已确认该 exp10 版本通过上板验证；
该结论不等同于 exp11 已通过上板验收。

- `myCPU/`：在 exp10 的 36 条指令、五级流水、前递和阻塞机制上扩展。
- `soc_verify/soc_bram/rtl/xilinx_ip/`：时钟、指令 RAM、数据 RAM、乘法和除法 IP 配置。
- `func/`、`gettrace/`：保留 exp11 原有测试源码、预编译镜像和参考轨迹。
- `.editorconfig`、`.gitattributes`、`.gitignore`：沿用前序实验；工程生成文件与本地编辑器设置不提交。

## 已实现功能

| 指令 | 功能 | 官方测试 |
| --- | --- | --- |
| `blt`、`bge` | 有符号小于、大于等于时跳转 | n37–n38 |
| `bltu`、`bgeu` | 无符号小于、大于等于时跳转 | n39–n40 |
| `ld.b`、`ld.h` | 加载字节、半字并符号扩展 | n41–n42 |
| `ld.bu`、`ld.hu` | 加载字节、半字并零扩展 | n43–n44 |
| `st.b`、`st.h` | 按字节写使能存储低字节、低半字 | n45–n46 |

条件分支在 ID 阶段比较前递后的操作数，以当前分支指令 PC 加符号扩展后的
16 位偏移（左移两位）计算目标；只有指令有效且未阻塞时才执行跳转。

访存指令在 EX 阶段计算基址加有符号 12 位偏移并发起访问。store 根据地址低两位
移动字节写使能和待写数据；非 store 指令的写使能为零。load 在 MEM 阶段根据
保存的地址低位选择返回字中的字节或半字，再按指令进行符号或零扩展。
处理后的加载结果同时用于前递和写回，沿用原有 load-use 阻塞机制。
半字和字按自然对齐访问处理，本实验实现不包含非对齐访问异常处理。

## 重叠取指与备用缓冲

同步指令 RAM 返回的数据先保存到 `if_id_inst`，ID 通过 `Inst = if_id_inst` 译码，
不再由 RAM 输出直接驱动 ID 组合逻辑。`pc_reg`、`if_id_valid` 分别保存该指令的 PC
和有效标记；分支仍在 ID 判断，EX/MEM/WB、load/store 及乘除法通路保持原有结构。

- `pc` 表示下一条待请求地址，复位值为 `0x1c000000`；仅在发出请求时顺序加 4。
- `fetch_pc`、`fetch_pending` 将上一拍请求的 PC 与本拍 RAM 返回配对。
- ID 可以接收时，RAM 返回直接存入 ID 寄存器；若 ID 阻塞，则由
  `fetch_buf_inst`、`fetch_buf_pc`、`fetch_buf_valid` 接住唯一在途返回。
- 备用缓冲非空或流水阻塞时停止新请求；恢复后优先将备用指令交给 ID。
  正常顺序运行可以重叠取指与译码，备用缓冲恢复时采用保守控制，允许出现空泡。
- 跳转时重定向 `pc`，清空请求有效位、ID 有效位和备用缓冲有效位，丢弃错误路径指令。

请求使能为：

```verilog
assign fetch_fire = !reset && !stall && !fetch_buf_valid;
```

这里不依赖 `br_taken`，避免把“EX 组合乘法 → 前递 → ID 分支比较”串到指令 RAM
使能端。跳转当拍允许发生一次多余的顺序地址读取，但跳转处理优先清零
`fetch_pending`，该返回不会被执行；随后请求目标地址。此机制依赖当前固定一拍返回、
无读取副作用的指令 RAM 接口，不能直接当作可变延迟总线协议使用。

## 控制逻辑整理（截至 2026-10-10）

- 用 `inst_cond_br` 统一六条条件分支的源寄存器选择、禁止写回和目标地址选择。
- `rf_r2_used` 复用 `inst_cond_br`、`is_mul`、`is_div`，避免重复列出同类指令。
- 删除 `load_op`、`ex_mem_mem_we`、`ex_mem_rkd_value`、`need_si16` 的无用声明及相应赋值。
- 保留分步的组合逻辑：load 数据选择、符号扩展、最终结果选择均使用 `wire + assign`。
- 有符号小于比较通过符号位选择复用无符号比较结果，大于等于取对应小于结果的反值。

历史核查表明，`ex_mem_mem_we` 和 `ex_mem_rkd_value` 曾在 exp7 的 `56e1126`
（`simple pipeline one`）中驱动内存接口；在 `13da931`（`complete simulation of exp7`）
将访问改为由 EX 阶段发出后，成为未使用的流水寄存器。`need_si16` 和 `load_op`
在本地可见的 exp7–exp10 相关历史中没有实际读取点。

## 测试与时序记录

| 测试 | 结果与范围 |
| --- | --- |
| 分支定向测试 | 784 组通过，覆盖译码、比较、目标地址和有效/阻塞门控 |
| store 定向测试 | 210 组存储用例和 425 项控制检查通过 |
| 早期完整功能仿真（2026-10-09） | n1–n46 全部 PASS，参考轨迹一致，结束于 1,383,315 ns |
| 取指缓冲完整仿真（2026-10-10） | n1–n46 全部 PASS，参考轨迹一致，结束于 1,462,935 ns |
| 取指缓冲监视检查 | 初版缓冲回归中，备用缓冲接收/释放各 1,347 次；覆盖 load-use 阻塞、除法等待、PC 顺序和 ID 阻塞保持 |
| 取指边界定向测试 | 初版缓冲的隔离测试检查 728 次 ID 接收，包含 6 次备用缓冲有内容时跳转、13 次在途返回时跳转及运行中复位，均通过 |
| 当前工程完整仿真 | 用户确认最新版本完整测试通过；实际工程 `simulate.log` 已核对 n1–n46 和最终 PASS，结束于 1,462,935 ns |
| 当前布线后时序（2026-10-10 05:20） | CPU 50 MHz；WNS +0.242 ns、TNS 0、WHS +0.061 ns，setup/hold 均无违例 |

完整仿真使用原始 exp11 镜像、参考轨迹及真实乘除法和 RAM IP 模型。初版取指缓冲的
独立回归目录中附加了被动 PC/有效位监视器，未强制 CPU 信号；边界定向测试则使用
同步 ROM 模型并注入阻塞、跳转控制。上述定向统计来自取消 `!br_taken` 门控之前，
不视作最终请求使能版本的同一轮定向测试；最终版本的完整功能测试和时序结果单独列出。

在相同仿真时钟下，完整程序从早期的 1.383 ms 增至约 1.463 ms，增加约 5.8%；
这是仿真中的程序完成时间，不是工具运行耗时，反映新增跳转恢复和缓冲恢复的开销。

取指缓冲切断了原来的 RAM 输出到 ID 的组合路径。初版请求使能依赖 `br_taken` 时，
最差路径转移到乘法前递、分支比较和指令 RAM 使能，WNS 为 -1.583 ns；
取消该组合依赖后，本次实现达到上述正裕量。该结果适用于当前器件、约束与实现结果，
不等同于已完成上板验证，也不表示所有外部 I/O 时序都已完整约束。

本机测试材料位于仓库外，不随本分支推送：

- `D:/architect/verification/exp11_branch_smoke/`：分支定向测试。
- `D:/architect/verification/exp11_store_smoke/`：store 定向测试。
- `D:/architect/verification/exp11_full_20261009/`：早期完整回归。
- `D:/architect/verification/exp11_fetch_buffer_20261010/`：取指缓冲回归、监视器及边界测试。
- `D:/architect/verification/exp9-to-exp11-mycpu-8b12d05/`：补丁应用验证和最新时序报告副本。

当前工程报告位置：

- 功能仿真：`soc_verify/soc_bram/run_vivado/project/loongson.sim/sim_1/behav/xsim/simulate.log`。
- 布线时序：`soc_verify/soc_bram/run_vivado/project/loongson.runs/impl_1/soc_lite_top_timing_summary_routed.rpt`。

这些生成文件均按既有规则忽略。再次运行会更新报告，保留历史结果时应先另存。

## 相对 exp9 的 CPU 补丁

最新本地补丁包目标为 `8b12d05`，位于 `patch/exp9-to-exp11-8b12d05/`，
压缩包为 `patch/exp9-to-exp11-8b12d05.zip`。本次只提交本 README，补丁包未纳入 Git；
需要分享补丁时请单独发送压缩包。根目录或 `patch/` 顶层的旧同名补丁不包含最新取指改造。

- `exp9-to-exp11-mycpu-series.patch`：9 个 commit 的邮件补丁，覆盖 exp10 和 exp11；
  `commits/` 提供同一序列的逐 commit 文件。
- `exp9-to-exp11-mycpu-total.patch`：从 exp9 到当前 CPU 的单个总 diff。
- `manifest.json`：源提交映射和目标文件 SHA-256；包内 `README.md` 提供应用说明。

两种形式任选一种，不重复应用。已分别在全新 exp9 基线中执行 `git am` 和 `git apply`，
应用后的四个 CPU 文件均与 `8b12d05` 逐字节一致。补丁仅包含 `myCPU/`，不包括 IP 配置、
程序镜像和参考轨迹；复现实验时仍需配套本分支的完整环境。

## 本机工程与复现

使用 Vivado 2025.1，从脚本所在目录创建工程：

```powershell
Set-Location D:/architect/exp11/soc_verify/soc_bram/run_vivado
& 'D:/vivado/2025.1/Vivado/bin/vivado.bat' -mode batch -source create_project.tcl
```

生成工程为 `project/loongson.xpr`，器件为 `xc7a200tfbg676-1`，仿真顶层为 `tb_top`。
指令 RAM 初始化使用本实验的 `func/obj/inst_ram.coe`。

本机完整回归脚本可从以下目录运行；脚本会更新该目录中的工程及测试日志，
需要保留旧结果时请先另存日志和输入哈希清单：

```powershell
Set-Location D:/architect/verification/exp11_full_20261009
& 'D:/vivado/2025.1/Vivado/bin/vivado.bat' -mode batch -source run.tcl -log full.log -journal full.jou
```

若需要重新编译测试程序，在配置好 LoongArch32r 工具链的 Linux/WSL 中进入 `func/`，
使用 `make EXP=11`；改变测试程序后应同步更新程序镜像与匹配的参考轨迹。

## 初始化记录（2026-10-09）

初始化时，四个 CPU 文件与 exp10 基线逐字节一致；exp11 原有非 IP 文件保持原始内容，
预编译镜像包含 n1–n46 测试入口。Vivado 已成功运行原 `create_project.tcl` 创建工程。
原始 IP 配置与文件 SHA-256 清单保存在本机 `D:/architect/tmp/exp11-init-original/`。
这些是初始化时的检查结果，不表示后续修改后的 CPU 仍与 exp10 相同。

## 后续验收

当前功能仿真及所设时序约束已通过。后续使用匹配当前源码与实现结果的比特流完成
exp11 上板验证；再次修改源码后重新进行功能回归和实现时序检查。
