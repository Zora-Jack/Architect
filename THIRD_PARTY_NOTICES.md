# Architect · 授权范围与第三方声明

[项目首页](https://github.com/Zora-Jack/Architect) · [Apache License 2.0](LICENSE) · [署名说明](NOTICE)

## 项目原创部分

Zora-Jack 与 RuihanJia 将各自在本项目中享有权利的原创贡献按 **Apache-2.0** 授权。范围包括 `main`、`exp7` 至 `exp22`、`codex/final` 与 `antig/final` 中的原创 RTL、验证及构建脚本、文档和优化改动。开发者与具体改动见各分支 Git 历史。

项目包含基于实验起始代码的修改。第三方文件及混合文件中原有的第三方部分保留各自条款。不能仅凭目录名、文件缺少版权头或 GitHub 的仓库许可证标签推定这些部分采用 Apache-2.0。本文件汇总多条分支的依赖，具体以所在分支实际包含的文件为准。

## 随附组件

| 材料与来源 | 位置和版本 | 适用条款与再分发提示 |
|---|---|---|
| 龙芯中科 Loongson Technology Corporation Limited，2016 | `gettrace/src/`、`soc_verify/` 与 `verification/perf/` 内含龙芯三条款声明的 Verilog 文件 | [BSD-3-Clause 原文](LICENSES/BSD-3-Clause-Loongson.txt)。保留版权、条件和免责条款。分发相应二进制时在随附材料中重现这些内容，不得擅用权利人或贡献者的名称背书。 |
| GNU C Library，Free Software Foundation, Inc.，1991–2018 | `func/include/sysdep.h` | [LGPL-2.1-or-later](LICENSES/LGPL-2.1-or-later.txt)。保留文件头和许可文本。如修改，按条款标记修改和日期。分发相关目标文件、链接产物或固件时，另核对适用的源码、重链接及通知义务。 |
| CoreMark®，Embedded Microprocessor Benchmark Consortium (EEMBC)，2018 | `func/perf/coremark/upstream/` 的 8 个文件与 [EEMBC 4ee6ecaa9a](https://github.com/eembc/coremark/tree/4ee6ecaa9a) 一致 | 源码适用 Apache-2.0。保留目录内的 `LICENSE.md`，其中还含[商标使用条件](https://github.com/eembc/coremark/blob/4ee6ecaa9a/LICENSE.md)。移植层与上游文件分开。 |
| Dhrystone 2.1，Reinhold P. Weicker | `func/perf/dhrystone/upstream/` 下的 `dhry.h`、`dhry_1.c`、`dhry_2.c` | 保留作者说明。随附源码未给出明确的统一再分发许可。项目作者不对这三份文件另行授权，请在再分发前核实权利依据。 |

龙芯声明适用的典型文件有 `bridge_1x2.v`、`confreg.v`、`soc_lite_top.v`、`tb_top.v`、`mycpu_tb.v`、`sram_wrap.v`、`axi_wrap.v` 和 `axi_wrap_ram.v`。认定依据是具体文件的版权头。未带同一声明的参考 CPU、实验程序和固件不能自动套用此许可。

## 课程、工具和生成文件

- **实验环境**来自《CPU 设计实战：LoongArch 版》配套的[龙芯本地 FPGA 教学环境](https://gitee.com/loongson-edu/cdp_ede_local)及课程配套材料。课程组已同意公开本项目。起始代码、参考 CPU、测试题、汇编、镜像、参考轨迹和板卡约束等仍受各自来源条款约束。课程公开同意不扩大第三方的许可范围。
- **AMD / Xilinx** 的 Vivado、IP 核、`.xci` 配置、厂商模型及输出产品应按[对应工具和 IP 协议](https://www.amd.com/en/products/adaptive-socs-and-fpgas/intellectual-property/license.html)处理。历史快照中存在厂商网表、检查点与 C 模型压缩包，项目作者无法授予这些材料的再分发权。请使用合法授权的工具自行生成，并在分发前核对具体组件与版本的条款。
- **测试数据**用于同一实验平台的设计对比。短程序仿真不作为标准长测成绩。板上结果由项目组测得，未经 EEMBC 官方认证。公开引用须核对[上游运行和报告规则](https://github.com/eembc/coremark#readme)以及商标使用条件。对照版本以 Git 对象和 `upstream.sha256` 为准，该上游版本自带的 `coremark.md5` 对 `coremark.h` 的记录与文件不符。

## 再分发检查

1. 对 Apache-2.0 部分随附 [LICENSE](LICENSE)，保留适用的版权、专利、商标和署名声明以及 [NOTICE](NOTICE) 中的相关内容，在修改过的文件上显著说明改动。
2. 同时保留所用第三方文件的原始声明、许可文本及相应的分发材料。基准程序适配层不改变上游许可证。
3. 对条款不明的第三方材料，先取得所需许可或从分发包中移除，改为引导使用者从权利人处获取。发布源码、预编译固件和 FPGA 位流时分别核对权限。

本声明仅说明来源与已知条件，不代表第三方认可本项目或已授予额外权利。
