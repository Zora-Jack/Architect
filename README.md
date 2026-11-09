# 实验十五：为五级流水线 CPU 添加 AXI 总线接口

本实验基于 exp14 的五级 LoongArch 流水线 CPU，按照《CPU 设计实战：LoongArch 版》§8.5.2，在取指、数据两组类 SRAM 接口与 SoC 之间接入一个 2×1 AXI 转接桥。实验使用 `soc_axi` 环境运行固定延迟功能测试。

## RTL 结构

[`mycpu_top.v`](myCPU/mycpu_top.v) 对外提供一组 AXI 主接口和写回调试端口，内部连接 [`mycpu_core.v`](myCPU/mycpu_core.v) 与 [`sram_axi_bridge.v`](myCPU/sram_axi_bridge.v)。核心中的 IF、ID、EX、MEM、WB 各自独立成模块。EX 发起数据访问，MEM 等待访问完成。

| 访问 | 转接桥的处理 |
| --- | --- |
| 取指 | 以 `ARID=0` 发单拍读。若桥已接下取指但 AR 暂时被占用，先保存地址和访问大小。 |
| Load | 以 `ARID=1` 发单拍读。取指和 load 同拍到达时，load 优先使用 AR。桥按 `RID` 分别缓存返回值，再通知对应的类 SRAM 端口。 |
| Store | 接下写请求时保存地址、大小、数据和字节选通。AW 和 W 独立握手，各自完成后撤下对应的 `VALID`。收到 B 响应后向 MEM 给出一次 `data_sram_data_ok`。 |

一笔写尚未收到 B 响应时，桥暂停发起新的读地址请求。已发出的读仍可通过 R 通道返回。

## 重建 Vivado 工程

已验证的工具版本为 **Vivado 2025.1**，目标器件为 **xc7a200tfbg676-1**。保留仓库目录结构，以便 AXI RAM 找到 [功能测试镜像](func/obj/inst_ram.coe)，测试平台找到 [参考写回轨迹](gettrace/golden_trace.txt)。

首次建工程时，在 Vivado Tcl Console 中进入本仓库的 `soc_verify/soc_axi/run_vivado` 目录，执行以下命令。已有工程可直接打开该目录下的 `project/loongson.xpr`，跳过第一行；[建工程脚本](soc_verify/soc_axi/run_vivado/create_project.tcl) 使用了 `create_project -force`。

```tcl
source create_project.tcl
set_property top soc_lite_top [get_filesets sources_1]
set_property top tb_top [get_filesets sim_1]

report_ip_status
foreach ip [get_ips] {
    if {[get_property IS_LOCKED $ip]} {
        upgrade_ip $ip
    }
}
generate_target all [get_ips]
update_compile_order -fileset sources_1
update_compile_order -fileset sim_1
```

从仓库中的 IP 配置重建时，Vivado 2025.1 下曾需要升级 `axi_crossbar_1x2`、`axi_ram` 和 `clk_pll`。若行为仿真在展开阶段报 `Module <axi_crossbar_1x2> not found` 或 `Module <axi_ram> not found`，先检查 IP 状态并生成输出产物，再重新启动仿真。

## 功能验证

在 Vivado 中选择 **Run Simulation → Run Behavioral Simulation**，进入 XSim 后执行 `run all`。课程的 [测试平台](soc_verify/soc_axi/testbench/mycpu_tb.v) 将 CPU 写回信息与参考轨迹比对。检查功能点 1 至 58 是否依次通过，并确认末尾出现 `Test end!` 和 `----PASS!!!`。

使用提交 `fc963d7` 对应的 bridge RTL，在官方 `soc_axi` 环境中完成了固定延迟功能仿真。58 个功能点全部通过，仿真在 **7,099,825 ns** 正常结束。

指导书的上板验证步骤为：以 `soc_lite_top` 为顶层完成综合、实现和码流生成，下载后将 8 个拨码开关设为**高 4 个拨下、低 4 个拨上**，复位并检查 `func` 运行结果。上述 58/58 为 XSim 仿真记录。
