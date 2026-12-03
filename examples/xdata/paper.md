# `@xdata` 字段集

两条 `@book` 都通过 `xdata = {publisher-springer}` 取得 `publisher` 与 `address`，
其中 `lamport1994` 自己写了 `publisher`，按「自身字段优先」不再取字段集的值。

正文引用 [@knuth1984] 与 [@lamport1994]。

期望结果 **0 错误 0 警告**：`publisher` 视为已提供；`publisher-springer` 因被引用
而不报「未使用」；`@xdata` 条目本身不参与「必需字段」检查。

```bash
node _build/js/debug/build/cmd/main/main.js examples/xdata/paper.md \
  --bib examples/xdata/references.bib
```
