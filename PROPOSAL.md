# MoonBit Uncertainties 项目申报书（`PROPOSAL.md`）

## 1. 项目名称

MoonBit Uncertainties：`lmfit/uncertainties` 自动线性误差传播、相关性追踪、特殊函数与可审计误差预算引擎的纯 MoonBit 1.0 忠实移植（模块名 `yesuifengliu/uncertainties`）

## 2. 项目简介

MoonBit Uncertainties 是面向计量科学、实验物理与数值工程的纯 MoonBit 1.0 自动线性误差传播与相关性追踪库，忠实移植 Python 生态经典误差传播库 [`lmfit/uncertainties`](https://github.com/lmfit/uncertainties)（原 Eric O. Lebigot 开发，BSD-3-Clause，参考版本 3.2.3）的核心仿射引擎、`umath` 数学函数库、`unumpy` 线性代数与回归扩展、科学记数法解析器及 PDG（Particle Data Group）格式化规范。库基于唯一 `VarId` 与不可变仿射偏导映射自动传播一阶误差并全程保留相关性，严格保证 `x - x == 0 ± 0`、`x / x == 1 ± 0`、`sin²θ + cos²θ == 1 ± 0`、`erf(x) + erfc(x) == 1 ± 0` 等相关性精确消除；实现 **30 个 `umath` `UFloat` 数学函数 + 5 个纯 MoonBit 高精度标量特殊函数**（`erf_f64`/`erfc_f64`/Lanczos `gamma_f64`/`lgamma_f64`/解析 `digamma_f64`），并原创扩展了独立数学不变式审计证书（`UncertaintyAuditCertificate`）、帕累托误差预算/相关性热力图 SVG 渲染器、递归下降表达式求值器与版本化 Node CLI。全库零第三方运行时依赖（仅依赖 `moonbitlang/core`）、零 C FFI，支持 JS / Wasm-GC / Native 三后端（`moonc >= 1.0.0-rc1`），采用 OSI Apache-2.0 许可证并在 `NOTICE` 与 `SOURCES.md` 完整保留上游 BSD-3-Clause 版权声明。

## 3. 项目方向与通用性说明

- **方向**：基础科学计算库 / 计量与实验数据分析引擎 / CI 误差回归审计工具。
- **通用性**：覆盖科研与工程实验中最通用的不确定度传播全工作流——从科学记数法测量读数解析（`"1.23(4)e-5"`、`"1.23 ± 0.04"`、`"38.5 +- 10%"`、Unicode 上标 `× 10⁻⁵`）、协方差与相关系数矩阵构造（`correlated_values` / `correlated_values_norm`）、任意代数运算与 30 个 `umath` `UFloat` 数学函数、黑盒函数自动数值微分提升（`wrap_func`）、加权平均与带协方差线性回归拟合，到按误差来源标签归因的帕累托误差预算图与 PDG/LaTeX 论文级排版输出。既可作为纯 MoonBit 包编译为 Wasm-GC 嵌入浏览器端实验计算器/教学平台或原生服务，也可通过 `js/` CJS 导出与 `tools/uncertainties.cjs` 零依赖 CLI 接入自动化数据流水线与 CI 回归门禁。
- **生态查重与相邻包精准差异对照（截至 2026-12-25，扫描 `mooncakes.io` 全量 4,130 包索引 + GitHub 公开 MoonBit 仓库概念检索）**：生态中尚无 `lmfit/uncertainties` 式的自动相关性追踪线性误差传播库；对 3 个相邻领域包的具体技术代差如下：
  - **`FrozenLemonTee/LunarUncertainty@0.1.1`**：其官方 README 明确声明“仅支持独立变量基础四则与整数幂 RSS，不支持相关性、协方差矩阵、超越函数与 PDG 自动有效数字修约”，因此无法消除共享变量相关性（`x - x` 会错误叠加误差）；而 `yesuifengliu/uncertainties` 通过唯一 `VarId` 仿射偏导映射实现精确相关性追踪与消除（`x - x == 0 ± 0`、`x / x == 1 ± 0`、`sin²θ + cos²θ == 1 ± 0`），并完整提供 $D R D$ Jacobi 协方差矩阵构造、30 个 `umath` 函数、PDG 354/949 修约与 `unumpy` 回归传播。
  - **`wjyupl/measure@0.1.2`**：聚焦 GUM A/B 类不确定度评定、蒙特卡洛抽样与仪器标定曲线，不提供 `lmfit/uncertainties` 式的仿射变量 ID 偏导自动相关性追踪（`x - x == 0 ± 0`、`correlated_values` / $J \Sigma J^T$）、30 个 `umath` 解析导数特殊函数（含精确 `digamma`）与标准 `ufloat_fromstr` / PDG 354/949 格式化；二者在“GUM 评定/蒙特卡洛抽样”与“符号仿射一阶相关性自动传播”上完全互补。
  - **`Luna-Flow/floating@0.12.0`**：聚焦区间算术界值（最坏情况上下界），而非一阶高斯协方差矩阵传播、相关性消除、加权回归斜率-截距协方差或帕累托方差贡献度误差预算分析。

## 4. 预期使用场景

1. **物理与工程实验自动误差传播与误差预算诊断**
   输入带标签不确定量（如单摆摆长 `1.0000(15)` 与周期 `2.0060 +/- 0.0045`、欧姆定律电压与电阻、光学折射角等），通过仿射偏导映射自动传播误差并精确消除公共变量相关性（如 `P = V^2/R = V*I = I^2*R` 彼此之差严格为 `0 ± 0`），调用 `build_error_budget` 与 `render_error_budget_svg` 一键识别主导方差贡献项并导出独立矢量帕累托图。
2. **相关测量融合与带协方差回归预测**
   通过 `correlated_values` / `correlated_values_norm` 导入满秩或降秩（如 $\rho = \pm 1$）实验协方差/相关系数矩阵，或调用 `linear_fit` 进行加权最小二乘拟合，自动将斜率与截距的强负相关性传播至 `predict_linear` 预测区间（准确还原均值点 $\bar{x}$ 处最小方差领结效应），并可通过 `gls_weighted_mean` 完成相关测量数据的最小方差融合。
3. **自动化计量回归 CI 门禁与论文级排版输出**
   使用 `tools/uncertainties.cjs` 的 `parse`/`format`/`eval`/`budget`/`correlate`/`audit`/`diff`/`svg` 8 个子命令配合 `UncertaintyAuditCertificate`（独立校验方差可加性、协方差对称与半正定特征值、Cauchy-Schwarz 界与自消除不变式）及 `compare_ufloats` 容差对比，在 CI 流程中拦截数值退化，同时直接生成符合 PDG 规则的文本、简写 `1.23(4)e-5` 与 LaTeX `(1.23 \pm 0.04) \times 10^{-5}` 输出。

## 5. 拟实现的核心功能与非目标边界（核心功能均已实现并通过验证）

- **仿射误差传播与相关性追踪引擎 (`types.mbt`, `core.mbt`, `ops.mbt`)**：基于唯一 `VarId` 与不可变偏导映射追踪全部源变量依赖；支持 `ufloat`/`constant`/`ufloat_with_id`、`+`/`-`/`*`/`/`/`-x`、`pow`/`pow_const`、标量混合运算与防溢出除法导数 `(dx - (x/y)*dy)/y`（`1e±200` 仍精确消除 `x/x == 1±0`）；`correlated_values` / `correlated_values_norm` 采用规模无关 $D R D$ 归一化与 Cyclic Jacobi 对称特征分解，完美支持满秩与降秩半正定矩阵；内置 4 阶 Richardson 外推中心差分 `wrap_func`/`wrap_unary`/`wrap_binary`/`wrap_with_grad`、`error_components`、`tag_error_components`、`covariance_matrix`、`correlation_matrix`、`std_score` 与 `z_score`。
- **完整 `umath` 数学函数与高精度纯 MoonBit 特殊函数 (`umath.mbt`)**：实现全部 **30 个 `umath` `UFloat` 函数**（`sqrt`, `exp`, `expm1`, `log`, `log_base`, `log10`, `log2`, `log1p`, `sin`, `cos`, `tan`, `asin`, `acos`, `atan`, `atan2`, `sinh`, `cosh`, `tanh`, `asinh`, `acosh`, `atanh`, `hypot`, `hypot_n`, `fabs`, `degrees`, `radians`, `erf`, `erfc`, `gamma`, `lgamma`）的精确解析导数，以及 **5 个标量特殊函数**（`erf_f64`, `erfc_f64`, `gamma_f64`, `lgamma_f64`, `digamma_f64`），并对定义域越界与导数奇点提供清晰 `Result[UFloat, UncertaintyError]` 诊断。
- **科学记数法解析、PDG 格式化与 `unumpy`/审计/SVG (`format.mbt`, `unumpy.mbt`, `audit.mbt`, `svg.mbt`, `expr.mbt`)**：`ufloat_fromstr` 支持 `+/-`/`±`/`+-`、公因子指数 `(1.23+/-0.04)e-5`、括号简写 `1.23(4)`/`-0.00123(45)`/`72.1(2.2)`、百分比与 Unicode 上标（默认纯数字 `"1.23"` 为零误差，提供 `implicit_last_digit=true` 切换上游 1-ULP 规则），带严格语法错误拒绝；实现 PDG 354/949 规则格式化（`format_pm`/`format_pm_unicode`/`format_short`/`format_latex`）；提供 `weighted_mean`/`gls_weighted_mean`/`linear_fit`/`predict_linear`/`uvec_*`/`umat_*`/`udet2`/`udet3`、独立 `UncertaintyAuditCertificate`、`compare_ufloats`、递归下降表达式求值器、帕累托误差预算/相关性热力图 SVG 渲染器、3 个可执行 `cmd/` 与 8 子命令零依赖 Node CLI（`moonbit.uncertainties.v1` schema）。
- **验证与精度指标**：JS / Wasm-GC / Native 三后端 **32 / 32** 项测试全绿（含 24 项黑盒功能与边界测试、3 项白盒数值不变式测试、5 项 `README.mbt.md` 可执行文档测试，`--deny-warn` 零警告）；28 项 Node CLI 真实子进程契约测试、9 项 Mooncakes 对抗变异包拒绝门禁与独立外部包消费者 `examples/public_consumer/` 三后端一致通过。独立 Python + NumPy + SciPy 对照验证中（`verification/verify_oracle.py`），物理实验最大误差 `2.220e-16`、Oracle 覆盖的 29 项典型 `umath` 函数与幂运算相对标称误差 $\le 2.979 \times 10^{-15}$ / 相对标准差误差 $\le 5.274 \times 10^{-16}$、3×3 关联非线性 $J\Sigma J^T$ 协方差最大误差 `3.331e-16`、加权线性回归 $(X^T W X)^{-1}$ 最大误差 `1.211e-12`、3×3 关联行列式误差 `4.441e-16`；三后端最大漂移 **`2.220e-16`**（Release 耗时 Native `16.01 ms` / Wasm-GC `37.97 ms` / JS `79.09 ms`）；GitHub Actions CI 自动安装上游 `uncertainties` 执行直接逐项交叉检验。
- **v0.1.0 明确非目标边界（Non-Goals）**：本项目聚焦一阶线性高斯误差传播核心规范，以下领域明确不在 v0.1.0 范围内：① 高阶（二阶 Hessian / 蒙特卡洛 / 多项式混沌）非高斯误差传播与非对称误差棒（`+a / -b`）；② 复数不确定量 `UComplex` 与任意 $N$ 维张量广播（`numpy.ndarray` ufunc）；③ 任意高维符号矩阵求逆/特征值解析微扰或通用符号代数化简；④ 共享原始变量的原位可变 `std_dev` 修改（为保证跨后端确定性与并发安全，`UFloat` 刻意采用不可变值语义）。

## 6. 移植忠实度与原创工程说明

- **忠实移植部分**：严格对齐 `lmfit/uncertainties`（3.2.3）的仿射一阶线性传播数学模型、相关性消除语义、`ufloat`/`ufloat_fromstr`/`correlated_values`/`correlated_values_norm`/`covariance_matrix`/`correlation_matrix`/`error_components`/`std_score`/`wrap` 核心 API、全部 `umath` 导数定义与 PDG（354/949）有效数字舍入规则，全部代码在 MoonBit 1.0 下以零 Python/C 依赖纯净重写。
- **原创工程增强**：① 在 `correlated_values` 中引入**规模无关 $D R D$ 相关性归一化 + Cyclic Jacobi 对称特征分解**，根除不同量纲（如 `1e-34` 与 `1e8`）混算的病态问题并精确处理降秩半正定矩阵；② 在除法传播中使用防溢出精确消除公式 `(dx - (x/y)*dy)/y`；③ 纯 MoonBit 从零实现高精度 `erf`/`erfc`（正项级数 + 改进 Lentz 连分式）、Lanczos `gamma`/`lgamma` 与**精确解析 `digamma`（$\psi(x)$）导数**（超越上游对 `gamma`/`lgamma` 的有限差分近似）；④ 原创设计独立数学不变式审计证书 `UncertaintyAuditCertificate`、`compare_ufloats` CI 回归门禁、纯 MoonBit 帕累托误差预算/相关性热力图 SVG 渲染器、递归下降表达式求值 DSL 及具备 `--stdin`/`--exclusive` 原子写与严格 UTF-8 校核的 `moonbit.uncertainties.v1` CLI 工具链。

## 7. 依赖与上游归属说明

- **运行时依赖**：无第三方依赖，仅依赖标准库 `moonbitlang/core`，零 C FFI。
- **上游归属与开源合规**：忠实移植自 [`lmfit/uncertainties`](https://github.com/lmfit/uncertainties)（3.2.3，BSD-3-Clause，Copyright (c) 2010–2020 Eric O. LEBIGOT），完整上游版权与 BSD-3-Clause 许可原文保留于根目录 `NOTICE` 及 `SOURCES.md`。
- **外部离线对照工具（不链接、不随包分发）**：`Python 3 + NumPy + SciPy`（BSD-3-Clause）及 CI 中可选对照的上游 `uncertainties`（BSD-3-Clause）仅在离线 `verification/verify_oracle.py` 验证脚本中独立运行。
- **本项目许可证**：OSI `Apache-2.0`（根目录 `LICENSE` 逐字节精确匹配官方 11,358B 原文，SHA-256 `cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30` 纳入自动化门禁校验）。

## 8. 仓库与提交记录

- **模块名**：`yesuifengliu/uncertainties@0.1.0`
- **仓库地址**：https://github.com/yesuifengliu01/moonbit-uncertainties
- **Mooncakes.io 页面**：https://mooncakes.io/docs/yesuifengliu/uncertainties （已正式发布 `yesuifengliu/uncertainties@0.1.0`，`build_status: success`，支持 `moon add yesuifengliu/uncertainties`）
- **提交记录与 CI 状态**：`main` 分支采用清晰分阶段原子提交（共 15 个提交，覆盖合规脚手架与 OSI `LICENSE`、核心仿射引擎、`umath` 特殊函数、解析与 PDG 格式化、`unumpy`/审计/SVG/表达式求值、`cmd`/JS/CLI/独立消费者、门禁与 Oracle、文档与 `moonc 1.0.0-rc3 --deny-warn` 适配）；GitHub Actions CI（`.github/workflows/ci.yml`，Run `51784424718`）全部 16 个步骤全绿通过（含 `moonc >= 1.0.0-rc1`、格式化与 `.mbti`、三后端 32/32 测试与 Release 构建、打包与 9 项对抗变异拒绝、28 项 CLI 契约、独立外部消费者、Python+NumPy+SciPy 及真实上游 `lmfit/uncertainties` 直接对照验证）。
