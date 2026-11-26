# 实验 18　添加 TLB 相关指令和 CSR

按指导书第 9.5.2 节，已将 exp17 的 16 项 TLB 集成到 exp16 的 AXI CPU，并实现五条 TLB 管理指令。官方 AXI SoC 的 70 个功能测试点已在 Vivado 2025.1 XSim 中连续通过。综合实现、生成比特流和上板验证待完成。

## 实现与提交

基线提交 `f1dcb01` 使用 exp16 的 AXI CPU（`07693eb`）和 exp17 的 TLB（`eb8575a`），并保留执行级所需的乘除法 IP 配置。四个功能提交按以下顺序开发和验收。

| 提交 | 实现 | 官方仿真进度 |
| --- | --- | --- |
| `044aac8` | 实现 TLBIDX、TLBEHI、TLBELO0、TLBELO1、ASID、TLBRENTRY；TLBWR 在 WB 按索引写表，TLBRD 按索引读表并更新 CSR。加入后续指令的重取控制。 | n1～n59 |
| `e7ad3e1` | TLBFILL 复用 WB 写端口，在写入沿取计数器低 4 位选择槽号。 | n1～n60 |
| `d8273c0` | TLBSRCH 在 EX 复用访存查找端口，等待前序指令更新查询所需的 CSR；WB 按命中结果更新 TLBIDX。 | n1～n61 |
| `4570214` | INVTLB 在 EX 根据操作码、ASID 和虚地址使匹配表项失效。n62～n68 覆盖七种合法操作，n69 检查非法操作码异常，n70 检查 4 MB 页。 | n1～n70 |

## 运行功能仿真

1. 在 Vivado Tcl Console 中将工作目录切换到 `soc_verify/soc_axi/run_vivado/`，执行 `source create_project.tcl`。脚本会加入 CPU、SoC、测试平台和 IP 配置，并将仿真顶层设为 `tb_top`。
2. 如有锁定的 IP，按指导书附录 D.4 升级并生成仿真所需的输出文件。保留实验包的目录结构，AXI RAM 使用 `func/obj/inst_ram.coe` 初始化，测试平台从 `gettrace/golden_trace.txt` 读取参考写回记录。
3. 启动行为仿真（Run Behavioral Simulation），在 Tcl Console 执行 `run all`。检查功能点 01～70 是否依次报告 PASS，并核对最终结果。

本次完整运行中，n70 在 7,411,055 ns 通过，随后测试平台输出：

```text
----[7411055 ns] Number 8'd70 Functional Test Point PASS!!!
==============================================================
Test end!
----PASS!!!
```
