# r2-gouzi — 钩子+方法超级并行提取

从任意 .md 文件中提取高转化一句话钩子和写钩子的方法论。

## 用法

```bash
bash extract_hooks.sh <file1.md> [file2.md] [file3.md] ...
```

## 依赖

```bash
pip install kimi-cli langchain-text-splitters
kimi login
```

## 产物

```
/tmp/r2_hooks_<timestamp>/output/
├── hooks_ranked.txt   # 一句话钩子，按转化潜力10→1排序
└── methods.txt        # 写钩子的可复用方法/公式
```

## 架构

```
用户指定.md文件 → mdsplit切块(4000字) → 每chunk × 2类型(钩子/方法) × kimi并行 → 合并排序
```

## 文件说明

| 文件 | 作用 |
|------|------|
| extract_hooks.sh | 主脚本，超级并行调度 |
| hook_prompt.txt | 钩子提取 prompt |
| method_prompt.txt | 方法提取 prompt |
| mdsplit.py | markdown 智能切块工具 |
