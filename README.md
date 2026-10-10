# 实验 11：转移指令和访存指令添加

本目录使用独立 Git 仓库和 `exp11` 分支，与 exp10 一样建立独立根提交，推送到同一远程仓库。
远程分支：https://github.com/Zora-Jack/Architect/tree/exp11

## 开发基线

CPU 源码及五个 XCI 配置复制自 exp10 提交 `2e17b028d1f4255cd25e75f6502a0c7a5032bd30`。
用户已确认该 exp10 版本通过上板验证；本次初始化不重复进行 exp10 验收。
exp11 新增功能尚未实现，不能将 exp10 的验收结论视为 exp11 已通过。

- `myCPU/`：继承 exp10 的 36 条指令实现，包括乘除法及余数。
- `soc_verify/soc_bram/rtl/xilinx_ip/`：沿用 exp10 的时钟、指令 RAM、数据 RAM、乘法和除法 IP 配置。
- `func/`、`gettrace/`：保留 exp11 原有测试源码、预编译镜像和参考轨迹。
- `.editorconfig`、`.gitattributes`、`.gitignore`：沿用 exp10；工程生成文件与本地编辑器设置不提交。

## 后续开发范围

增加 `blt`、`bge`、`bltu`、`bgeu`，以及 `ld.b`、`ld.h`、`ld.bu`、`ld.hu`、`st.b`、`st.h`。
完成后运行 exp11 的 n1–n46 功能测试、参考轨迹比对，再进行综合实现与上板验证。

## 本机工程

在 PowerShell 中创建工程：

```powershell
Set-Location D:/architect/exp11/soc_verify/soc_bram/run_vivado
& 'D:/vivado/2025.1/Vivado/bin/vivado.bat' -mode batch -source create_project.tcl
```

工程路径为 `project/loongson.xpr`，器件为 `xc7a200tfbg676-1`，仿真顶层为 `tb_top`。
RAM 初始化仍使用 exp11 自己的 `func/obj/inst_ram.coe`。
在配置好 LoongArch32r 工具链的 Linux/WSL 中重新构建程序时，使用 `make EXP=11`。

## 初始化记录（2026-10-09）

初始化保留 exp11 原始测试文件，并将 exp10 已验证实现作为开发起点。
原始 IP 配置和文件 SHA-256 清单另存于本机 `D:/architect/tmp/exp11-init-original/`。
本次不运行完整功能仿真，不宣称 exp11 功能或上板验收通过。

检查结果：CPU 四个源文件的 SHA-256 与 exp10 基线一致；exp11 原有非 IP 文件全部保持原始内容；预编译镜像包含且仅包含 n1–n46 测试入口。Vivado 2025.1 已成功运行原 create_project.tcl 并生成工程，退出码为 0。
