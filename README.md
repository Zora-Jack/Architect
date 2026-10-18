# 实验 13 开发基线

2026-10-18，从已完成的 exp12 迁入 CPU 和 IP 配置，为后续开发建立基线。

## 来源与迁移范围

- 来源提交：exp12 `d5453981bab1be61d9949838056c2ad9dae8ac93`。
- `myCPU/`：原样复制 `mycpu_top.v`、`csr.v`、`alu.v`、`regfile.v`、`tools.v`，保留 exp12 的 51 条指令、CSR、syscall/ertn 和异常清空实现。
- IP：原样复制 `clk_pll`、`inst_ram`、`data_ram`、`mul_ip`、`div_ip` 五份 XCI，适配 Vivado 2025.1。
- 指令 RAM 的相对 COE 路径指向本目录的 `func/obj/inst_ram.coe`；数据 RAM 沿用不加载 COE 的配置。
- 同步 `.gitignore`、`.gitattributes`、`.editorconfig`。

保留 exp13 原有 func、gettrace、SoC RTL、testbench、工程脚本和约束。没有复制 exp12 的测试镜像、参考轨迹、bitstream、补丁包或生成工程。

## 验证边界

逐文件核对了五份 CPU 源文件与五份 XCI 的 SHA-256，均与来源一致。对迁移前 exp13 文件进行全量哈希比较，仅原有三份时钟/RAM XCI 被替换，其余原有文件均未变化。
原 XCI 备份及核验清单位于本机 `D:/architect/verification/exp13_migration_20261018/`。

exp12 已通过 n1～n47 功能仿真、50 MHz 实现时序及用户确认的上板测试；这些结果不代表 exp13 测试已通过。本次未实现 exp13 新功能，未运行 exp13 仿真或实现。

后续按指导书 7.5.2 增加其他异常、中断及计时器指令，并扩展相关 CSR。尤其应重新检查 store/除法启动抑制：当前仅处理 syscall/ertn，新增异常及清空来源必须同步纳入。

## 创建工程

在 `soc_verify/soc_bram/run_vivado/` 中使用 Vivado 2025.1 执行：

```tcl
source create_project.tcl
```

确认工程包含 `csr.v` 及五份 IP，生成 IP Output Products 后再仿真。使用 exp13 自己的程序镜像和匹配参考轨迹；如重编译 func，明确使用 `make EXP=13`。

本目录使用独立 Git 仓库和独立根提交，开发分支为 `exp13`，跟踪远程 `origin/exp13`。远程仓库为 [Zora-Jack/Architect](https://github.com/Zora-Jack/Architect/tree/exp13)，不继承 exp12 的提交历史。
