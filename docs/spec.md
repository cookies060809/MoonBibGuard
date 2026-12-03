# 兼容性规范（normative）

本文档是 MoonBibGuard 的**规范性**说明：它定义工具承诺支持哪些 BibTeX 行为、这些行为如何影响每条诊断，以及明确不做什么。**当代码、README 与本文档不一致时，以本文档为准**，并必须同步修正另外两处（见 §10）。

之所以需要这份文档：一个检查器的价值取决于「它按什么标准判定」。只说「支持常见语法」既无法验收，也无法解释为什么某条诊断该报、某条不该报。本文档把范围钉在 BibTeX 规范自身的分层上，而不是钉在「实现省事」上。

## 1. 目标：BibTeX 的数据库层（L2），不是排版层

BibTeX 规范把工作分成两层，这两层是**规范里本来就分开的**，不是我们的裁剪：

| 层 | 内容 | 归属 | MoonBibGuard |
| --- | --- | --- | --- |
| **L1 数据库语法** | `.bib` 文件的写法：条目、字段、值表达式、`@string`、`@preamble`、`@comment` | `.bib` 文件本身 | **完全支持** |
| **L2 语义** | 条目之间的依赖（`crossref`、`xdata`）、宏展开、条目类型与字段的对应关系、引用键与正文的对应、多库合并后的键空间 | 数据库 + 引用 | **完全支持**（本文档 §4–§6） |
| **L3 呈现** | 参考文献如何排版：姓名缩写、期刊名缩写、排序、标点、`\bst` 样式 | 样式文件（`.bst`） | **不做，且不应做** |

引用一致性检查器工作在 L1 + L2：它要回答「这个键存在吗、这个条目字段够不够、这条文献有人用吗」。这些问题在 L3 之前就已经有确定答案，答案与样式无关。把 L3 排除在外不是能力缺口，而是**职责边界**：同一份 `.bib` 在 `plain`、`unsrt`、`apacite` 下排版结果完全不同，但「缺 `booktitle`」这件事与样式无关。

因此最终目标是：**对任何合法（且常见）的 `.bib` 文件，L1/L2 层面的判定与 BibTeX 自身一致；对 L3 不做任何判定，也不假装做过。**

## 2. 依据的规范文本

| 文本 | 用途 |
| --- | --- |
| Oren Patashnik, *BibTeXing*（BibTeX 0.99 发行说明，btxdoc） | `.bib` 数据库语法、`@string`、`crossref` 的原始定义 |
| *Tame the BeaST*（Nicolas Markey）第 2–4 章 | 上述规则的现代整理，用于交叉核对边界用例 |
| *BibLaTeX Manual* 的条目类型与字段表 | 仅作**字段建议**来源（哪些字段对哪些类型有意义）；语义判定仍以 BibTeX 为准 |

明确不把任何单一工具的行为当作规范：Pandoc/citeproc 走 CSL，字段模型与 BibTeX 条目类型并不一一对应。与它的差异写在 `docs/compatibility.md`，不写进本文档的「必须」条款。

## 3. L1：数据库语法（必须全部支持）

| 特性 | 语义 | 测试 |
| --- | --- | --- |
| 条目头 `@type{key, ...}` 与 `@type(key, ...)` | 两种括号都合法，可混用 | `bibtex_test`: 括号式条目 |
| 条目类型与字段名大小写不敏感 | `@Article`、`TITLE` 等价于小写 | `bibtex_test`: 大小写 |
| 引用键大小写**敏感** | 与 BibTeX 的键匹配一致：`Lee2024 ≠ lee2024` | `citation_test` + `analyzer_test` |
| 值表达式三种形态 | `{...}`、`"..."`、裸 token（宏名或数字） | `bibtex_test`: 引号 / 裸值 |
| 嵌套花括号 | `{{BERT}: ...}` 内层括号不被当作值结束 | `bibtex_test`: 嵌套花括号 |
| 引号值内的花括号 | `"a {nested} quote"` 仍以最外层引号结束 | `bibtex_test`: 引号 |
| `#` 拼接 | 字面量、宏、数字任意组合；字面量首尾空格保留，整值最后裁剪一次 | `bibtex_test`: `#` 拼接、`{NeurIPS} # { 2023}` |
| 跨行字段与空白折叠 | 连续空白折成一个空格；换行计入行号 | `bibtex_test`: 多行值、行号 |
| `%` 注释 | 行内到行尾 | `bibtex_test`: 注释行 |
| `@comment` / `@preamble` | 按平衡括号整体跳过，不产生诊断 | `bibtex_test`: 注释与 preamble |
| `@string` | 见 §5 | `bibtex_test`: `@string` 系列 |
| 错误恢复 | 一条坏条目跳到下一个 `@`，不吞掉后续条目 | `bibtex_test`: 未闭合、缺 `=` |
| 语法错误上报 | `MBG005`，带行号 | `bibtex_test`: 各类错误 |
| 中文 / UTF-8 | 按字符处理，不假设 ASCII | `bibtex_test`: 中文标题 |

## 4. L2：`crossref` 依赖语义（normative，核心）

`crossref` 是 BibTeX 里**唯一**一种条目间依赖：子条目（如 `@inproceedings`）用 `crossref = {父键}` 指向父条目（如 `@proceedings`），父条目提供 `booktitle`、`year`、`publisher` 等公共字段。它直接改变 MBG003 与 MBG004 的判定依据，因此这里逐条定义。

### 4.1 生效字段（effective fields）

一个条目的**生效字段** = 自身字段 ⊕ 沿 `crossref` 链继承来的字段。规则按优先级：

1. **自身字段永远优先**。子条目写了 `booktitle` 就用它，父条目不再覆盖。
2. **父条目除 `crossref` 外的全部字段**在子条目缺失时继承。`crossref` 本身不继承（否则链会自我延伸）。
3. **`proceedings.title` 可作为 `inproceedings.booktitle` 的来源**。这是标准样式在 crossref 场景下的既有做法：`@proceedings` 的 `title` 就是论文集名，子条目不必重复 `booktitle`。
4. **链式继承**：父条目自身也可有 `crossref`（如 `@proceedings → @book`），沿链最多解析 16 层。超过上限或形成循环时停止继承，并由 `MBG006` 报出循环。

实现：`crossref.mbt` 的 `effective_fields()`；测试：`crossref_test.mbt`（继承、优先、两级链）。

### 4.2 对诊断的影响

| 诊断 | 不看依赖时（错误做法） | 本规范（正确做法） |
| --- | --- | --- |
| **MBG004 缺必需字段** | 子条目没写 `booktitle` 就报缺失 | 在**生效字段**上判定：继承得到即视为存在；缺失时消息注明「crossref 目标 X 也没有提供该字段」 |
| **MBG003 未使用文献** | 父条目没被正文直接引用 → 报未使用 | 使用关系**沿依赖传播**：被引用的子条目使其父链全部视为已使用（BibTeX 不会单独打印父条目，只通过子条目使用它） |
| **MBG006 crossref 链接** | 无 | 目标不存在 / 自引用 / 循环 / 父条目类型不匹配，分别报告；`xdata` 的同类问题一并覆盖（§4.4） |

反例（这些是本规范要排除的误报）：

```bibtex
@proceedings{conf2024, title = {Proc. of the Conf.}, year = {2024}, publisher = {ACM}}
@inproceedings{lee2024, author = {Lee, K.}, title = {A Paper}, crossref = {conf2024}}
```

正文只引用 `[@lee2024]` 时：`lee2024` 的 `booktitle` 由 `conf2024.title` 继承 → **不报 MBG004**；`conf2024` 因被 `lee2024` 依赖而生效 → **不报 MBG003**。旧版本会把这两条都报出来，属于对规范理解错误导致的误报。

### 4.3 类型一致性

子条目类型决定可接受的父条目类型（其余类型不做限制）：

| 子条目 | 可接受的父条目 |
| --- | --- |
| `@inproceedings` / `@conference` | `@proceedings`、`@book` |
| `@incollection` | `@book`、`@proceedings` |
| 其他 | 不限制 |

不匹配记 `MBG006` **warning**（多数样式仍能排版，只是字段来源可疑），链接失效/自引用/循环记 **error**（BibTeX 会直接报 `crossref` 目标不存在或陷入循环）。

### 4.4 `xdata` 字段集（BibLaTeX 扩展）

`xdata` 是 BibLaTeX 引入的「字面字段集合」引用：一个 `@xdata` 条目只放字段，真实条目用 `xdata = {集合键}` 取用。它和 `crossref` 同构，但方向更弱——字段集不是文献，不会被单独打印。

| 规则 | 说明 |
| --- | --- |
| 合并顺序 | 自身字段 > `xdata` 字段集 > `crossref` 父条目。离条目最近的来源优先，冲突时先到者胜 |
| 多集合 | `xdata = {a, b}` 按声明顺序依次合并，先出现的字段优先 |
| 只接受 `@xdata` | `xdata` 指向普通条目记 `MBG006` warning（数据模型错用，不是致命错误） |
| 目标必须存在 | 指向不存在的键记 `MBG006` error |
| 循环 | `a → b → a` 记 `MBG006` error；合并时按深度上限截断，不会死循环 |
| 不做 `@set` | `@set` 是「多条文献的组合」语义，与字段集不是一回事，见 §7 |

`@xdata` 条目自身没有条目类型语义，因此**不参与「必需字段」与「必需标题」检查**；但它仍参与「未使用」检查——被任何条目 `xdata` 引用即视为使用。

### 4.5 多个文献库

`\bibliography{a,b}` 在 BibTeX 里是「多个 `.bib` 合并成一个键空间」。本工具用 `--bib a.bib --bib b.bib` 表达同一件事：

- 所有文件的条目进入**同一个键索引**，跨文件引用正常解析；
- 跨文件的 `crossref` / `xdata` 同样生效（见 `examples/multi-bib/`）；
- 跨文件的重复键记 `MBG002`，消息给出首次定义的文件与行号；
- 语法错误、缺字段、未使用等诊断各自指向**真正所属的文件**（条目的 `source` 字段）。

## 5. L2：`@string` 与内置宏

| 规则 | 说明 |
| --- | --- |
| 定义顺序 | `@string` 必须**在使用前**定义，与 BibTeX 的顺序处理一致；未定义的裸词报 `MBG005`（不再是静默保留原文） |
| 宏名大小写 | 不敏感，`@string{JMLR = ...}` 与 `jmlr` 等价 |
| 值表达式 | 与字段值同一套规则：允许 `#` 拼接、可引用已定义的宏 |
| 内置宏 | 12 个月份宏 `jan`…`dec` 预定义为 `January`…`December`（BibTeX 内置，不是样式）；显式 `@string{jun = ...}` 可覆盖 |
| 数字裸值 | `year = 2020` 是数字字面量，不按宏处理，也不报错 |
| 重定义 | 后定义覆盖先定义，不报诊断（BibTeX 允许） |

实现：`bibtex.mbt` 的 `parse_value` / `month_defaults`；测试：`crossref_test.mbt` 的「未定义宏」与「数字裸值」两条，`bibtex_test.mbt` 的 `@string` 系列。

## 6. L2：条目类型与必需字段

判定口径固定为：**按生效字段判断**（§4.1），缺失记 `MBG004` warning。

| 条目类型 | 必需字段 |
| --- | --- |
| `@article` | `author`, `title`, `year`, `journal` |
| `@inproceedings` / `@conference` | `author`, `title`, `year`, `booktitle`（可由父条目 `title` 继承） |
| `@book` / `@booklet` | `title`, `publisher`, `year` |
| `@incollection` | `author`, `title`, `booktitle`, `year` |
| `@phdthesis` / `@mastersthesis` | `author`, `title`, `school`, `year` |
| `@techreport` | `author`, `title`, `institution`, `year` |
| `@misc` / `@online` / `@unpublished` | `title` |
| 其他自定义类型 | `title` |

这张表**不来自样式文件**：`@article` 需要 `journal` 这一条在任何标准样式下都成立；样式只影响排版，不影响字段是否构成一个完整条目。表里没有列出的字段不做要求，也不用 `MBG004` 评判。

## 7. 明确不做（out of scope）

| 不做 | 为什么 | 遇到时行为 |
| --- | --- | --- |
| `.bst` 样式、排序、姓名缩写、期刊缩写 | L3 呈现层，与一致性无关 | 完全不涉入 |
| 字段内容的语义解释（`author` 的 `and`、`pages` 区间、`month` 缩写） | 属于 L3；且不同样式解释不同 | 值原样保留，参与「是否存在」判断 |
| LaTeX 命令求值（`\emph{}`、`\'e`） | 需要 TeX 引擎；检查器只需要字符串存在 | 原样保留，不做转义处理 |
| 完整 BibLaTeX 数据模型（`@set`、`date`/`journaltitle` 系列语义） | BibLaTeX 是另一套模型，混进同一套规则会让判定含混 | `@xdata` 的字段集引用已按 §4.4 支持；`@set` 与 `date` 语义不支持，按普通字段处理 |
| 联网核验文献真伪 | 破坏离线与可复现 | 不发起任何网络请求 |
| 自动修改 `.bib` / 正文 | 自动改源文件的信任成本高 | 只给建议文本，由用户执行 |
| 一个键对应多个 `.bib` 文件的合并 | —— | **已支持**：`--bib` 可重复，见 §4.5 |
| 编码转换（GBK 等） | 输入约定为 UTF-8 | 非 UTF-8 由用户先转码；BOM 在配置文件中已兜底 |

这张表的意义和 §3–§6 一样重要：**「不做」是明确的规范决定，不是尚未完成**。凡是表内项目，工具不会给出可能出错的部分实现。

## 8. 一致性矩阵（可用测试复核）

| 规范条款 | 实现 | 测试用例 |
| --- | --- | --- |
| §3 条目头两种括号 | `bibtex.mbt` | `bibtex_test`: 括号式条目 |
| §3 值表达式与嵌套 | `bibtex.mbt` | `bibtex_test`: 嵌套花括号 / 引号 / 裸值 |
| §3 `#` 拼接空格 | `bibtex.mbt` | `bibtex_test`: `{NeurIPS} # { 2023}` |
| §3 注释与 `@preamble` | `bibtex.mbt` | `bibtex_test`: 注释行 / preamble |
| §3 错误恢复 | `bibtex.mbt` | `bibtex_test`: 未闭合 / 缺 `=` |
| §4.1 继承与优先级 | `crossref.mbt` | `crossref_test`: 继承 / 自身优先 / 两级链 |
| §4.2 MBG004 用生效字段 | `analyzer.mbt` | `crossref_test`: 缺字段为 0 |
| §4.2 MBG003 依赖传播 | `analyzer.mbt` | `crossref_test`: 未引用时为 2 / 引用时为 0 |
| §4.3 类型一致性 | `crossref.mbt` | `crossref_test`: 类型不匹配为 warning |
| §4.4 `xdata` 合并与优先级 | `crossref.mbt` | `multi_test`: xdata 供给字段 / 自身优先 |
| §4.4 `xdata` 目标缺失 / 非字段集 / 循环 | `crossref.mbt` | `multi_test`: 缺失 error / 非 xdata warning / 循环 error |
| §4.4 `@xdata` 不参与必需字段检查 | `analyzer.mbt` | `multi_test`: xdata 条目无必需字段 |
| §4.5 跨文件解析与 `crossref` | `analyzer.mbt` | `multi_test`: 跨库解析 / 跨文件 crossref |
| §4.5 跨文件重复键与来源归属 | `analyzer.mbt` | `multi_test`: 重复键命名来源文件 / 语法错误归属 |
| §5 未定义宏 | `bibtex.mbt` | `crossref_test`: undefined macro |
| §5 内置月份宏 | `bibtex.mbt` | `bibtex_test`: month = jan |
| §6 必需字段表 | `analyzer.mbt` | `analyzer_test`: MBG004 系列 |
| 参照工具一致性 | — | `scripts/pandoc-compare.mjs`（8/8 组未定义键一致，见 `docs/pandoc-comparison.md`） |

## 9. 与「完整实现」的距离

L1/L2 的规范条款已全部实现并有测试覆盖。仍明确不做的两项：

1. **`@set`（BibLaTeX）**：那是「多条文献组合成一条」的语义，需要引入 BibLaTeX 数据模型，与字段集不是一回事。目前按普通条目解析，不解释其引用语义。
2. **`date` / `journaltitle` 等 BibLaTeX 字段的语义**：它们与 `year` / `journal` 并行，语义解释属 L3；字段存在性检查照常。

除此之外的缺口都是 L3（样式层）或接口层（编辑器集成），已在 §7 声明。矩阵见 §8。

## 10. 变更规则

- 任何影响判定的改动（新增规则、改动继承语义、改动必需字段表）必须**先改本文档**，再改代码与测试，三者同一次提交。
- README、`docs/rules.md`、`docs/architecture.md` 只做导读，与本文档冲突时以本文档为准。
- 版本号按语义化版本：判定语义变更 → minor；仅缺陷修复 → patch。
