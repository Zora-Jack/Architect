# 实验 19　添加 TLB 相关异常支持

按指导书第 9.5.3 节，以 exp18 的提交 `4b43fed` 为开发起点。`myCPU/` 继承该版本的 AXI CPU、TLB、相关指令与 CSR，执行级使用的 `mul_ip.xci` 和 `div_ip.xci` 随 CPU 迁入。

在 `soc_verify/soc_axi/run_vivado/` 目录下打开 Vivado Tcl Console，执行 `source create_project.tcl` 创建工程。功能测试使用 exp19 随包提供的 `func/obj/inst_ram.coe` 和 `gettrace/golden_trace.txt`。本实验新增的两个测试点为 n71（TLB 异常）和 n72（直接映射窗口）。

后续按第 9.4 节在取指和访存路径接入地址翻译，补充 DMW0、DMW1 和 TLB 相关异常，再进行 AXI 功能仿真及上板验证。
