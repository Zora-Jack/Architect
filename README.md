# 实验 11：转移指令和访存指令添加

本目录使用独立 Git 仓库和 `exp11` 分支，提交历史与 exp10 独立。
远程分支：[Zora-Jack/Architect — exp11](https://github.com/Zora-Jack/Architect/tree/exp11)。

已完成本实验新增的 10 条指令，累计支持 46 条指令。功能实现版本已通过官方
n1–n46 完整功能仿真和参考写回轨迹比对；此后进行了控制逻辑合并及无用信号清理，
最新清理版本尚未重新运行完整回归。exp11 尚未完成综合、时序检查和上板验证。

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

## 控制逻辑整理（截至 2026-10-10）

- 用 `inst_cond_br` 统一六条条件分支的源寄存器选择、禁止写回和目标地址选择。
- `rf_r2_used` 复用 `inst_cond_br`、`is_mul`、`is_div`，避免重复列出同类指令。
- 删除 `load_op`、`ex_mem_mem_we`、`ex_mem_rkd_value`、`need_si16` 的无用声明及相应赋值。
- 保留分步的组合逻辑：load 数据选择、符号扩展、最终结果选择均使用 `wire + assign`。

历史核查表明，`ex_mem_mem_we` 和 `ex_mem_rkd_value` 曾在 exp7 的 `56e1126`
（`simple pipeline one`）中驱动内存接口；在 `13da931`（`complete simulation of exp7`）
将访问改为由 EX 阶段发出后，成为未使用的流水寄存器。`need_si16` 和 `load_op`
在本地可见的 exp7–exp10 相关历史中没有实际读取点。

## 测试记录

| 测试 | 结果与范围 |
| --- | --- |
| 分支定向测试 | 784 组通过；控制逻辑合并并删除 `load_op`、`ex_mem_mem_we` 后再次通过 |
| store 定向测试 | 210 组存储用例和 425 项有效性、阻塞及非 store 写保护检查通过 |
| 官方完整功能仿真（2026-10-09） | n1–n46 全部 PASS，官方参考写回轨迹比对通过；仿真在 1,383,315 ns 正常结束，Vivado 退出码为 0 |

完整仿真使用原始 exp11 程序镜像、`golden_trace.txt` 及真实乘除法和 RAM IP 仿真模型，
未使用占位 IP 或强制 CPU 信号。测试平台副本只调整参考轨迹路径、添加文件打开检查，
并关闭 VCD 输出，保留官方测试与比较逻辑。

完整测试发生在后续控制逻辑整理之前；最后删除 `ex_mem_rkd_value`、`need_si16` 后，
尚未重新编译或运行仿真，不将早先结果记为最新源码的重新验收。
已完成的完整仿真未出现编译错误、功能错误或轨迹不一致；工具提示包括 IP 路径迁移、
原测试平台空语句及 RAM 行为模型对碰撞行为的建模限制。

本机测试材料位于仓库外，不随本分支推送：

- `D:/architect/verification/exp11_branch_smoke/`：分支定向测试。
- `D:/architect/verification/exp11_store_smoke/`：store 定向测试。
- `D:/architect/verification/exp11_full_20261009/`：完整测试脚本、日志、说明和输入 SHA-256 清单。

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

重新验证最新清理版本后，进行综合实现、时序检查、生成比特流并完成 exp11 上板验证。
