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
| **一次性重写老项目风险爆表** | 拒绝 Big-Bang Rewrite，走 **分析 → 录制行为 → 原生桥接 → 差分回放 → 整站抬升** 零停机渐进闭环 | **`rust-anything`** (`PyO3` / `napi-rs` / `cgo` / `JNI` / `magnus`) |
| **AI 写 Rust 满屏 `.unwrap()`、`.clone()`、锁跨 `.await`** | 落地 **Type-Driven 设计**（Newtype / Typestate）+ 分层错误（`thiserror`/`anyhow`）+ 先基准测量再优化 | 生产级 Rust 架构规范 & `proptest` / `criterion` |
| **Workspace 漏测、Lint 未继承、`RUSTC_WRAPPER` 冲突、假装测试通过** | 焊死 **四道工程铁门**（环境优先级诊断 → 严苛 Lint 策略生效核验 → 依赖审计 → 全成员抗退化测试），缺失或未生效项显式标 **`DEGRADED`** | **`ohmyrust`** 范式 + 内置诊断/门禁脚本 |
| **`unsafe` 脱离编译器兜底，暗藏 UB** | `最小化 → 安全封装 → // SAFETY: 证明 → Miri → Anneal 前置预检与 Lean 4 证明 → 六态回执与 TCB 审计` | **Miri** + Google **`Anneal`** + **Lean 4** |

---

## 四大核心模块

根入口 [SKILL.md](./SKILL.md) 精简紧凑，区分**只读评审/架构设计**与**实际代码修改/验证**两种模式，命中请求后只按需读取相关子模块，不浪费上下文 Token：

### 1. 零停机渐进迁移 · [`modules/migrate.md`](./modules/migrate.md)
- 提供**单元替换**（`analyze → bridge [--batch] → record → port → diff → gate`）与**整应用切换**（`app record → app front-door → app wire → app replay → obligations --check → app lift`）两套可直接复用的命令流。
- 覆盖 **Python / TypeScript / JavaScript / Go / Java / Ruby / C** 自动迁移（以及 C++ 的手动 `cxx` 桥接），详解高频语义陷阱（UTF-16 vs UTF-8、Python 负除数取模 vs Rust `rem_euclid`、Go `nil` 切片、FFI 异常/panic 边界）。
- 未安装 `rust-anything` 时自动降级为可逆编码 Golden Fixture 差分验证并显式标 `DEGRADED`。

### 2. 生产级 Rust 研发 · [`modules/dev.md`](./modules/dev.md)
- **类型先行**：用 Newtype（Parse, don't validate）和 Typestate（经 `rustc` 编译验证）在编译期消灭非法状态，禁止裸布尔参数。
- **异步与并发纪律**：严禁持有 `std::sync::Mutex` 跨 `.await`，区分真 cancellation-safe 原语与 `Notify::notified()` 队列丢失陷阱，CPU 密集任务按实测开销剥离并限制并发上限。
- **测试金字塔与数据驱动调优**：单元测试 + Doc-Test + `proptest` 属性测试 + `criterion` 基准对比，无 Profile 数据绝不盲目写 `unsafe`。

### 3. 四道工程铁门 · [`modules/engineering-gates.md`](./modules/engineering-gates.md)
- 遵循 **`Doctor → Init → Build → Gate`** 确定性闭环，优先支持上游 `ohmyrust` CLI（`doctor` / `init --dry-run` / `gate`），并提供跨 macOS Bash 3.2 与 GNU Linux 的内置脚本：
  1. **Gate 1 · 环境与构建卫生**（[`scripts/rust-doctor.sh`](./scripts/rust-doctor.sh)）：按 Cargo 真实优先级计算 `rustc-wrapper` 与 `rustc-workspace-wrapper` 生效层（区分无害覆盖与真实叠罗汉；阻断退出码 `2` 时短路跳过后续 Cargo 编译）；通过 `cargo metadata` 解析真实 `target_directory`（兼容 `CARGO_TARGET_DIR`、带空格路径与符号链接）。
  2. **Gate 2 · 静态格式、Clippy 与 Lint 策略覆盖**：`2a` 检查 `cargo fmt`；`2b` 按统一 workspace/包范围跑 `cargo clippy -- -D warnings`；`2c` 逐包核验必需严格规则是否真正配置或继承，缺配置或未继承显式标 **`DEGRADED`**。
  3. **Gate 3 · 依赖与供应链审计**：支持显式 `--deny-config` 与项目/workspace `deny.toml`，复用相同 feature 范围执行 `cargo deny check`。
  4. **Gate 4 · 抗退化验证门禁**（[`scripts/rust-gate.sh`](./scripts/rust-gate.sh)）：统一按 `cargo metadata` 覆盖全部 workspace 成员（防止漏掉非 `default-members`），记录实际通过测试数（0 测试报 `DEGRADED`），并在纯二进制 crate 上自动将 doctest 标为 **`N/A`** 而非误报失败。

### 4. `unsafe` 审计与形式化验证 · [`modules/unsafe-verify.md`](./modules/unsafe-verify.md)
- 强制六步纵深防御：**最小化 → 安全封装 → `# Safety` / `// SAFETY:` 契约 → Miri 动态 UB 检测（核验实际运行测试数 > 0）→ Anneal 兼容预检与 Lean 4 证明 → 六态回执与 TCB 审计**。
- 将验证结论严格区分为 **Proven / Assumed·TCB / Counterexample / Unproven / Out-of-Scope / Blocked** 六态，避免把未完成证明或环境阻塞误报为代码缺陷。

> [!IMPORTANT]
> **关于 Google Anneal（Alpha）的兼容与边界声明**：
> 1. Anneal 的 Cargo manifest 快捷入口目前会拒绝 `[lints]`、`[workspace.lints]` 及常见 `.cargo/config.toml` `[build]` 配置；对已加固 lint 的仓库需走前置检查、上游显式 proof/request 流程或绑定源码提交/SHA-256 的独立验证夹具。
> 2. **FFI（`extern "C"`）与内联汇编（`asm!`）暂不在 Anneal Alpha 验证范围内**，须配合 Miri、`cargo-fuzz`、Sanitizers 与人工 Soundness 审计补位。

---

## 单包渐进路由架构

```mermaid
flowchart LR
    U["用户任务 / 存量代码库"] --> R["SKILL.md<br/>意图识别 · 读写模式分流 · 五条铁律"]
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

### 环境依赖
- **基础**：Bash 3.2+（macOS / Linux）、Rust 工具链（`rustc`、`cargo`）、`python3`（用于解析 `cargo metadata` 与逐包 lint 继承核验）
- **推荐可选工具**：`rustfmt`、`clippy`、`cargo-deny`、`cargo-nextest`、`ohmyrust`、`rust-anything`、`cargo-anneal`、nightly `miri`

### 方式一：通过 `skills` CLI 一键安装（推荐）

```bash
# 查看仓库内可发现的 skill
npx skills add ckken/rust-skills --list

# 安装到当前或全局 Agent 环境
npx skills add ckken/rust-skills
```

### 方式二：Git 克隆安装（按宿主区分目录）

| 宿主 / Agent | 项目级路径（推荐团队共享） | 全局路径（本机生效） |
| :--- | :--- | :--- |
| **Antigravity** | `.agents/skills/rust-skills` | `~/.gemini/config/skills/rust-skills` |
| **Claude Code** | `.claude/skills/rust-skills` | `~/.claude/skills/rust-skills` |
| **Codex** | `.agents/skills/rust-skills` | `~/.codex/skills/rust-skills` |
| **Cursor** | `.cursor/skills/rust-skills` | `~/.cursor/skills/rust-skills` |

```bash
# 示例：克隆到项目级 .agents/skills/rust-skills
git clone https://github.com/ckken/rust-skills.git .agents/skills/rust-skills
```

### 方式三：直接在本地跑工程诊断与四道门禁

```bash
# 设 SKILL_ROOT 为 rust-skills 的安装目录，PROJECT_DIR 为目标 Rust 仓库
bash "$SKILL_ROOT/scripts/rust-doctor.sh" "$PROJECT_DIR"

# 默认覆盖整个 workspace；支持 --strict / --package / --features / --no-default-features / --target / --deny-config
bash "$SKILL_ROOT/scripts/rust-gate.sh" "$PROJECT_DIR"
bash "$SKILL_ROOT/scripts/rust-gate.sh" --strict --no-default-features --features "tokio-rt" "$PROJECT_DIR"
```

示例门禁回执输出：

```text
============================================================
  FOUR IRON GATES RECEIPT
============================================================
  Covered packages           : core,cli
  Scope / Feature / Target   : --workspace | --all-features | <host>
  Gate 1  (Env Hygiene)      : PASS
  Gate 2a (cargo fmt)        : PASS
  Gate 2b (cargo clippy)     : PASS
  Gate 2c (lint policy)      : PASS
  Gate 3  (cargo deny)       : DEGRADED (cargo-deny not installed)
  Gate 4a (unit/integ tests) : PASS (cargo test, 24 passed)
  Gate 4b (doc-tests)        : PASS (3 passed)
============================================================
RESULT: DEGRADED — Some gates or lint policies could not run or are not active. Report explicitly!
```

---

## 典型使用方式

安装完成后，在对话中直接描述目标即可自动命中对应路由：

- **老代码迁移**：*「帮我分析这个 Python 计费模块，按 `rust-anything` 流程用 PyO3 无停机迁移到 Rust，并做行为一致性差分验证。」*
- **生产研发**：*「设计一个基于 Tokio 的高并发日志聚合服务，要求 Typestate 状态机、零 `.unwrap()`，并附带 `proptest` 和 `criterion` 基准。」*
- **屎山治理**：*「先跑一次 `rust-doctor` 排查编译缓存与 wrapper 优先级，再给整个 workspace 配齐严格 Clippy/deny 规则并跑通四道工程铁门。」*
- **`unsafe` 审计与验证**：*「审计 `src/ring_buf.rs` 里的所有 `unsafe` 块，补全 `// SAFETY:` 契约，跑 Miri，并评估是否适合用 Google Anneal + Lean 4 验证。」*

---

## 五条不可违背的工程铁律

1. **生产零静默崩溃**：库与服务生产路径禁用 `.unwrap()` / `.expect()`，统一返回结构化 `Result`。
2. **门禁绝不撒谎**：未实际跑完格式化、Clippy、逐包策略核验与全成员测试绝不宣称通过；缺失工具或未生效规则必须显式标注 `DEGRADED`。
3. **行为一致优先于一把梭重写**：存量迁移必须先录制行为基准，在已录制语料上达到 0 偏差后再切换调用方。
4. **先治构建卫生再排错**：严禁叠加多层 Cargo wrapper（发现冲突即退出码 `2` 短路阻断），基于真实 `target_directory` 管控缓存膨胀。
5. **`unsafe` 有罪推定**：能用 safe 绝不用 `unsafe`；必须用时最小化封装、写清契约、过 Miri，并按六态如实披露 Anneal 的证明边界与外部假设（TCB）。

---

## 目录结构

```text
rust-skills/
├── SKILL.md                              # 统一入口：SKILL_ROOT 解析 + 意图路由 + 读写模式分流 + 五条铁律
├── README.md                             # 项目说明文档（本文件）
├── LICENSE                               # MIT License
├── assets/
│   └── rust-skills-banner.png            # 16:9 宣传头图（Rust Logo + Ferris + 四大模块）
├── modules/                              # 路由命中后按需加载的 4 个专家子模块
│   ├── migrate.md                        # rust-anything 单元替换 & 整应用切换工作流
│   ├── dev.md                            # 生产级 Rust 研发、异步并发与性能调优
│   ├── engineering-gates.md              # 四道工程铁门 (ohmyrust CLI + 内置脚本)
│   └── unsafe-verify.md                  # unsafe 审计 + Miri + Google Anneal / Lean 4
├── references/                           # 深度速查参考文档（按需读取）
│   ├── idiomatic-patterns.md             # 惯用 Rust 设计模式与 AI 反模式清单
│   ├── bridge-matrix.md                  # 多语言 FFI 桥接矩阵与高频语义陷阱
│   ├── migration-checklist.md            # 迁移预检、影子验证与回滚检查表
│   ├── type-driven-design.md             # Newtype / Typestate / 异步取消安全模板（经 rustc 验证）
│   ├── anneal-lean4-workflow.md          # Anneal Alpha 预检、Lean 4 规范/证明与六态回执解读
│   └── safety-comment-standard.md        # // SAFETY: 与 # Safety 契约编写模板
├── scripts/                              # 跨 macOS Bash 3.2 / GNU Linux 可执行脚本
│   ├── rust-doctor.sh                    # wrapper 优先级、真实 target_directory、工具链与逐包 lint 诊断
│   └── rust-gate.sh                      # 全成员四道工程铁门一键执行（支持 --strict / 自定义 feature / N/A doctest）
└── resources/                            # 开箱即用的严苛工程配置模板
    ├── clippy.toml                       # 禁止裸 bool 参数、仅测试允许 unwrap/expect
    ├── Cargo.lints.toml                  # 单 Crate / Workspace 两套 [lints] 模板
    └── deny.toml                         # cargo-deny v2 安全漏洞、许可证与路径依赖审计模板
```

---

## 上游生态致谢与许可

- **`rust-anything`**：行为验证驱动的增量式多语言迁移工具链与 MCP 服务
- **`agnogad/ohmyrust`**：AI Coding Agent 场景下的 Rust 工程卫生与四道门禁范式
- **`google/anneal`**（Apache 2.0）：基于 Lean 4 的 Rust 形式化验证框架（Alpha）
- 本仓库采用 [MIT License](./LICENSE) 开源。
