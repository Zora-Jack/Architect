# LoongArch32 CPU · 从五级流水线到双发射

[课程实验索引](#课程实验索引) · [复现课程基线](#复现课程基线) · [性能优化竞赛报告](perf22/README.md) · [复现优化版](perf22/README.md#复现优化版)

课程部分按《CPU 设计实战：LoongArch 版》的实验 7～22 组织，从 20 条基本指令逐步加入前递、异常、中断、AXI、TLB 与独立的指令和数据 Cache。`exp22` 是课程验收版。两个竞赛分支从这份设计独立出发，分别探索指令配对和顺序双发射。

## 选择版本

| 分支 | 阅读入口 | CoreMark/MHz | DMIPS/MHz | 同频综合加速 |
|---|---|---:|---:|---:|
| [exp22](https://github.com/Zora-Jack/Architect/tree/exp22) | [课程基线与 Cache 集成](https://github.com/Zora-Jack/Architect/tree/exp22/myCPU) | 2.09 | 0.73 | 1.0000× |
| [codex/final](https://github.com/Zora-Jack/Architect/tree/codex/final) | [分支预测、配对发射与数据前递](https://github.com/Zora-Jack/Architect/tree/codex/final/myCPU) | 3.03 | 1.16 | 1.5178× |
| [antig/final](https://github.com/Zora-Jack/Architect/tree/antig/final) | [顺序双发射、四路取指与双端口 DCache](https://github.com/Zora-Jack/Architect/tree/antig/final/myCPU) | **4.28** | **1.68** | **2.1709×** |

三版均在 XC7A200T 上以 50 MHz 运行。两份优化版均通过实板无延迟、短延迟、长延迟三档各 72 项功能测试。综合加速按两项每 MHz 成绩相对原版的几何平均计算。

**阅读竞赛代码时请注意**　两个分支保留了实际验收的提交，之后追加了许可材料，分支根目录 README 沿用课程基线说明。优化版实测、25 次提交的逐步收益和资源代价见[决赛报告](perf22/README.md)。可直接比较 [Codex 与原版](https://github.com/Zora-Jack/Architect/compare/652fac57f629487f8884280e1b93bd6b69675392...dfbe74d6dd4de08302d2a38aaa60c6cfd4f472fc) 或 [Antig 与原版](https://github.com/Zora-Jack/Architect/compare/652fac57f629487f8884280e1b93bd6b69675392...dd3bff5cb49aef8e90651370bd9c3ab2acf92d8c)。

## 贡献者与许可

| 贡献者 | 代表性工作 |
|---|---|
| [Zora-Jack](https://github.com/Zora-Jack) | [取指缓冲](https://github.com/Zora-Jack/Architect/commit/8b12d05)、AXI 接口、[TLB 异常处理](https://github.com/Zora-Jack/Architect/commit/f440150)、性能竞赛与实板结果整理 |
| [RuihanJia](https://github.com/RuihanJia) | [异常与计时器](https://github.com/Zora-Jack/Architect/commit/fc74b0f)、[双路组相联 Cache](https://github.com/Zora-Jack/Architect/commit/2ab35c8)、[DCache 集成](https://github.com/Zora-Jack/Architect/commit/4ab02db)和[性能工程导出](https://github.com/Zora-Jack/Architect/commit/71747d6) |

双方有权授权的原创代码与文档采用 [Apache-2.0](LICENSE)。课程材料、第三方代码、厂商 IP 和基准程序的适用范围见 [第三方声明](THIRD_PARTY_NOTICES.md) 与 [NOTICE](NOTICE)。实板成绩为项目组自测。

## 从哪里开始

- **复现课程验收**　直接检出 [exp22](https://github.com/Zora-Jack/Architect/tree/exp22)。该分支提供 RTL、课程测试程序、参考轨迹和 Vivado 脚本。
- **学习流水线**　对照 [exp7](https://github.com/Zora-Jack/Architect/tree/exp7)、[exp8](https://github.com/Zora-Jack/Architect/tree/exp8) 和 [exp9](https://github.com/Zora-Jack/Architect/tree/exp9)，观察相邻指令的数据依赖如何从软件插入 NOP 过渡到硬件阻塞和前递。
- **单独验证存储模块**　[exp17](https://github.com/Zora-Jack/Architect/tree/exp17) 和 [exp20](https://github.com/Zora-Jack/Architect/tree/exp20) 分别提供 TLB 和 Cache 的独立验证环境。两者随后接入 CPU。

## 课程实验索引

每个实验分支保留当时的源码和配套环境。`main` 仅用于导航。下表按设计演进顺序排列，部分分支拥有独立的 Git 提交历史。

| 阶段 | 实验 | 这一阶段解决的问题 |
| --- | --- | --- |
| 基础流水线 | [07](https://github.com/Zora-Jack/Architect/tree/exp7) | 划分 IF、ID、EX、MEM、WB 五级，运行插入 NOP 的测试程序 |
| | [08](https://github.com/Zora-Jack/Architect/tree/exp8) | 检测 RAW 相关，阻塞前端并冲刷错误路径 |
| | [09](https://github.com/Zora-Jack/Architect/tree/exp9) | 从 EX、MEM、WB 前递数据，处理 Load-use 等待 |
| 指令与异常 | [10](https://github.com/Zora-Jack/Architect/tree/exp10) | 扩展算术逻辑、乘法、除法和取余指令 |
| | [11](https://github.com/Zora-Jack/Architect/tree/exp11) | 扩展转移、字节和半字访存指令 |
| | [12](https://github.com/Zora-Jack/Architect/tree/exp12) | 实现 CSR 访问、系统调用异常与异常返回 |
| | [13](https://github.com/Zora-Jack/Architect/tree/exp13) | 扩展异常处理，支持中断和计数器指令 |
| 总线接口 | [14](https://github.com/Zora-Jack/Architect/tree/exp14) | 用类 SRAM 握手接口处理可变访存延迟 |
| | [15](https://github.com/Zora-Jack/Architect/tree/exp15) | 接入 AXI 总线，处理独立的地址、数据和响应通道 |
| | [16](https://github.com/Zora-Jack/Architect/tree/exp16) | 在 AXI 随机延迟下验证流水线和总线交互 |
| 地址翻译 | [17](https://github.com/Zora-Jack/Architect/tree/exp17) | 独立实现 16 项双页 TLB，支持取指和访存并行查找 |
| | [18](https://github.com/Zora-Jack/Architect/tree/exp18) | 将实验 17 的 TLB 接入实验 16 的 CPU，增加 TLB 指令和 CSR |
| | [19](https://github.com/Zora-Jack/Architect/tree/exp19) | 完善地址翻译、权限检查和 TLB 异常处理 |
| Cache | [20](https://github.com/Zora-Jack/Architect/tree/exp20) | 独立实现双路组相联 Cache，验证命中写、缺失回填和脏行替换 |
| | [21](https://github.com/Zora-Jack/Architect/tree/exp21) | 将实验 20 的 Cache 接入实验 19 的取指通路，支持 AXI 突发读 |
| | **[22](https://github.com/Zora-Jack/Architect/tree/exp22)** | 接入 DCache，完成脏行写回、非缓存访问和 FPGA 性能测试 |

## exp22 存储通路

[CPU 顶层](https://github.com/Zora-Jack/Architect/blob/exp22/myCPU/mycpu_top.v)分别实例化 ICache 和 DCache。两者复用同一个 [Cache 模块](https://github.com/Zora-Jack/Architect/blob/exp22/myCPU/cache.v)，通过[共享 AXI 桥](https://github.com/Zora-Jack/Architect/blob/exp22/myCPU/sram_axi_bridge.v)访问外部存储和外设。

- **取指**　ICache 命中时直接返回指令，缺失时按行读取。
- **数据访问**　DCache 采用写回和写分配。写命中进入写缓冲，写缺失在回填时按字节合并，替换脏行时先写回旧数据。
- **总线与外设**　AXI 桥按写、数据读、指令读的顺序仲裁。非缓存访问绕过 Cache 分配，写响应返回前阻止后续总线请求越过该写操作。

## exp22 验证与性能

实验 22 的 RTL 在无延迟、短延迟和长延迟三种配置下均通过 72 项功能测试。FPGA 上调节访存延迟并复位后，数码管显示 `48000048`。布线后网表另做了启动和首次计分检查，详见[启动回归](https://github.com/Zora-Jack/Architect/tree/exp22#启动回归)。

| 基准程序 | 50 MHz FPGA 长测试 | 每 MHz 成绩 |
| --- | ---: | ---: |
| CoreMark | 104.47 iterations/s | 2.09 CoreMark/MHz |
| Dhrystone 2.1 | 63,694.23 Dhrystones/s | 0.73 DMIPS/MHz |

以上为[验收版本](https://github.com/Zora-Jack/Architect/commit/652fac57f629487f8884280e1b93bd6b69675392)记录的实板成绩。100 MHz 短仿真使用不同的迭代次数，结果与校验信息见[性能测试记录](https://github.com/Zora-Jack/Architect/tree/exp22#性能测试)。

## 复现课程基线

在 Vivado 2025.1 命令行中运行以下命令，使用新目录创建功能工程并执行 [Cache 定向测试](https://github.com/Zora-Jack/Architect/blob/exp22/verification/cache_check.sv)和课程 AXI SoC 功能仿真。

```sh
git clone --single-branch --branch exp22 https://github.com/Zora-Jack/Architect.git exp22
cd exp22/soc_verify/soc_axi/run_vivado
vivado -mode batch -source verify.tcl
```

两项仿真分别检查 `DIRECTED PASS` 和 `----PASS!!!`。性能测试需回到 `exp22` 仓库根目录，用 Python 3.9 或更高版本将[性能工程](https://github.com/Zora-Jack/Architect/blob/exp22/verification/export_perf.py)导出到尚不存在的目录。

```sh
python verification/export_perf.py ../exp22-perf
```

导出脚本读取已提交的 HEAD。运行 CoreMark、切换 Dhrystone 及上板操作见 [exp22 使用说明](https://github.com/Zora-Jack/Architect/tree/exp22#性能测试)。复现其他阶段时，请使用对应分支的程序镜像、参考轨迹和工程脚本。
