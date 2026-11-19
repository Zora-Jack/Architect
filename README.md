# 实验 18　添加 TLB 相关指令和 CSR

按指导书第 9.5.2 节建立开发基线。 `myCPU/` 中的 AXI CPU 来自 exp16 的 `07693eb`，其中的 `tlb.v` 来自 exp17 的 `eb8575a`。执行级使用的 `mul_ip.xci` 和 `div_ip.xci` 随 CPU 迁入。

在 `soc_verify/soc_axi/run_vivado/` 目录下打开 Vivado Tcl Console，执行 `source create_project.tcl` 创建工程。脚本会加入 CPU 源码和 IP 配置。功能测试使用 exp18 下载包中的 `func/obj/inst_ram.coe` 和 `gettrace/golden_trace.txt`。

本次提交是开发起点。后续需将 TLB 接入 CPU，实现 TLBSRCH、TLBRD、TLBWR、TLBFILL、INVTLB 和对应 CSR，再运行 exp18 的 70 个功能测试点并上板验证。
