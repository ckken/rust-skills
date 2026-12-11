<div align="center">

![rust-skills promotional banner](./assets/rust-skills-banner.png)

# rust-skills

**面向 AI Coding Agent 的全链路 Rust 专家技能包（单包多路由 · Progressive Disclosure）**

从老代码无停机渐进迁移、生产级 Rust 研发，到 AI 工程四道铁门与 `unsafe` 数学级形式化验证——安装 **1 个 Skill**，让 Antigravity / Claude Code / Codex / Cursor 像资深 Rust 系统架构师一样交付代码。

[![License: MIT](https://img.shields.io/badge/License-MIT-F74C00.svg)](./LICENSE)
[![Skill Architecture](https://img.shields.io/badge/Architecture-Single--Package_Router-10B981.svg)](#单包渐进路由架构)
[![Migration](https://img.shields.io/badge/Migration-rust--anything-FF6B2B.svg)](./modules/migrate.md)
[![Quality Gates](https://img.shields.io/badge/Gates-ohmyrust_4_Iron_Gates-EF4444.svg)](./modules/engineering-gates.md)
[![Verification](https://img.shields.io/badge/Formal_Proof-Anneal_%2B_Lean_4-38BDF8.svg)](./modules/unsafe-verify.md)

[为什么需要它](#为什么需要-rust-skills) · [四大核心模块](#四大核心模块) · [架构与路由](#单包渐进路由架构) · [快速开始](#快速开始) · [对话示例](#典型使用方式) · [目录结构](#目录结构)

</div>

---

## 为什么需要 `rust-skills`？

让 AI 直接写 Rust 或改写存量系统，最容易踩中四大工程深坑。`rust-skills` 将新一代 Rust 工程工具链沉淀为**确定性的 Agent 工作流与门禁**：

| 常见痛点 | `rust-skills` 的工程解法 | 对应核心工具链 / 范式 |
| :--- | :--- | :--- |
| **一次性重写老项目风险爆表** | 拒绝 Big-Bang Rewrite，走 **录制行为 → 原生桥接 → 差分回放 → 整站抬升** 零停机渐进闭环 | **`rust-anything`** (`PyO3` / `napi-rs` / `cgo` / `JNI` / `magnus`) |
| **AI 写 Rust 满屏 `.unwrap()`、`.clone()`、锁跨 `.await`** | 落地 **Type-Driven 设计**（Newtype / Typestate）+ 分层错误（`thiserror`/`anyhow`）+ 先基准测量再优化 | 生产级 Rust 架构规范 & `proptest` / `criterion` |
| **`RUSTC_WRAPPER` 叠罗汉、`./target` 膨胀、假装测试通过** | 焊死 **四道工程铁门**（环境诊断 → 严苛 Lint → 依赖审计 → 抗退化测试），缺失工具显式标 **`DEGRADED`** | **`ohmyrust`** 范式 + 内置零依赖诊断/门禁脚本 |
| **`unsafe` 脱离编译器兜底，暗藏 UB** | `最小化 → 安全封装 → // SAFETY: 证明 → Miri → Lean 4 证明 → 回执与 TCB 审计` 六步纵深防御 | **Miri** + Google **`Anneal`** (`cargo anneal verify` + **Lean 4**) |

---

## 四大核心模块

根入口 [SKILL.md](./SKILL.md) 仅 **52 行**，命中请求后只按需读取相关子模块，不浪费上下文 Token：

### 1. 零停机渐进迁移 · [`modules/migrate.md`](./modules/migrate.md)
- 严格执行 **`Analyze → Record → Bridge → Port → Diff → Gate → Lift`** 七步闭环。
- 覆盖 **Python / TypeScript / JavaScript / Go / Java / Ruby / C / C++** 多语言 FFI 桥接策略与高频语义陷阱（UTF-16 vs UTF-8 索引、Python 负数取模、Go `nil` 切片、FFI `catch_unwind` 防跨界 panic）。
- 针对高频循环提供 `codegen_batch` 批量跨界指导，避免单次 FFI 序列化抵消 Rust 性能收益；未安装 `rust-anything` 时自动降级为手动 Golden Fixture 差分验证并显式告知。

### 2. 生产级 Rust 研发 · [`modules/dev.md`](./modules/dev.md)
- **类型先行**：用 Newtype（Parse, don't validate）和 Typestate 在编译期消灭非法状态，禁止多布尔参数。
- **异步与并发纪律**：严禁持有 `std::sync::Mutex` 跨 `.await`，要求 `tokio::select!` 取消安全，CPU 密集任务剥离至 `rayon` / `spawn_blocking`。
- **测试金字塔与数据驱动调优**：单元测试 + Doc-Test + `proptest` 属性测试 + `criterion` 基准对比，无 Profile 数据绝不盲目写 `unsafe`。

### 3. 四道工程铁门 · [`modules/engineering-gates.md`](./modules/engineering-gates.md)
- 遵循 **`Doctor → Init → Build → Gate`** 确定性闭环，自带开箱即用的脚本与配置模板：
  1. **Gate 1 · 环境卫生**（[`scripts/rust-doctor.sh`](./scripts/rust-doctor.sh)）：0.3 秒完成检测，拦截多套 `RUSTC_WRAPPER` 冲突（退出码 `2`）、监控 `./target` 体积膨胀、盘点工具链完整度。
  2. **Gate 2 · 静态与 Lint 铁律**：`cargo fmt --check` + 严格 [`clippy.toml`](./resources/clippy.toml)（`max-fn-params-bools = 0`）+ [`Cargo.lints.toml`](./resources/Cargo.lints.toml)（生产代码 `deny` `unwrap_used` / `expect_used` / `await_holding_lock` / `undocumented_unsafe_blocks`）。
  3. **Gate 3 · 依赖与供应链审计**：[`deny.toml`](./resources/deny.toml) + `cargo deny check`（漏洞库、许可证、通配符依赖与来源校验）。
  4. **Gate 4 · 抗退化验证门禁**（[`scripts/rust-gate.sh`](./scripts/rust-gate.sh)）：串行跑完全部单测与文档测试；**任何缺失的工具/配置都会显式标红 `DEGRADED`，绝不静默跳过**。

### 4. `unsafe` 审计与形式化验证 · [`modules/unsafe-verify.md`](./modules/unsafe-verify.md)
- 强制六步纵深防御：**最小化 → 安全封装 → `# Safety` / `// SAFETY:` 契约 → Miri 动态 UB 检测 → `cargo anneal verify`（Lean 4）→ 回执与 TCB 审计**。
- 严格区分 Google Anneal 输出的三类结论：**Proven（Lean 4 信任内核已证明）**、**Assumed / TCB（外部假设与信任基）**、**Failed（发现真实缺陷/UB）**。

> [!IMPORTANT]
> **关于 Google Anneal 的 Alpha 边界声明**：Anneal 目前处于早期 Alpha 阶段，默认聚焦无指针标量验证（含实验性指针/切片扩展），**FFI（`extern "C"`）与内联汇编（`asm!`）暂不在其验证范围内**。本技能强制在报告中如实披露验证边界，并对范围外代码以 Miri、`cargo-fuzz` 与人工 Soundness 审计补位。

---

## 单包渐进路由架构

```mermaid
flowchart LR
    U["用户任务 / 存量代码库"] --> R["SKILL.md (52 行)<br/>意图识别 · 路由分发 · 五条铁律"]
    R -->|"老代码迁移 (rust-anything)"| M["modules/migrate.md<br/>零停机渐进迁移"]
    R -->|"新项目 / 异步 / 性能优化"| D["modules/dev.md<br/>生产级 Rust 研发"]
    R -->|"unsafe / 底层内存不变量"| V["modules/unsafe-verify.md<br/>Miri + Anneal / Lean 4"]
    M --> G["modules/engineering-gates.md<br/>四道工程铁门 (ohmyrust)"]
    D --> G
    V --> G
    M -.->|"涉及 FFI / 原始指针"| V
    G --> O["可交付生产级 Rust<br/>行为一致 · 门禁回执 · 证明回执"]
```

---

## 快速开始

### 方式一：通过 `skills` CLI 一键安装（推荐）

```bash
npx skills add ckken/rust-skills
```

### 方式二：Git 克隆安装（全平台 Agent 通用）

```bash
# Antigravity（项目级或全局 skills 目录）
git clone https://github.com/ckken/rust-skills.git .agents/skills/rust-skills

# Claude Code
git clone https://github.com/ckken/rust-skills.git ~/.claude/skills/rust-skills

# Codex / Cursor
git clone https://github.com/ckken/rust-skills.git ~/.codex/skills/rust-skills
```

### 方式三：直接在本地跑工程诊断与四道门禁

```bash
# 1) 环境与构建缓存诊断（检测 RUSTC_WRAPPER 冲突、./target 膨胀、工具链完整度）
bash scripts/rust-doctor.sh /path/to/your-rust-project

# 2) 一键执行四道工程铁门（设置 RUST_GATE_STRICT=1 可在 DEGRADED 时也返回非零退出码）
bash scripts/rust-gate.sh /path/to/your-rust-project
```

示例门禁回执输出：

```text
============================================================
  FOUR IRON GATES RECEIPT
============================================================
  Gate 1 (Env Hygiene)     : PASS
  Gate 2a (cargo fmt)      : PASS
  Gate 2b (cargo clippy)   : PASS
  Gate 3 (cargo deny)      : DEGRADED (cargo-deny not installed)
  Gate 4a (unit/integ)     : PASS (cargo test)
  Gate 4b (doc-tests)      : PASS
============================================================
RESULT: DEGRADED — Some gates could not run (missing tools/configs). Report explicitly!
```

---

## 典型使用方式

安装完成后，在对话中直接描述目标即可自动命中对应路由：

- **老代码迁移**：*「帮我分析这个 Python 计费模块，按 `rust-anything` 流程用 PyO3 无停机迁移到 Rust，并做行为一致性差分验证。」*
- **生产研发**：*「设计一个基于 Tokio 的高并发日志聚合服务，要求 Typestate 状态机、零 `.unwrap()`，并附带 `proptest` 和 `criterion` 基准。」*
- **屎山治理**：*「先跑一次 `rust-doctor` 排查编译缓存问题，再给仓库补上严格 Clippy/deny 规则并把四道工程铁门跑绿。」*
- **`unsafe` 审计与验证**：*「审计 `src/ring_buf.rs` 里的所有 `unsafe` 块，补全 `// SAFETY:` 契约，跑 Miri，并规划 Anneal + Lean 4 的形式化验证边界。」*

---

## 五条不可违背的工程铁律

1. **生产零静默崩溃**：库与服务生产路径禁用 `.unwrap()` / `.expect()`，统一返回结构化 `Result`。
2. **门禁绝不撒谎**：未实际跑完格式化、Clippy 与测试绝不宣称通过；缺失工具必须显式标注 `DEGRADED`。
3. **行为一致优先于一把梭重写**：存量迁移必须先录制行为基准，差分 0 偏差后才切换调用方。
4. **先治构建卫生再排错**：严禁叠加多层 `RUSTC_WRAPPER`，主动管控 `./target` 体积膨胀。
5. **`unsafe` 有罪推定**：能用 safe 绝不用 `unsafe`；必须用时最小化封装、写清契约、过 Miri，并如实披露 Anneal 的证明项与外部假设（TCB）。

---

## 目录结构

```text
rust-skills/
├── SKILL.md                              # 统一入口：触发词 + 路由决策表 + 五条工程铁律
├── README.md                             # 项目说明文档（本文件）
├── LICENSE                               # MIT License
├── assets/
│   └── rust-skills-banner.png            # 16:9 宣传头图（Rust Logo + Ferris + 四大模块）
├── modules/                              # 路由命中后按需加载的 4 个专家子模块
│   ├── migrate.md                        # rust-anything 零停机渐进迁移工作流
│   ├── dev.md                            # 生产级 Rust 研发、异步并发与性能调优
│   ├── engineering-gates.md              # 四道工程铁门 (Doctor -> Init -> Build -> Gate)
│   └── unsafe-verify.md                  # unsafe 审计 + Miri + Google Anneal / Lean 4
├── references/                           # 深度速查参考文档（按需读取）
│   ├── idiomatic-patterns.md             # 惯用 Rust 设计模式与 AI 反模式清单
│   ├── bridge-matrix.md                  # 6+ 语言 FFI 桥接矩阵与高频语义陷阱
│   ├── migration-checklist.md            # 迁移预检、影子验证与回滚检查表
│   ├── type-driven-design.md             # Newtype / Typestate / 异步取消安全模板
│   ├── anneal-lean4-workflow.md          # Anneal MIR 捕获、Lean 4 规范/证明与回执解读
│   └── safety-comment-standard.md        # // SAFETY: 与 # Safety 契约编写模板
├── scripts/                              # 零依赖可执行诊断与门禁脚本
│   ├── rust-doctor.sh                    # 环境卫生、RUSTC_WRAPPER 冲突与 ./target 诊断
│   └── rust-gate.sh                      # 四道工程铁门一键执行脚本（支持 DEGRADED 告警）
└── resources/                            # 开箱即用的严苛工程配置模板
    ├── clippy.toml                       # 禁止 raw bool 参数、仅测试允许 unwrap/expect
    ├── Cargo.lints.toml                  # Cargo.toml [lints] 铁律片段
    └── deny.toml                         # cargo-deny 安全漏洞与许可证审计配置
```

---

## 致谢与许可

- 本技能集的工作流与理念整合自开源 Rust 工程生态：**`rust-anything`**（渐进式行为一致迁移）、**`ohmyrust`**（AI 写 Rust 工程防线）以及 Google 开源 **`Anneal`**（Apache 2.0，基于 Lean 4 的 Rust 形式化验证框架）。
- 本仓库采用 [MIT License](./LICENSE) 开源。
