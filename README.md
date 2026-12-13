# 实验 21 · 集成 ICache 和 AXI 突发传输

以实验 19（232c315）的 AXI CPU 为基线，接入实验 20 的两路组相联 Cache。取指允许整行填充，数据端仍然单拍直通。

## 复现

在 Vivado 2025.1 命令行中使用干净的检出目录。课程程序、参考 trace 和五个 IP 的 XCI 均已包含。两个实验分别克隆到不同目录，避免复用同名 Vivado 工程。

```sh
git clone -b exp21 --single-branch https://github.com/Zora-Jack/Architect.git exp21
cd exp21/soc_verify/soc_axi/run_vivado
vivado -mode batch -source verify.tcl
```

脚本创建工程，升级锁定的 IP，生成乘除法 IP 的仿真依赖，依次运行两个测试。分别检查 `DIRECTED PASS` 和 `----PASS!!!`。结果保存在 `project/loongson.sim/<仿真集>/behav/xsim/simulate.log`。

| 仿真集 | 顶层 | 检查内容 |
| --- | --- | --- |
| cache_sim | cache_check | [定向测试](verification/cache_check.sv) 配置 CRMD，施加总线反压并改变 AW、W 握手顺序 |
| sim_1 | tb_top | 课程 AXI SoC 逐条对比写回 trace，检查 n1 至 n72 |

已有工程直接打开 `project/loongson.xpr`，选择对应的仿真集后运行 Run All。生成 bit 时选择 `soc_lite_top`，执行 Generate Bitstream。若只需创建工程，可在同一目录的 Vivado Tcl Console 执行 `source create_project.tcl`。工程创建脚本会拒绝覆盖已有工程。Vivado 升级 IP 可能改写本地 XCI，提交前请检查差异。

Windows 下建议使用短英文路径。若 IP 子进程报告目录创建错误，可在启动 Vivado 前将当前终端的 TEMP 和 TMP 指向已有的可写英文目录。

## 代码检查

在仓库根目录运行以下命令，跳过课程环境和继承的 RTL，只看本次改动。分别查看属性、Cache 和桥的提交，数据端应保持单拍直通。

```sh
git log --reverse --oneline 3ac1bf0..HEAD
git diff 3ac1bf0 HEAD -- myCPU
```

- [mycpu_core.v](myCPU/mycpu_core.v) 和 [csr.v](myCPU/csr.v) 分别为取指、访存选择 CRMD、DMW 或 TLB 的存储属性。只有 MAT 为 01 时允许缓存。
- [cache.v](myCPU/cache.v) 使用两路、256 组、16 B 行，共 8 KiB。同步 RAM 从 RTL 推断，复位逐组清有效位。读缺失在目标字返回时应答，最后一拍才置整行有效。
- [mycpu_top.v](myCPU/mycpu_top.v) 将取指接入 u_icache。数据读等 d_valid，数据写等 B 响应产生的 wr_done。
- [sram_axi_bridge.v](myCPU/sram_axi_bridge.v) 仅允许一笔未完成事务。整行读取为 INCR，ARLEN=3，ARSIZE=2，按四次有效握手接收数据。

本分支保留已上板的实验 21 RTL。桥的 mask_q 在首次写入前未显式复位。将桥移植到后续设计时应使用实验 22 的复位与 WSTRB 门控修复。

## 验证结果

| 项目 | 结果 |
| --- | --- |
| 课程功能仿真 | 默认配置 72/72，n72 在 10,836,045 ns 通过。另测短、长随机延迟，均通过 72 项。 |
| Cache 定向仿真 | 5 次指令整行读、16 次指令命中、0 次数据整行读、0 次脏行写回、3 次总线写，7 项数据检查通过。 |
| 已上板版本的 50 MHz 实现 | WNS +0.185 ns，WHS +0.017 ns。重新实现的时序可能有差异。 |
| FPGA | XC7A200T 上板通过。数码管目标值为 `48000048`，高、低字节均为十进制 72。 |
