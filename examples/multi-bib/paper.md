# 多个文献库合并检查

论文集信息放在 `library.bib`，论文条目放在 `papers.bib`，两条 `@inproceedings`
的 `crossref` 指向另一个文件里的 `@proceedings`。

正文引用 [@lee2024] 与 [@okafor2024]。

合并检查的期望结果是 **0 错误 0 警告**：跨文件建索引后，`booktitle` 能从
`library.bib` 的 `icml2024` 继承；`icml2024` 因被依赖而不报「未使用」。

```bash
node _build/js/debug/build/cmd/main/main.js examples/multi-bib/paper.md \
  --bib examples/multi-bib/library.bib --bib examples/multi-bib/papers.bib
```
