# 实验 19　添加 TLB 相关异常支持

按指导书第 9.5.3 节，以 exp18 的提交 `4b43fed` 为开发起点。`myCPU/` 继承该版本的 AXI CPU、TLB、相关指令与 CSR，执行级使用的 `mul_ip.xci` 和 `div_ip.xci` 随 CPU 迁入。

在 `soc_verify/soc_axi/run_vivado/` 目录下打开 Vivado Tcl Console，执行 `source create_project.tcl` 创建工程。功能测试使用 exp19 随包提供的 `func/obj/inst_ram.coe` 和 `gettrace/golden_trace.txt`。本实验新增的两个测试点为 n71（TLB 异常）和 n72（直接映射窗口）。

## 地址翻译与异常

pre-IF 使用 TLB 的 `s0` 端口翻译取指地址，EX 使用 `s1` 端口翻译 load/store 地址。直接地址模式下使用原地址；映射模式下优先匹配 DMW0/DMW1，窗口未命中时查 TLB。取指和访存支持 TLB 重填、页无效、页特权等级不合规及适用于 store 的页修改异常。发生异常时屏蔽本次总线请求，并在 WB 记录故障指令 PC 和故障虚地址。

## 50 MHz 上板版本

实际跳转的条件分支以及 `b`、`bl`、`jirl` 生效时，IF 在时钟沿把目标写入 `pc`，当拍取消旧路径取指，最早在下一拍翻译并请求目标指令。取指 TLB 的输入来自寄存后的 PC，使 ID 的分支判断和目标页翻译分处两个时钟周期。

| 验证项目 | 结果 |
| --- | --- |
| 官方 AXI SoC 功能仿真 | Vivado 2025.1 XSim 连续通过 n1～n72。n72 在 7,493,535 ns 报告 PASS，随后测试平台输出 `----PASS!!!`。 |
| 分支定向仿真 | 前序数据访问等待 5 拍的用例通过。跳转生效当拍屏蔽取指，`b` 和 `jirl` 均在下一拍接受目标请求。 |
| 50 MHz 综合与实现 | 布线后 WNS = +0.682 ns，TNS = 0.000 ns，WHS = +0.023 ns。建立和保持时间违例端点均为 0。 |
| FPGA 上板验证 | 通过，结果由实验者在开发板上确认。 |
