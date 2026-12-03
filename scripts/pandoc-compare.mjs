#!/usr/bin/env node
// Runtime cross-check against Pandoc + citeproc.
//
// Why this exists: `docs/compatibility.md` argued from Pandoc's manual. That is
// not evidence. This script takes the same inputs through both tools and
// compares the one thing both must agree on — *which citation keys fail to
// resolve*. Differences are reported, never silently ignored.
//
// Usage:
//   node scripts/pandoc-compare.mjs [--out docs/pandoc-comparison.md]
// Requires: pandoc on PATH (or PANDOC env var), and a built CLI
// (`moon build --target js`). Exits 2 if pandoc is missing — that is a real
// limitation, and the caller should say so instead of pretending.

import { execFileSync, spawnSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const cli = path.join(root, "_build", "js", "debug", "build", "cmd", "main", "main.js");

const args = process.argv.slice(2);
let outFile = path.join(root, "docs", "pandoc-comparison.md");
for (let i = 0; i < args.length; i++) {
  if (args[i] === "--out" && i + 1 < args.length) outFile = path.resolve(args[i + 1]);
}

const pandoc = process.env.PANDOC || "pandoc";
const versionRun = spawnSync(pandoc, ["--version"], { encoding: "utf8" });
if (versionRun.status !== 0) {
  console.error("找不到 pandoc：请安装后重试（https://pandoc.org/installing.html），或用 PANDOC 指定路径。");
  process.exit(2);
}
const pandocVersion = versionRun.stdout.split("\n")[0].trim();
if (!fs.existsSync(cli)) {
  console.error(`找不到 CLI：${cli}\n先运行 moon build --target js`);
  process.exit(2);
}

// Each case is one input pair. The comparison target is the set of keys that
// fail to resolve, because that is a fact both tools state explicitly.
const cases = [
  {
    name: "全部键都存在",
    md: "Text [@vaswani2017] and [@he2016].",
    bib: `@article{vaswani2017, author = {Vaswani, Ashish}, title = {Attention Is All You Need}, year = {2017}, journal = {NeurIPS}}
@article{he2016, author = {He, Kaiming}, title = {Deep Residual Learning}, year = {2016}, journal = {CVPR}}`,
  },
  {
    name: "单个拼写错误（vaswani2107）",
    md: "Text [@vaswani2107] and [@vaswani2017].",
    bib: `@article{vaswani2017, author = {Vaswani, Ashish}, title = {Attention}, year = {2017}, journal = {NeurIPS}}`,
  },
  {
    name: "三个未定义键",
    md: "See [@a2020], [@b2021] and [@c2022].",
    bib: `@article{real2020, author = {R, A}, title = {T}, year = {2020}, journal = {J}}`,
  },
  {
    name: "重复引用键（定义两次）",
    md: "Only [@dup2020].",
    bib: `@article{dup2020, author = {A, A}, title = {First}, year = {2020}, journal = {J}}
@article{dup2020, author = {B, B}, title = {Second}, year = {2020}, journal = {K}}`,
    note: "Pandoc 不报错，取其中一条；MoonBibGuard 额外报 MBG002（重复键），属于更严格的一侧。",
  },
  {
    name: "crossref 继承（子条目无 booktitle）",
    md: "Paper [@lee2024].",
    bib: `@proceedings{conf2024, title = {Proc. of ICML}, year = {2024}, publisher = {PMLR}}
@inproceedings{lee2024, author = {Lee, K.}, title = {Sparse Attention}, crossref = {conf2024}}`,
    note: "两边都不应报未定义；MoonBibGuard 另外保证 booktitle 继承后不误报缺字段。",
  },
  {
    name: "中文标题 + 带符号的键",
    md: "见 [@zhang:2023-a] 与 [@missing:2023-b]。",
    bib: `@article{zhang:2023-a, author = {张三}, title = {中文标题}, year = {2023}, journal = {学报}}`,
  },
  {
    name: "引用带前后缀（see / p. 3）",
    md: "Prefix [see @vaswani2017, p. 3] and suffix [@he2016, ch. 2].",
    bib: `@article{vaswani2017, author = {Vaswani, A}, title = {Attention}, year = {2017}, journal = {J}}
@article{he2016, author = {He, K}, title = {Residual}, year = {2016}, journal = {K}}`,
  },
  {
    name: "分号多引用（一个缺失）",
    md: "Both [@vaswani2017; @nowhere2020].",
    bib: `@article{vaswani2017, author = {Vaswani, A}, title = {Attention}, year = {2017}, journal = {J}}`,
  },
];

const tmp = fs.mkdtempSync(path.join(os.tmpdir(), "mbg-pandoc-"));

function ourUndefined(mdPath, bibPath) {
  const run = spawnSync(process.execPath, [cli, mdPath, "--bib", bibPath, "--json"], { encoding: "utf8" });
  const stdout = run.stdout || "";
  const start = stdout.indexOf("{");
  if (start < 0) throw new Error(`CLI 没有输出 JSON：${stdout}\n${run.stderr}`);
  const report = JSON.parse(stdout.slice(start));
  const keys = [];
  for (const d of report.diagnostics || []) {
    if (d.code !== "MBG001") continue;
    // Keys may themselves contain ':', so anchor on the fixed tail instead of
    // the first colon.
    const m = /^未定义引用 (.+?)：文献库中不存在该引用键$/u.exec(d.message || "");
    if (m) keys.push(m[1]);
  }
  return { keys, report };
}

function pandocUndefined(mdPath, bibPath) {
  const run = spawnSync(pandoc, [mdPath, "--citeproc", "-t", "plain", `--bibliography=${bibPath}`], {
    encoding: "utf8",
  });
  const stderr = run.stderr || "";
  const keys = [];
  const re = /citation\s+(\S+)\s+not found/g;
  let m;
  while ((m = re.exec(stderr)) !== null) keys.push(m[1]);
  return { keys, stderr, stdout: run.stdout || "" };
}

const rows = [];
let same = 0;
for (const c of cases) {
  const mdPath = path.join(tmp, `${rows.length}-doc.md`);
  const bibPath = path.join(tmp, `${rows.length}-ref.bib`);
  fs.writeFileSync(mdPath, c.md, "utf8");
  fs.writeFileSync(bibPath, c.bib, "utf8");
  const ours = ourUndefined(mdPath, bibPath);
  const theirs = pandocUndefined(mdPath, bibPath);
  const a = [...new Set(ours.keys)].sort();
  const b = [...new Set(theirs.keys)].sort();
  const match = JSON.stringify(a) === JSON.stringify(b);
  if (match) same++;
  const extra = (ours.report.diagnostics || [])
    .filter((d) => d.code !== "MBG001")
    .map((d) => d.code);
  rows.push({ name: c.name, ours: a, pandoc: b, match, extra: [...new Set(extra)], note: c.note || "" });
}

const fmt = (list) => (list.length ? list.map((k) => `\`${k}\``).join(", ") : "—");

const lines = [];
lines.push("# 与 Pandoc 的运行时对照");
lines.push("");
lines.push(
  "这份报告由 `scripts/pandoc-compare.mjs` 生成，不是手工整理的语义表。对照口径只有一个：",
  "**同一组输入下，哪些引用键无法解析**。这是两个工具都必须明确表态的事实，因此可以直接比对。",
);
lines.push("");
lines.push(`- Pandoc：\`${pandocVersion}\``);
lines.push(`- 运行日期：${new Date().toISOString().slice(0, 10)}`);
lines.push(`- 用例数：${rows.length}，未定义键集合完全一致：**${same}/${rows.length}**`);
lines.push("");
lines.push("| 用例 | MoonBibGuard 未定义 | Pandoc 未找到 | 一致 | MoonBibGuard 其它诊断 | 备注 |");
lines.push("| --- | --- | --- | --- | --- | --- |");
for (const r of rows) {
  lines.push(
    `| ${r.name} | ${fmt(r.ours)} | ${fmt(r.pandoc)} | ${r.match ? "是" : "**否**"} | ${
      r.extra.length ? r.extra.join(", ") : "—"
    } | ${r.note || ""} |`,
  );
}
lines.push("");
lines.push("## 怎么读这张表");
lines.push("");
lines.push(
  "1. **未定义键一致**说明两套解析器对「键是否存在」的判断没有分歧；不一致的行会以粗体标出，属于需要排查的缺陷。",
);
lines.push(
  "2. Pandoc 不检查「未使用文献」「缺必需字段」「重复键」，这些行里的 `—` 不代表它认为没问题，只代表它不表态；对应列的其它诊断是 MoonBibGuard 的额外检查。",
);
lines.push(
  "3. 差异不自动视为本项目的 bug：Pandoc 走 CSL 数据模型，字段要求与 BibTeX 条目类型并不一一对应。凡是需要调整的，先改 `docs/spec.md` 再改实现。",
);
lines.push("");
lines.push("## 复现");
lines.push("");
lines.push("```bash");
lines.push("moon build --target js");
lines.push("node scripts/pandoc-compare.mjs --out docs/pandoc-comparison.md");
lines.push("```");
lines.push("");

fs.writeFileSync(outFile, lines.join("\n"), "utf8");
console.log(`对照完成：${same}/${rows.length} 组一致 → ${path.relative(root, outFile)}`);
for (const r of rows) {
  if (!r.match) {
    console.error(`  不一致：${r.name}\n    我们：${fmt(r.ours)}\n    pandoc：${fmt(r.pandoc)}`);
  }
}
process.exit(same === rows.length ? 0 : 1);
