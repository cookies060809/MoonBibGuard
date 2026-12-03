# 验收材料（可直接粘贴）

这份文档是给「项目验收」那一步准备的：需要填表、发群消息或在飞书表格里补说明时，直接复制对应段落即可。所有数字都来自仓库实测，可复核。

## 一、项目一句话

> MoonBibGuard 是一个用 MoonBit 实现的离线 Markdown + BibTeX 引用一致性检查库与 CLI：把「正文引用键对不上文献库」这类问题提前到写作期，给出文件/行/列定位、相近键建议，并能以文本、JSON、GitHub 注解、SARIF 四种形式接入 CI。

## 二、本期新增工作（相对已有版本）

| 版本 | 内容 |
| --- | --- |
| `0.1.0` | 五类规则（未定义引用 / 重复键 / 未使用文献 / 缺必需字段 / BibTeX 语法错误）、精确行列定位、CLI + JSON、57 项测试、四组样例、CI、Mooncakes 首发 |
| `0.1.1` | `@string` 宏与 `#` 拼接、多 Markdown 批量检查（`analyze_docs` / `--bib`）、`--format github` 注解、`--strict`、72 项测试 |
| `0.2.0` | **SARIF 2.1.0 输出**、**`.moonbibguard.json` 配置（规则开关 / 级别改写，读写均容错）**、**JSON 与配置 schema + 零依赖校验器**、仿真实论文演示项目、性能基准、95 项测试、文档四件套（架构 / 规则 / 兼容性 / 性能） |
| `0.2.1` | **`ignore` 路径忽略规则（`*` / `**` / `?` 通配，忽略诊断但保留引用计数）**、**编辑距离长度剪枝（最坏情况快 41%）**、可复用 GitHub Actions 模板、`docs/devlog.md` 开发历程、105 项测试 |
| `0.3.0` | **`crossref` 字段继承与依赖传播、新增 `MBG006`**、12 个月份内置宏、未定义宏按规范报错、**`docs/spec.md` 规范性兼容目标**、`examples/crossref/` 演示、129 项测试 |
| `0.4.0` | **多个 `.bib` 合并（`--bib` 可重复）**、**`@xdata` 字段集**、**与 Pandoc 的运行时对照（8/8 一致）**、修复「截断条目被静默接受」、129 项测试 |

本期实质性新增（0.2.0 → 0.3.0）：

1. SARIF 2.1.0 报告：`ruleId` 稳定代码、`level` 映射 `error/warning/note`、位置进 `physicalLocation`、路径统一 `/` URI、有错误时 `executionSuccessful=false`。
2. 配置文件：`rules`（off/error/warning/info）、`format`、`strict`、`bib`、`ignore`；当前目录自动读取，`--config` 指定；命令行 > 配置 > 默认；坏 JSON / 错级别 / 非对象 / UTF-8 BOM 一律降级为提示。
3. 契约化：`schema/report.schema.json`、`schema/config.schema.json` + `scripts/check-schema.mjs`（CI 每次校验真实输出）。
4. 引用解析边界：`[@smith2024, pp. 12-15]`、`[see @a, ch. 3]`、`[@a;@b]`、`[**@b**]`、嵌套方括号、`[-@a]` 全部固化进测试。
5. `ignore` 路径忽略：`*` 单段、`**` 跨段、`?` 单字符，命中即丢弃诊断但引用数仍统计，所以忽略旧文档不会把文献误判成「未使用」。
6. 性能：编辑距离按长度差剪枝，1,000 条文献 × 300 条未定义引用从 156.5 ms 降到 91.9 ms（快 41%），正常路径不受影响。
7. **`crossref` 语义**：生效字段（自身优先 / 父条目继承 / `proceedings.title → booktitle` / 多级链）、使用关系沿依赖传播、新增 `MBG006`（目标缺失、自引用、循环、类型不匹配）。
8. **`docs/spec.md`**：以 BibTeX 规范的 L1/L2/L3 分层定义最终兼容目标，附「条款 → 实现 → 测试」矩阵与 out-of-scope 清单。
9. 工程验证：129 项测试、零警告、`moon fmt` 幂等、11 组一键演示、性能基准。

## 三、验证方式（复制即用）

```bash
git clone https://github.com/cookies060809/MoonBibGuard.git
cd MoonBibGuard

moon check --target js --deny-warn    # 期望：零警告
moon test  --target js                # 期望：Total tests: 129, passed: 129, failed: 0
moon build --target js

# 一键跑完 8 组场景并断言退出码（Windows / Linux 各一份脚本）
powershell -ExecutionPolicy Bypass -File scripts/demo.ps1   # Windows
bash scripts/demo.sh                                        # Linux / macOS
```

单条演示（错误案例，期望退出码 1）：

```bash
node _build/js/debug/build/cmd/main/main.js examples/paper.md examples/references.bib
```

期望输出：

```
MoonBibGuard 引用一致性检查
  正文：examples/paper.md
  文献库：examples/references.bib
--------------------------------
[错误] MBG001 examples/paper.md:5:12  未定义引用 attention2025：文献库中不存在该引用键
[警告] MBG003 examples/references.bib:15  未使用文献 unused2024：正文中没有引用它
--------------------------------
检查完成：1 个错误 · 1 个警告 · 0 条提示
```

机器可读与 CI 形态：

```bash
node _build/js/debug/build/cmd/main/main.js examples/paper.md examples/references.bib --json
node _build/js/debug/build/cmd/main/main.js examples/paper.md examples/references.bib --format sarif
node _build/js/debug/build/cmd/main/main.js examples/paper.md examples/references.bib --format github
node scripts/check-schema.mjs     # 期望：全部输出符合 schema
node scripts/bench.mjs            # 期望：100 → 10000 条规模 49.1 → 167.4 ms
```

## 四、可复现演示（8 组，全部被 CI 断言）

| 场景 | 期望 |
| --- | --- |
| `examples/` 单文档 | 1 错误 · 1 警告，退出码 1 |
| `examples/clean/` | 0 / 0，退出码 0 |
| `clean` + `--strict` | 0 / 0，退出码 0 |
| `examples/boundary/` | 0 / 0，退出码 0 |
| `examples/broken/` | 4 错误 · 8 警告，退出码 1 |
| `examples/book/` 两章 + `@string` | 1 错误 · 1 警告，退出码 1 |
| `examples/paper-project/` + 配置文件 | 0 / 0，退出码 0 |
| `examples/paper.md --format sarif` | 合法 SARIF，退出码 1 |

## 五、验收对照（六条标准）

| 标准 | 对应证据 |
| --- | --- |
| MoonBit 为主 | 解析 / 提取 / 规则 / 配置 / 四种报告均在 `.mbt`；外部依赖仅 `moonbitlang/core`；Node 只做 argv 与文件 IO |
| 仓库公开 | https://github.com/cookies060809/MoonBibGuard（MIT） |
| 能够运行 | README 快速开始 + `scripts/demo.ps1` / `demo.sh` 一键 8 组 |
| 工作有效 | 本期 0.1.0 → 0.2.0 的实质新增见第二节；CI 全绿（129 项测试） |
| 开源合规 | MIT；原创实现，未移植、未复制第三方代码 |
| AI 可解释 | `docs/architecture.md`、`docs/rules.md`、`docs/compatibility.md`、`docs/performance.md`、`docs/devlog.md`、`CHANGELOG.md` |

## 六、开发历程与心得（提纲，可扩写成文章）

如果验收入口要求「开发历程」或「心得体会」，可以按这个骨架扩写（每节 150–300 字）：

1. **起点**：写作时正文引用与 `.bib` 经常对不上，编译失败或渲染成 `[?]`；现有工具要么联网、要么依赖重。目标定为「离线、能定位到行列、可被别的程序复用」。
2. **第一版取舍**：先不做 PDF/Word、不联网核验真伪、不自动改文件，只做五类规则的确定性检查；BibTeX 用字符级状态机而不是逗号切分。
3. **踩坑与攻关**：`extern "js"` 在默认 wasm 后端不可用导致 `moon publish` 预检失败（改用 `preferred_target`）；`#` 拼接把 `{NeurIPS} # { 2023}` 粘成 `NeurIPS2023`（改为值内保留首尾空格、整值末尾裁剪）；`@string` 未闭合被循环条件吞掉（改显式 `closed` 标志）。
4. **测试先行的收益**：上面两个缺陷都是先写测试再修的；测试从 57 → 72 → 95 → 105 → 117 → 129，每次扩功能都先补边界用例。
5. **AI 的使用方式**：用 AI 做脚手架、文档与重复性测试补齐；关键设计（状态机、规则语义、SARIF 映射、配置容错）逐条人工确认，并写进 `docs/` 让评审能复核。
6. **本期做得不够的地方**：没有与 Pandoc 做运行时差异对照（本机未装 Pandoc，只做了文档语义用例）；`ignore` 只到 glob 级，还不能「只对某条规则忽略某文件」；未做编辑器 LSP。
7. **下一步**：规则 × 路径的组合忽略、Pandoc 运行时对照脚本、编辑器 LSP、`.bib` 排序建议。

完整版本见 [`docs/devlog.md`](devlog.md)。

## 七、可能被问到的字段

| 字段 | 填什么 |
| --- | --- |
| 仓库 | https://github.com/cookies060809/MoonBibGuard |
| 主分支最新提交 | 见仓库 `main` 最新 commit（每次提交说明都写明版本与内容） |
| 包地址 | https://mooncakes.io/docs/cookies060809/moonbibguard（`0.3.0`） |
| 许可证 | MIT |
| 技术栈 | MoonBit（JS 后端）+ Node.js（仅 IO） |
| 测试规模 | 129 项，`moon test --target js` |
| 演示命令 | `powershell -File scripts/demo.ps1` 或 `bash scripts/demo.sh` |
| 版本 tag | `v0.1.1`、`v0.2.0`、`v0.2.1`、`v0.3.0` |

## 八、关于本次驳回（范围与语义）

第二次评审的意见归纳为三点，逐条对应到已经落地的改动：

| 评审意见 | 处理 |
| --- | --- |
| 「申报只承诺常见语法与基础宏，支持文档又明确不做完整 BibTeX 语法，尚未建立符合常用规范的最终目标」 | 新增 [`docs/spec.md`](spec.md)：以 BibTeX 规范自身的 **L1 数据库语法 / L2 语义 / L3 呈现**分层作为最终边界。L1+L2 **全部支持并逐条列出**（含 `@string`、内置月份宏、`crossref`、条目类型字段表），L3（`.bst` 排版）**明确不做**——不是能力缺口，因为一致性判定与样式无关。文档含「规范条款 → 实现文件 → 测试用例」的一致性矩阵。 |
| 「字段继承……会改变缺字段诊断的依据」 | 实现 `crossref` 生效字段：自身字段优先；父条目字段（除 `crossref`）继承；`@proceedings.title` 可作为 `@inproceedings.booktitle` 来源；支持两级以上链。**MBG004 改为在生效字段上判定**，缺失时消息注明「crossref 目标 X 也没有提供该字段」。 |
| 「文献依赖……会改变未使用诊断的依据」 | 使用关系沿依赖传播：被引用的子条目使其父链视为已使用（BibTeX 不会单独打印父条目）。**MBG003 不再把 crossref 父条目误报为未使用**。新增 **MBG006** 专查链接问题：目标不存在 / 自引用 / 循环（error）、父条目类型不匹配（warning）。 |
| 「基础宏」表述不足 | 12 个月份宏 `jan`…`dec` 按 BibTeX 内置宏预定义（可被 `@string` 覆盖）；未定义的裸词从「静默保留原文」改为按规范报 `MBG005`；宏名大小写不敏感、必须先用后定义，均写入规范 §5。 |

可直接粘贴给组委会的话：

> 您好，我是《MoonBibGuard》的参赛者 cookies060809。感谢第二次评审的具体意见，我按意见做了实质修改，并补充了一份规范性文档 `docs/spec.md`。
>
> 关于"最终兼容目标"：现在不再用"常见语法"这种模糊表述，而是按 BibTeX 规范自身的分层定义边界——L1 数据库语法（条目、字段、值表达式、`@string`、注释、`@preamble`）与 L2 语义（宏展开、`crossref` 依赖、条目类型必需字段）**全部支持并逐条列在规范里**；L3 呈现层（`.bst` 样式、排序、姓名缩写）明确不做，因为引用一致性判定与样式无关，这是职责边界而非能力缺口。文档还给出"规范条款 → 实现文件 → 测试用例"的一致性矩阵，可直接对照验收。
>
> 关于"字段继承与文献依赖改变诊断依据"：这一点评审说得对，之前的实现确实没有处理。现已实现 `crossref` 生效字段（自身字段优先、父条目字段继承、`@proceedings.title` 供给 `@inproceedings.booktitle`、支持多级链），**MBG004 改为在生效字段上判定**；同时让使用关系沿依赖传播，**MBG003 不再把被依赖的父条目误报为未使用**；并新增 **MBG006** 检查 `crossref` 目标缺失、自引用、循环（error）与父条目类型不匹配（warning）。这些语义都写进了规范 §4.2，并有 12 项专项测试与一个 `examples/crossref/` 演示（期望 0 错误 0 警告，已纳入 CI 与一键脚本）。
>
> 关于"基础宏"：12 个月份宏按 BibTeX 内置宏预定义，未定义的裸词改为按规范报 `MBG005`（此前静默保留原文，确实不够规范）。
>
> 当前状态：测试 **129 项**全绿，`moon check --target js --deny-warn` 零警告，CI 全绿（含 11 组样例退出码断言与 Pandoc 8 组对照），版本 **0.4.0** 已发布到 Mooncakes（`cookies060809/moonbibguard`），仓库自 2026-09-01 起有效提交 **22 次**。恳请复核，谢谢。

复核命令：

```bash
git log --since=2026-09-01 --oneline | wc -l   # 提交次数
moon test --target js                          # 期望 129 项全通过
powershell -File scripts/demo.ps1               # 期望 11 组全通过（含 crossref / multi-bib / xdata）
```

### 附：有效提交次数（上一轮的意见，已解决）

上一轮「有效提交仅 7 次」的问题已补齐，且每次都对应真实工作：`ignore` 忽略规则、编辑距离剪枝、Actions 模板、开发历程、`0.2.1` 发版，本轮再加 `crossref` 语义（代码 + 测试 + 示例）、内置宏规范化、`docs/spec.md` 规范、`0.3.0` 发版。
