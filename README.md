# 实验 22 · 集成 DCache 与脏行写回

以实验 21 的 ICache 和 AXI 桥为基线，数据端改接独立的 DCache。两份 Cache 共用一个 AXI 桥，按写、数据读、指令读的顺序仲裁。

## 复现

在 Vivado 2025.1 命令行中使用干净的检出目录。课程程序、参考 trace 和五个 IP 的 XCI 均已包含。两个实验分别克隆到不同目录，避免复用同名 Vivado 工程。

```sh
git clone -b exp22 --single-branch https://github.com/Zora-Jack/Architect.git exp22
cd exp22/soc_verify/soc_axi/run_vivado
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

在仓库根目录运行以下命令，跳过课程环境和继承的 RTL，只看本次改动。重点检查数据端接线和写通道复位。单独执行 `git show 8acf8fa` 可查看启动修复。

```sh
git log --reverse --oneline 59b7855..HEAD
git diff 59b7855 HEAD -- myCPU
```

- [mycpu_top.v](myCPU/mycpu_top.v) 把原来的数据直通路径换成 u_dcache。写请求在 LOOKUP 提前应答，CPU 收到 data_ok 时外部写事务可能尚未结束。
- [cache.v](myCPU/cache.v) 采用写回、写分配。命中写经过单项写缓冲，缺失写在填充时按字节合并。替换脏行时用旧 Tag 拼出写回地址，再用新 Tag 读入新行。旁路写不分配。
- [sram_axi_bridge.v](myCPU/sram_axi_bridge.v) 在 B 响应前阻止后续读越过写回。复位清 mask_q，WVALID 无效时输出零掩码，受反压时保持有效数据和掩码。

定向测试先修改 0x1000 的字节和半字，再读同组不同标签的 0x2000 和 0x3000，迫使旧行写回。重读 0x1000 应得 0x00555578。随后将 DATM 改为旁路，向偏移 3 写入 0x55，内存应为 0x55555578。

## 启动回归

旧版 RTL 通过功能测试，但布线后网表在 0x1C000000 首次读到 0x00000000。保持原布局布线，仅将 mask_q 四位 INIT 从 1 改成 0，首字恢复为 0x02BFFC0C。修复后网表首次计分为 0x01000001。此对照确认初值影响启动，无法单凭 WSTRB 推断发生了 AXI 写事务。网表检查覆盖启动和第一项，完整 72 项使用 RTL 仿真。

## 验证结果

| 项目 | 结果 |
| --- | --- |
| 课程功能仿真 | 默认配置 72/72，n72 在 10,824,005 ns 通过。另测短、长随机延迟，均通过 72 项。 |
| Cache 定向仿真 | 5 次指令整行读、16 次指令命中、4 次数据整行读、1 次脏行写回、2 次总线写，7 项数据检查通过。 |
| 已上板版本的 50 MHz 实现 | WNS +0.668 ns，WHS +0.049 ns。重新实现的时序可能有差异。 |
| FPGA | XC7A200T 上板通过。数码管目标值为 `48000048`，高、低字节均为十进制 72。 |
