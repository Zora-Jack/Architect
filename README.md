# exp12

## 起始基线

- CPU 原样迁自 exp11 最终版本：`8b12d05`；来源仓库 HEAD 为 `3c48a5c`。
- `myCPU` 的四个 Verilog 文件与 exp11 一致，包含 46 条指令及取指缓冲实现。
- 同步 exp11 的 `clk_pll`、`inst_ram`、`data_ram`、`mul_ip`、`div_ip` 五份 XCI 配置，使用 Vivado 2025.1。指令 RAM 初始化文件使用相对路径，指向本目录的 `func/obj/inst_ram.coe`；数据 RAM 沿用 exp11 的不加载 COE 配置。
- 保留 exp12 原有 `func`、`gettrace`、SoC RTL、testbench、工程脚本及约束；未移入 exp11 的测试镜像、参考轨迹或生成工程。

## Git 管理

沿用 exp10/exp11 的方式：本目录为独立 Git 仓库，使用独立根提交和 `exp12` 分支，远程仓库为 https://github.com/Zora-Jack/Architect.git 。

## 创建工程

在 `soc_verify/soc_bram/run_vivado` 目录中使用 Vivado 2025.1 执行：

```tcl
source create_project.tcl
```

生成 IP Output Products 后再进行仿真或实现。生成工程、缓存及 IP 输出文件沿用原有忽略规则。

## 验证边界

迁移时已逐文件核对 CPU/IP 的 SHA-256，并确认 exp12 原有文件中仅三份时钟/RAM XCI 被替换，其余文件保持不变。本次仅建立 exp12 的开发基线，未实现 exp12 新功能，也未运行 exp12 完整仿真或上板验证；exp11 的通过记录不代表 exp12 测试已通过。
