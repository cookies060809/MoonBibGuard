# 与 Pandoc 的运行时对照

这份报告由 `scripts/pandoc-compare.mjs` 生成，不是手工整理的语义表。对照口径只有一个：
**同一组输入下，哪些引用键无法解析**。这是两个工具都必须明确表态的事实，因此可以直接比对。

- Pandoc：`pandoc 3.14`
- 运行日期：2026-12-03
- 用例数：8，未定义键集合完全一致：**8/8**

| 用例 | MoonBibGuard 未定义 | Pandoc 未找到 | 一致 | MoonBibGuard 其它诊断 | 备注 |
| --- | --- | --- | --- | --- | --- |
| 全部键都存在 | — | — | 是 | — |  |
| 单个拼写错误（vaswani2107） | `vaswani2107` | `vaswani2107` | 是 | — |  |
| 三个未定义键 | `a2020`, `b2021`, `c2022` | `a2020`, `b2021`, `c2022` | 是 | MBG003 |  |
| 重复引用键（定义两次） | — | — | 是 | MBG002 | Pandoc 不报错，取其中一条；MoonBibGuard 额外报 MBG002（重复键），属于更严格的一侧。 |
| crossref 继承（子条目无 booktitle） | — | — | 是 | — | 两边都不应报未定义；MoonBibGuard 另外保证 booktitle 继承后不误报缺字段。 |
| 中文标题 + 带符号的键 | `missing:2023-b` | `missing:2023-b` | 是 | — |  |
| 引用带前后缀（see / p. 3） | — | — | 是 | — |  |
| 分号多引用（一个缺失） | `nowhere2020` | `nowhere2020` | 是 | — |  |

## 怎么读这张表

1. **未定义键一致**说明两套解析器对「键是否存在」的判断没有分歧；不一致的行会以粗体标出，属于需要排查的缺陷。
2. Pandoc 不检查「未使用文献」「缺必需字段」「重复键」，这些行里的 `—` 不代表它认为没问题，只代表它不表态；对应列的其它诊断是 MoonBibGuard 的额外检查。
3. 差异不自动视为本项目的 bug：Pandoc 走 CSL 数据模型，字段要求与 BibTeX 条目类型并不一一对应。凡是需要调整的，先改 `docs/spec.md` 再改实现。

## 复现

```bash
moon build --target js
node scripts/pandoc-compare.mjs --out docs/pandoc-comparison.md
```
