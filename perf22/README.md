# LoongArch exp22 CPU 性能优化竞赛决赛报告

[返回项目首页](../README.md) · [Codex 源码](https://github.com/Zora-Jack/Architect/tree/codex/final/myCPU) · [Antig 源码](https://github.com/Zora-Jack/Architect/tree/antig/final/myCPU) · [复现优化版](#复现优化版)

2026 年 12 月 26 日至 27 日 · 72 号实验箱 · XC7A200T · 50 MHz

**冠军 Antig，亚军 Codex。** 双方在同一实验板上通过三档各 72 项功能测试。按两项长测每 MHz 成绩计算，Antig 达到原版的 **2.1709 倍**，Codex 达到 **1.5178 倍**。Antig 在 CoreMark/MHz 上领先 Codex 41.25%，在 DMIPS/MHz 上领先 44.83%，综合领先 **43.03%**。

| 决赛指标 | 原始 exp22 | Codex | Antig |
|---|---:|---:|---:|
| 上板提交 | `652fac5` | `dfbe74d` | `dd3bff5` |
| CoreMark/MHz | 2.09 | 3.03 | **4.28** |
| DMIPS/MHz | 0.73 | 1.16 | **1.68** |
| 正式综合得分 | 1.0000× | 1.5178× | **2.1709×** |
| 相对原版提升 | — | +51.78% | **+117.09%** |
| CoreMark（iterations/s） | 104.47 | 151.63 | **214.13** |
| Dhrystone（Dhrystones/s） | 63,694.23 | 101,832.95 | **147,492.57** |
| 按绝对成绩复算 | 1.0000× | 1.5233× | **2.1786×** |

**最能解释差距的一次改动是 Antig 引入顺序双发射。** 这一步将其 RTL 综合加速比从 1.3482× 提高到 1.7234×，单步提高 27.84%。代价也很明显，最终性能工程中 Antig 的全 SoC LUT 用量约为 Codex 的 2.43 倍。比赛按同频性能排名，面积不计入得分。

**许可及引用**　[项目许可](../LICENSE)和[第三方声明](../THIRD_PARTY_NOTICES.md)分别说明原创部分和上游组件。成绩由项目组在实验板上测得，未经 EEMBC 官方认证。短仿真仅用于比较设计改动。

## 1. 比赛条件与计分

双方独立从 [exp22 基线](https://github.com/Zora-Jack/Architect/commit/652fac57f629487f8884280e1b93bd6b69675392) 开发。Antig 的初始化提交 `48385d2` 与 `652fac5` 的 Git 文件树相同，未计作优化。按竞赛约定，双方使用 Vivado 2025.1、`xc7a200tfbg676-1`、`soc_lite_top`、原板约束及 50 MHz CPU 时钟。每队功能版和性能版使用本队同一提交的 CPU RTL，分别装载功能固件与性能固件。

指导书第 10.2、10.4.3 节规定了 Cache 集成与 exp22 功能验证的背景。两项性能测试与下列计分规则由本次竞赛另行约定。

- **正式得分**取同板长测两项每 MHz 成绩相对原版的几何平均，两个程序权重相同。`S = √[(CoreMark/MHz ÷ 2.09) × (DMIPS/MHz ÷ 0.73)]`。
- Codex 得分为 `√[(3.03 ÷ 2.09) × (1.16 ÷ 0.73)] = 1.517804`。Antig 得分为 `√[(4.28 ÷ 2.09) × (1.68 ÷ 0.73)] = 2.170911`。
- **直接比较**使用未舍入的比值，`√[(4.28 ÷ 3.03) × (1.68 ÷ 1.16)] − 1 = 43.03%`。若改用两项绝对吞吐量计算，领先 43.02%。数码管每 MHz 读数只保留两位小数，两个口径的名次一致。

## 2. 实板验收与原始读数

### 2.1 功能测试

每一档单独复位，拨码方向按 SW7 到 SW0 排列。功能版按十六进制读，`0x48` 等于十进制 72。

| 访存延迟 | 复位拨码 | Codex | Antig |
|---|---|---|---|
| 无延迟 | 高四位下、低四位上 | `48000048`，72/72 | `48000048`，72/72 |
| 短延迟 | 全上 | `48000048`，72/72 | `48000048`，72/72 |
| 长延迟 | 全下 | `48000048`，72/72 | `48000048`，72/72 |

两队均通过 216 次测试点检查，即同一组 72 项在三种延迟下各执行一次。Codex 的原始反馈为“三档都是 48”，按最终显示的简写记录。Antig 的三档结果由实验者在汇总会话中确认。本报告汇总交付后的实板反馈。

### 2.2 性能长测

保持 SW6～SW1 向下，SW0 向下选 CoreMark、向上选 Dhrystone，换程序后复位。完成后 SW7 向下读绝对值，向上读每 MHz，切换显示时不复位。下表补足八位，转十进制后除以 100。

| 程序 | SW7 | 原版 | Codex | Antig |
|---|---|---|---|---|
| CoreMark | 下 | `00010447` | `00015163` | `00021413` |
| CoreMark | 上 | `00000209` | `00000303` | `00000428` |
| Dhrystone | 下 | `06369423` | `10183295` | `14749257` |
| Dhrystone | 上 | `00000073` | `00000116` | `00000168` |

原版取自[原始实板记录](https://github.com/Zora-Jack/Architect/blob/652fac57f629487f8884280e1b93bd6b69675392/README.md)，Codex 取自实验者发给竞赛 Agent 的两组读数，Antig 取自实验者反馈的性能长测记录。复算时 CoreMark 除以 50，Dhrystones/s 除以 1,757 再除以 50，均与显示精度相符。现有记录每队只有一组完整成绩，未记录多次复测的分布。

## 3. 从仿真到上板

公共 RTL 短测固定 100 MHz，CoreMark 运行 1 次，Dhrystone 运行 20 次。统一核对两项写回轨迹、CRC 或校验和、计时及最终 PASS。两队上板提交均通过 Cache 定向测试和无、短、长延迟三档各 72 项功能回归。短测用 `rdcntv` 周期算分，`S_RTL = √[(490130 ÷ C) × (18996 ÷ D)]`，周期越少越好。

| 版本 | CoreMark 周期 | Dhrystone 周期 | RTL 综合加速 | 实板正式得分 |
|---|---:|---:|---:|---:|
| 原版 `652fac5` | 490,130 | 18,996 | 1.0000× | 1.0000× |
| [Codex 最快及上板版](https://github.com/Zora-Jack/Architect/commit/dfbe74d6dd4de08302d2a38aaa60c6cfd4f472fc) `dfbe74d` | 341,596 | 13,235 | 1.4351× | 1.5178× |
| [Antig 最快 RTL 版](https://github.com/Zora-Jack/Architect/commit/88c78da9fe52aa1a77641ac88f4b63cc11be06f2) `88c78da` | 239,884 | 9,714 | 1.9989× | 未采用 |
| [Antig 上板版](https://github.com/Zora-Jack/Architect/commit/dd3bff5cb49aef8e90651370bd9c3ab2acf92d8c) `dd3bff5` | 240,265 | 9,860 | 1.9825× | 2.1709× |

| 每 MHz 指标 | 原版短测 → 长测 | Codex 短测 → 长测 | Antig 短测 → 长测 |
|---|---:|---:|---:|
| CoreMark/MHz | 2.04 → 2.09 | 2.93 → 3.03 | 4.16 → 4.28 |
| DMIPS/MHz | 0.60 → 0.73 | 0.86 → 1.16 | 1.15 → 1.68 |

Dhrystone 的短测与长测差异更大。长测有效计时至少 10 秒，初始化、冷缺失和预测器预热开销可能被更多迭代分摊。缺少同一程序长度下的硬件计数器对照，无法分别量化这些因素。原版的短测和长测基线也不同，不能直接把两列加速比之差当作某一项优化的收益。

## 4. 逐次优化复盘

下表按 Git 提交顺序排列，点击提交号可查看对应的代码变更。环比是综合得分相对上一行的变化，首行与原版比较。各步依赖已有架构，不能将环比相加，也不能把提交的收益直接外推到另一队。

### 4.1 Codex · 8 次提交

|序号|提交与回归|改动|CoreMark 周期|Dhrystone 周期|环比|累计加速|
|---:|---|---|---:|---:|---:|---:|
|1|[938fe9e](https://github.com/Zora-Jack/Architect/commit/938fe9e6b98966233fd59cf65638f5bc0d9ec6a5)|512 项分支目标表，预测命中时消除取指气泡|427,003|16,092|+16.40%|1.1640×|
|2|[f075bc5](https://github.com/Zora-Jack/Architect/commit/f075bc55077e8d3f6940cb0b9ba20ec42fef87b7)|从 DCache 写缓冲按字节前递给紧邻的命中读|411,857|15,860|+2.56%|1.1939×|
|3|[2c0ab04](https://github.com/Zora-Jack/Architect/commit/2c0ab0476d6c3d2a70aa9eb973c66e7762aa9db4)|加载相关的 BEQ/BNE 延至 EX 比较，前端按预测继续取指|381,563|15,286|+5.83%|1.2634×|
|4|[4da5e90](https://github.com/Zora-Jack/Architect/commit/4da5e906fec13493b0caed5c7257ea1a0ac98dcf)|商的绝对值不超过 1 时提前完成除法及取余|381,563|14,599|+2.33%|1.2928×|
|5|[8a23500](https://github.com/Zora-Jack/Architect/commit/8a23500bb387ef6e6a72b11db0ceee1afea5339f)|分离 DCache 数据组的读写端口，旁路同拍覆盖字节|372,949|14,502|+1.49%|1.3120×|
|6|[7372f9a](https://github.com/Zora-Jack/Architect/commit/7372f9af9e876edfa64516e89089c98113c071ab)|同一缓存行内的独立 BEQ/BNE 与前一条指令配对|358,077|13,447|+5.98%|1.3905×|
|7|[34cac5e](https://github.com/Zora-Jack/Architect/commit/34cac5e04b3ecade449eb93390909de1ff0c7232)|标量与配对分支采用两位饱和方向计数器|350,993|13,235|+1.81%|1.4157×|
|8|[dfbe74d](https://github.com/Zora-Jack/Architect/commit/dfbe74d6dd4de08302d2a38aaa60c6cfd4f472fc)|乘积直接前递到下一条 ALU 或访存指令的输入寄存器|341,596|13,235|+1.37%|1.4351×|

Codex 首先通过目标预测减少取指气泡，第一步就获得 16.40% 的提升。随后将加载相关分支推迟到 EX 判断，再让符合条件的分支与前一条指令配对。两次改动分别带来 5.83% 和 5.98% 的提升。除法提前结束只降低了 Dhrystone 周期，最后的乘积前递只降低了 CoreMark 周期，体现了两个程序对数据相关的不同敏感度。

### 4.2 Antig · 15 次性能优化与 2 次时序修复

|序号|提交与回归|改动|CoreMark 周期|Dhrystone 周期|环比|累计加速|
|---:|---|---|---:|---:|---:|---:|
|1|[600a468](https://github.com/Zora-Jack/Architect/commit/600a468024567d2c5a8c782eee059bde61034c50)|简单双口 BRAM 与写后读前递，消除命中写造成的存储组停顿|466,929|18,686|+3.30%|1.0330×|
|2|[8d6ca48](https://github.com/Zora-Jack/Architect/commit/8d6ca4844e686f102195fc1b9fb27cd344143d27)|用前导零计数对齐、可提前退出的基 4 除法器替换原 IP|466,929|18,018|+1.84%|1.0520×|
|3|[3cb90c4](https://github.com/Zora-Jack/Architect/commit/3cb90c4bb04763ade93685b0fa598604784c58de)|两路 BTB 与双模 BHT，在 EX 判定分支|386,672|14,507|+22.47%|1.2883×|
|4|[bb86ac4](https://github.com/Zora-Jack/Architect/commit/bb86ac436c9ebcf15f47da693178622e068e67fd)|增加 16 项推测式返回地址栈|385,379|14,321|+0.82%|1.2988×|
|5|[6cc89ad](https://github.com/Zora-Jack/Architect/commit/6cc89add530389339c032ffcf859090d8ad91604)|组合 Gshare 与双模预测器，缓存间接跳转目标|382,067|14,213|+0.81%|1.3094×|
|6|[8a28b2d](https://github.com/Zora-Jack/Architect/commit/8a28b2db5d7663bd6ea9955a3b4534684ed6cd01)|前递 EX 组合乘积，减少乘法相关停顿|372,670|14,213|+1.25%|1.3258×|
|7|[c738a61](https://github.com/Zora-Jack/Architect/commit/c738a61bb522ebfab9e168a728a383100dd9d862)|精简缺失处理状态机，优化 AXI 读地址握手及回填期间的命中访问|371,376|13,844|+1.50%|1.3457×|
|8|[0dd7078](https://github.com/Zora-Jack/Architect/commit/0dd7078ad2a40561c429bd6fa888e578af17415c)|先读回填数据，推迟脏行写回|371,149|13,802|+0.18%|1.3482×|
|9|[cfb1466](https://github.com/Zora-Jack/Architect/commit/cfb1466192bd27d56e7ab2c172a050cdb6b178e1)|引入双路顺序发射流水线|288,746|10,856|+27.84%|1.7234×|
|10|[5f84923](https://github.com/Zora-Jack/Architect/commit/5f84923a879f0eb97d6112ec6dc5779377c12900)|写回调试 FIFO 从 32 项寄存器改为 8,192 项分组 BRAM|275,895|10,857|+2.30%|1.7630×|
|11|[44470e2](https://github.com/Zora-Jack/Architect/commit/44470e270ab2513ca4c418e5ad544aa173a757a3)|部分 ALU、分支、写数据操作延后执行，支持同组结果传递|250,881|9,990|+9.32%|1.9274×|
|12|[ef37ed2](https://github.com/Zora-Jack/Architect/commit/ef37ed211d946c277a9261ca1e572a7136dc1c62)|允许第一槽 E1 分支后配对第二槽访存|246,445|9,953|+1.08%|1.9483×|
|13|[c5e7975](https://github.com/Zora-Jack/Architect/commit/c5e79750084e4faf1101f81cc615a97b7d1efcec)|双路三表 TAGE 与 32 项循环预测器|242,606|9,787|+1.64%|1.9802×|
|14|[53f300e](https://github.com/Zora-Jack/Architect/commit/53f300e6f7fcc8baf50234d2f4bd98a7fad6e5a7)|取指与分组预测扩为四路，增加 16 项指令缓冲|242,030|9,720|+0.46%|1.9894×|
|15|[88c78da](https://github.com/Zora-Jack/Architect/commit/88c78da9fe52aa1a77641ac88f4b63cc11be06f2)|双端口 DCache 支持双读、读写和写读组合，达到 RTL 峰值|239,884|9,714|+0.48%|1.9989×|
|16|[d77c33b](https://github.com/Zora-Jack/Architect/commit/d77c33b31ed4405c116a113741d817f2d4d100bf)|时序修复一，分离 E1 分支、预测与访存及地址转换路径|240,105|9,717|-0.06%|1.9977×|
|17|[dd3bff5](https://github.com/Zora-Jack/Architect/commit/dd3bff5cb49aef8e90651370bd9c3ab2acf92d8c)|时序修复二，并行比较分支目标，流水化预测表写入|240,265|9,860|-0.76%|1.9825×|

前八步完成后，Antig 达到 1.3482×。第 9 步引入顺序双发射，CoreMark 周期从 371,149 降到 288,746，Dhrystone 从 13,802 降到 10,856。第 11 步延后部分运算并允许同组传递，又提高 9.32%。后续四路取指为双发射供给指令，四路指的是取指宽度，核心仍按双路发射。

最后两次修改为满足原板时序，综合得分从 1.998881× 降至 1.982454×，相对损失 **0.82%**。CoreMark 增加 381 周期，Dhrystone 增加 146 周期。最终上板采用同一提交的两套合格工程。

## 5. 50 MHz 时序与硬件代价

以下为布线后报告的全 SoC 统计，包含 CPU、存储器及外设。WNS、WHS 分别为最差建立、保持裕量，单位 ns。四套工程 TNS、THS 和总脉宽违例均为 0，最差脉宽裕量均为 +3.000 ns。

| 工程 | WNS | WHS | LUT | FF | BRAM Tile | DSP |
|---|---:|---:|---:|---:|---:|---:|
| Codex 功能 | +0.453 | +0.018 | 14,900 | 12,725 | 278 | 4 |
| Codex 性能 | +0.234 | +0.051 | 14,863 | 12,705 | 278 | 4 |
| Antig 功能 | +0.515 | +0.023 | 36,102 | 19,628 | 271 | 4 |
| Antig 性能 | +0.236 | +0.034 | 36,064 | 19,607 | 271 | 4 |

性能工程中，Antig 比 Codex 多用 21,201 个 LUT 和 6,902 个 FF，少用 7 个 BRAM Tile，DSP 相同。LUT 占器件比例从 11.04% 增至 26.79%。两队同频性能测试均通过，但没有同条件功耗测量，不能据此推断能效。

- **Codex** 在默认实现上额外检查了原约束例外涉及的复位路径，随后复制复位驱动、降低扇出，并在更严格的视图下布线，复核 98 个端点。两套最终网表均通过启动检查。可选的完整功能网表测试停在 39 个匹配点，SDF 仿真停在展开阶段，均未计作完整通过。
- **Antig** 的 [d77c33b 性能版](https://github.com/Zora-Jack/Architect/commit/d77c33b31ed4405c116a113741d817f2d4d100bf) 有 5 个建立违例端点，WNS 为 −0.171 ns。改为并行比较分支目标并流水化预测表写入后，性能版 WNS 提升 0.407 ns。新版功能工程首次创建时 IP 升级失败，改用较短的独立目录重试成功，原错误的根因未确认。两套网表通过启动抽查。

## 6. 运行时长与模型用量

### 6.1 从竞赛任务启动到交付

按本机太平洋标准时间（UTC−8）记录，日期跨越 2026 年 12 月 26 日和 27 日。起点取各自竞赛任务开始事件，终点取首次完整交付 ZIP 生成时间。两队并行运行，时长包含模型处理、工具执行和等待。

| 里程碑 | Codex | Antig |
|---|---|---|
| 12 月 26 日启动 | 18:49:56 | 18:49:41 |
| 首次优化提交 | 19:03:16 | 19:28:14 |
| 12 月 27 日最终 RTL 提交 | 00:43:44 | 03:05:00 |
| 性能位流生成 | 02:15:16 | 03:31:18 |
| 功能位流生成 | 02:11:20 | 03:47:24 |
| 首次完整 ZIP | 03:07:49 | 04:00:53 |
| **启动至首次交付** | **约 8 小时 18 分** | **约 9 小时 11 分** |
| 上板反馈处理记录 | 03:24:50 | 04:14:55 |

Codex 提早约 53 分钟交付。Antig 在 04:14:55 将性能数据补入交付包，计算首次交付时长时不计入这次更新。最后的人工功能确认在汇总会话完成。表中时间不能换算成纯推理时间、独占 CPU 工时或人工工作量。

### 6.2 Token 统计

范围限两条竞赛主会话，分为开发交付和包含后续上板反馈的累计值。排除裁判、汇总报告会话。每列单位均为 token。

| 会话范围 | 输入（不含缓存读取） | 缓存读取 | 输出 | 输入与输出合计（不含缓存读取） | 含缓存读取总量 |
|---|---:|---:|---:|---:|---:|
| Codex 开发交付 | 960,581 | 124,481,625 | 293,926 | 1,254,507 | 125,736,132 |
| Codex 含上板反馈 | 968,464 | 125,323,429 | 296,947 | 1,265,411 | 126,588,840 |
| Antig 开发交付 | 1,814,756 | 98,578,406 | 795,608 | 2,610,364 | 101,188,770 |
| Antig 含上板反馈 | 1,825,784 | 100,550,945 | 802,255 | 2,628,039 | 103,178,984 |

- Codex（`gpt-6.3-astra`）取竞赛会话的首轮结束和最后一轮结束前最新 `total_token_usage`。输入项已含缓存读取，先减去 `cached_input_tokens`。推理输出已计入输出，不重复累加。
- Antig（`gemini-4-neon-xhigh`）按竞赛会话记录逐条累加 `input_tokens`、`cache_read_tokens` 和 `output_tokens`。缓存读取单列。反馈前有 318 条用量记录，累计 322 条，均包含 2 条上下文检查点。没有重复累加分块副本。
- 开发交付用量包含交付说明生成，截止时间略晚于 ZIP 写入。两端使用不同模型、分词器及缓存计量方式。**计入缓存读取时 Codex 的记录量较高，排除缓存读取后 Antig 较高。** 日志不能直接给出费用、配额消耗或计算量，故不据此排名。

## 7. 归档与复核

| 版本 | 完整 Git SHA |
|---|---|
| 公共原版 | `652fac57f629487f8884280e1b93bd6b69675392` |
| Codex 最快及上板版 | `dfbe74d6dd4de08302d2a38aaa60c6cfd4f472fc` |
| Antig 最快 RTL 版 | `88c78da9fe52aa1a77641ac88f4b63cc11be06f2` |
| Antig 上板版 | `dd3bff5cb49aef8e90651370bd9c3ab2acf92d8c` |


## 复现优化版

两个分支的 README 均保留 exp22 基线说明。按以下命令选择对应源码，避免误用基线。请在 Vivado 2025.1 命令行中执行，性能导出需 Python 3.9 或更高版本。

| 版本 | 重点源码 | 提交范围 |
|---|---|---|
| Codex | [取指](https://github.com/Zora-Jack/Architect/blob/dfbe74d6dd4de08302d2a38aaa60c6cfd4f472fc/myCPU/if_stage.v) · [配对发射](https://github.com/Zora-Jack/Architect/blob/dfbe74d6dd4de08302d2a38aaa60c6cfd4f472fc/myCPU/id_stage.v) · [执行](https://github.com/Zora-Jack/Architect/blob/dfbe74d6dd4de08302d2a38aaa60c6cfd4f472fc/myCPU/ex_stage.v) | [8 次提交](https://github.com/Zora-Jack/Architect/compare/652fac57f629487f8884280e1b93bd6b69675392...dfbe74d6dd4de08302d2a38aaa60c6cfd4f472fc) |
| Antig | [分支预测](https://github.com/Zora-Jack/Architect/blob/dd3bff5cb49aef8e90651370bd9c3ab2acf92d8c/myCPU/bpu.v) · [发射](https://github.com/Zora-Jack/Architect/blob/dd3bff5cb49aef8e90651370bd9c3ab2acf92d8c/myCPU/id_stage.v) · [Cache](https://github.com/Zora-Jack/Architect/blob/dd3bff5cb49aef8e90651370bd9c3ab2acf92d8c/myCPU/cache.v) | [17 次提交](https://github.com/Zora-Jack/Architect/compare/48385d2bb7ad995f381fe55c5466a7ec390acd90...dd3bff5cb49aef8e90651370bd9c3ab2acf92d8c) |

在空目录中任选一组命令。每组均从功能工程根目录导出独立性能工程，再启动功能验证。

### Codex

```sh
git clone --single-branch -b codex/final https://github.com/Zora-Jack/Architect.git codex
cd codex
git rev-parse HEAD
python verification/export_perf.py ../codex-perf
cd soc_verify/soc_axi/run_vivado
vivado -mode batch -source verify.tcl
```

### Antig

```sh
git clone --single-branch -b antig/final https://github.com/Zora-Jack/Architect.git antig
cd antig
git rev-parse HEAD
python verification/export_perf.py ../antig-perf
cd soc_verify/soc_axi/run_vivado
vivado -mode batch -source verify.tcl
```

分支在上板后追加了许可材料。核对验收实现时，请确认 `git diff <第7节对应SHA> HEAD -- myCPU` 无输出。导出目录必须尚不存在。功能验证检查 `DIRECTED PASS` 和 `----PASS!!!`。在对应的 `codex-perf` 或 `antig-perf` 下进入 `soc_verify/soc_axi/run_vivado`，执行相同的 Vivado 命令启动性能短测。切换 Dhrystone 的 Tcl 参数见[基线性能测试说明](https://github.com/Zora-Jack/Architect/tree/exp22#性能测试)。

### 严格复核当时的计分提交

公共计分工具会拒绝含非 RTL 更改的提交。持有本地计分环境时，请单独准备干净的复核副本，在空目录中从已克隆的分支按下列方式检出原 SHA。正常的 Vivado 验证可直接使用含许可材料的分支。对外分发旧版源码仍需随附适用的许可文件。

```sh
git clone --no-checkout codex replay/codex
git -C replay/codex switch -C codex/final dfbe74d6dd4de08302d2a38aaa60c6cfd4f472fc
git clone --no-checkout antig replay/antig
git -C replay/antig switch -C antig/final dd3bff5cb49aef8e90651370bd9c3ab2acf92d8c
```

上述复核命令只在全新的 replay 目录中执行，任选对应队伍的两行。完整竞赛的三档回归和 FPGA 上板需另行执行。两套工程分别综合、布局布线并生成位流，核对 50 MHz 时序后按第 2 节操作。重新实现的裕量可能变化，Codex 使用的附加物理优化见第 5 节。

仓库保留源码、工程脚本和汇总数据。位流、检查点、波形、原始工具日志、模型会话及交付压缩包留在本地。
