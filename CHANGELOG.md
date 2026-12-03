# Changelog

本项目的所有重要变更记录在这里，格式参考 [Keep a Changelog](https://keepachangelog.com/zh-CN/1.1.0/)，版本号遵循语义化版本。

## [0.4.0] - 2026-12-03

本期补齐 `docs/spec.md` §9 里曾声明的两项已知缺口，并把「与 Pandoc 一致」从文档论断变成可重跑的对照。

### 新增

- **多个文献库合并**：`--bib` 可重复（`--bib a.bib --bib b.bib`），所有条目的键进入同一索引，等价于 `\bibliography{a,b}`。跨库引用、跨文件 `crossref` / `xdata` 全部生效；跨文件重复键记 `MBG002` 并给出首次定义的文件与行；语法错误、缺字段、未使用各自指向真正所属的文件（`BibEntry.source`）。新 API `analyze_libraries(docs, libs)`，`analyze_docs` 变成它的单库封装。示例 `examples/multi-bib/`。
- **`@xdata` 字段集**（BibLaTeX 扩展）：`xdata = {集合}` 可引用一个或多个 `@xdata` 条目。合并优先级为「自身字段 > `xdata` 集合 > `crossref` 父条目」，多集合按声明顺序先到者胜；`@xdata` 本身不参与必需字段检查，但被引用即视为使用。`MBG006` 扩展覆盖 `xdata` 目标缺失（error）、指向非 `@xdata` 条目（warning）、引用成环（error）。示例 `examples/xdata/`。
- **与 Pandoc 的运行时对照**：`scripts/pandoc-compare.mjs` 生成同输入用例，分别跑本工具与 `pandoc --citeproc`，比对「未解析引用键集合」，输出 `docs/pandoc-comparison.md`；CI 新增独立 `pandoc` job。当前 8 组用例 8/8 一致。

### 修复

- **截断条目被静默接受**：当最后一个字段的值恰好闭合、但条目缺少 `}` 时，`parse_entry_body` 的循环在 `i < n` 条件处退出，`broken` 没有被置位，于是这条残缺条目被当成正常条目。改为用显式的 `closed` 标志判断，并补了回归测试。

### 测试

- 117 → **129 项**（`multi_test.mbt` 11 项 + 解析回归 1 项）。演示场景 9 → 11 组。

## [0.3.0] - 2026-12-03

把「引用一致性」的判定依据钉在规范上：新增 `docs/spec.md`（规范性兼容目标），并补齐 BibTeX 里唯一一种条目间依赖 `crossref` 的语义。

### 新增

- **`docs/spec.md` 规范性兼容目标**：按 BibTeX 自身的分层定义边界——L1 数据库语法与 L2 语义全支持，L3 呈现层（`.bst` 样式、排序、姓名缩写）明确不做。含「规范条款 → 实现文件 → 测试用例」一致性矩阵与 out-of-scope 清单。README 与 `docs/rules.md` 改为引用它，不再出现「不做完整 BibTeX 语法」这类无法验收的表述。
- **`crossref` 字段继承**（`crossref.mbt`）：`effective_fields()` 计算生效字段——自身字段优先、父条目除 `crossref` 外全部继承、`@proceedings.title` 可作为 `@inproceedings.booktitle` 来源、支持多级链（上限 16 层）。
- **新规则 `MBG006`**：`crossref` 目标不存在 / 自引用 / 链成环记 error，父条目类型不匹配记 warning。
- **`examples/crossref/`**：一篇论文集 + 两篇靠 crossref 继承的论文，期望 0 错误 0 警告，已接入 `demo.ps1` / `demo.sh` / CI。
- **12 个月份内置宏**：`jan`…`dec` 预定义为 `January`…`December`，可被 `@string` 覆盖。

### 变更（判定语义，属 minor 变更）

- **MBG004 缺必需字段**改为在**生效字段**上判定：`crossref` 继承到即视为存在；确实缺时消息注明「crossref 目标 X 也没有提供该字段」。
- **MBG003 未使用文献**：使用关系沿 `crossref` 传播——被引用的子条目使其父链视为已使用（BibTeX 只通过子条目使用父条目，不单独打印），不再把父条目误报为未使用。
- **MBG005**：未定义的裸词（如 `journal = JMLR` 而 `JMLR` 未定义）从「静默按原文保留」改为报错；裸数字仍是数字字面量，不受影响。

### 测试

- 105 → **117 项**（`crossref_test.mbt` 12 项：继承、自身优先、两级链、目标缺失、自引用、循环、类型不匹配、未使用语义、未定义宏、数字裸值、宏先定义后使用）。

## [0.2.1] - 2026-11-30

把 `0.2.0` 之后的三处实用改进发出去：更少的噪声、更快的建议、可直接复用的接入方式。

### 新增

- **`ignore` 路径忽略规则**：配置文件新增 `ignore : Array[String]`，支持 `*`（单段）、`**`（跨段）、`?`（单字符）三种通配，路径统一归一为 `/` 分隔后匹配。命中忽略的**诊断**会被丢弃，但引用数仍然统计、仍然参与「未使用条目」判定——所以忽略 `docs/legacy/**` 不会让老文档里引用的文献变成"未使用"。
- **可复用工作流模板** `examples/github-actions/moonbibguard.yml`：复制到自己仓库即可按 tag 拉取并构建本工具，做引用门禁并上传 SARIF，只需改 `MBG_VERSION` / `BIB_FILE` / `MD_FILES` 三个变量。
- **`docs/devlog.md` 开发历程**：范围取舍、五个真实缺陷的根因与修法、AI 参与的边界、测试演进顺序、已知不足。

### 性能

- **编辑距离长度剪枝**：Levenshtein 距离不会小于两个串的长度差，`MBG001` 的「最相近键」候选在长度差已超出当前最优时直接跳过，不再建表。
  - 1,000 条文献 / 300 条未定义引用：**156.5 ms → 91.9 ms（约快 41%）**
  - 5,000 条文献 / 300 条未定义引用：607.9 ms → 548.2 ms（约快 10%）
  - 正常路径（无未定义引用）不受影响：1,000 条 68.6 ms、5,000 条 110.7 ms。
  - 数据来自 `scripts/bench.mjs`，同机同参数，关闭剪枝是把阈值临时改为 `100000` 测得。

### 测试

- 95 → **105 项**（新增 `ignore` 通配与剪枝边界用例）。

## [0.2.0] - 2026-11-28

面向开发者工作流的一版：让诊断不仅能打印，还能进入已有的代码扫描与项目配置体系。

### 新增

- **SARIF 2.1.0 输出**：`--format sarif` / `to_sarif(report, tool_version~)`。`ruleId` 用稳定代码（`MBG001` 等），`level` 映射为 `error` / `warning` / `note`，位置放进 `locations[0].physicalLocation`，路径统一为 `/` URI；有错误时 `invocations[0].executionSuccessful` 为 `false`。
- **配置文件 `.moonbibguard.json`**：支持 `rules`（`off` / `error` / `warning` / `info`）、`format`、`strict`、`bib`。当前目录自动读取，也可用 `--config` 指定；优先级为「命令行 > 配置 > 默认」。
- **配置的读写容错**：坏 JSON、顶层非对象、级别拼错都只打印提示并退回默认；Windows 编辑器写入的 UTF-8 BOM 自动剥离。
- **JSON Schema**：`schema/report.schema.json` 与 `schema/config.schema.json`，并配 `scripts/check-schema.mjs` 用零依赖校验器验证真实输出（CI 里执行）。
- **仿真实论文演示项目** `examples/paper-project/`：两章正文、5 条含 `@string` 宏 / 嵌套花括号 / DOI / `month = jun` 的文献，附 `.moonbibguard.json`，实测 0 错误 0 警告。
- **性能基准** `scripts/bench.mjs` 与 `docs/performance.md`：本机实测 1 万条文献 + 1 万条引用端到端 167 ms。
- **文档**：`docs/rules.md`（错误码语义、级别设计、配置与 SARIF 映射）、`docs/compatibility.md`（与 Pandoc 的语法对齐表、差异说明与自测方法）。
- **引用抽取边界用例**：页码 `pp. 12-15`、章节 `ch. 3`、前缀 `[see @a, ...]`、紧凑分号 `[@a;@b]`、加粗 `[**@b**]`、嵌套方括号，均在测试中固化。

### 变更

- 测试 72 → 95（新增配置 10 项、SARIF 6 项、引用边界 7 项）。
- 一键演示脚本从 6 组场景扩到 8 组（新增仿真实论文与 SARIF）。
- 版本号升至 `0.2.0`。

### 修复

- PowerShell `Set-Content -Encoding UTF8` 写出的 BOM 会让配置解析失败，现已在 `parse_config` 前统一剥离。

## [0.1.1] - 2026-11-26

### 新增

- `@string` 宏定义解析（`@string{acm = {ACM Press}}`），宏名大小写不敏感，宏表通过 `BibDatabase.macros` 暴露。
- BibTeX 的 `#` 拼接值（`booktitle = conf # { 2023}`），支持「宏 + 字面量」「字面量 + 字面量」「引号 + 宏」等组合。
- 多 Markdown 批量检查：新增库函数 `analyze_docs(docs, bibtex_text, bib_file~)`，`docs` 为 `(文件名, 正文)` 数组；未使用条目按全部文档的引用并集判定。
- CLI 新增 `--bib <文件>`，用于显式指定文献库后再传多个 Markdown；不带该参数时仍兼容 `mbg a.md b.bib` 的旧写法。
- CLI 新增 `--format text|json|github`；`github` 输出 GitHub Actions workflow command，可在 PR 的 Files changed 里逐行注解。
- CLI 新增 `--strict`：警告也返回退出码 1，便于在 CI 中把「未使用文献」也当作门禁。
- 新增 `to_github(report)` 与 `slash_path(path)` 两个公开函数。
- 新增 `examples/book/` 演示：两章 Markdown + 含 `@string` 的文献库，覆盖跨文件引用合并、笔误建议与真正未使用的条目。
- 新增 `scripts/demo.ps1` / `scripts/demo.sh` 一键演示脚本：串跑六组场景并断言退出码。
- 新增 `docs/architecture.md`（分层、解析器状态机、规则复杂度、FFI 边界、测试策略）与 `docs/submission.md`（赛事验收对照与复现清单）。

### 变更

- 诊断中的文件路径统一归一为 `/` 分隔并去掉前导 `./`，Windows 与 Linux 下 JSON 报告完全一致（`examples/expected.json` 可作为回归基准）。
- `parse_braced` / `parse_quoted` 不再裁剪字面量首尾空格，改为在 `parse_value` 结尾对整值裁剪；这是让 `#` 拼接不粘连的必要前提。
- `@string` 块未闭合时一定会报一条 `MBG005`，此前该错误可能被循环条件吞掉。

### 修复

- `@string{...}` 缺少闭合花括号时静默通过的问题。
- `{A} # { B}` 拼接结果变成 `AB` 的问题。
- JSON 报告中 Windows 反斜杠导致的跨平台快照不一致。

### 测试

- 测试数从 57 增至 72：新增 `@string` 展开、`#` 拼接（3 种组合）、宏大小写、未知裸词保留、`@string` 未闭合、多文档合并判定、出错文件归属、空文档列表、GitHub 注解格式、路径归一。

## [0.1.0] - 2026-11-26

### 新增

- BibTeX 字符级状态机解析器：嵌套花括号、引号值、裸值、跨行字段、`%` 注释、`@comment/@preamble` 跳过、错误后恢复到下一条 `@`。
- Markdown 引用提取：`[@key]`、`[@a; @b]`、`[-@key]`、`[@key, p. 33]`，跳过围栏代码块与行内代码，带 1-based 行号与键起始列号。
- 五条诊断规则：`MBG001` 未定义引用（带 Levenshtein 建议）、`MBG002` 重复键、`MBG003` 未使用文献、`MBG004` 缺必需字段、`MBG005` 语法错误。
- 报告输出：终端文本、稳定 JSON、`--json` / `-o` / `--quiet` 选项，退出码 `0/1/2`。
- CLI 使用 Node.js 仅做 `argv` 与文件读写，全部分析逻辑在 MoonBit 中完成。
- 四组演示数据（`examples/`、`clean/`、`broken/`、`boundary/`）与 `examples/expected.json` 回归基准。
- GitHub Actions CI：`moon check --deny-warn`、`moon test`、`moon build`、端到端退出码校验、`moon fmt` 幂等检查。
- 发布到 Mooncakes：`cookies060809/moonbibguard@0.1.0`。
