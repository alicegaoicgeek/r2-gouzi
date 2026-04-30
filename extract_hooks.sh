#!/bin/bash
# 钩子+方法 超级并行提取
# 用法: bash extract_hooks.sh <file1.md> [file2.md] [file3.md] ...
# 依赖: kimi-cli, python3, langchain-text-splitters

if [ $# -eq 0 ]; then
  echo "用法: bash extract_hooks.sh <file1.md> [file2.md] ..."
  echo "示例: bash extract_hooks.sh ~/docs/话术手册.md ~/docs/开头框架.md"
  exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
WORKDIR="/tmp/r2_hooks_$(date +%s)"
mkdir -p "$WORKDIR"

HOOK_PROMPT="$SCRIPT_DIR/hook_prompt.txt"
METHOD_PROMPT="$SCRIPT_DIR/method_prompt.txt"
MDSPLIT="$SCRIPT_DIR/mdsplit.py"

# 检查依赖
if [ ! -f "$HOOK_PROMPT" ]; then
  echo "错误: hook_prompt.txt 不存在: $HOOK_PROMPT"
  exit 1
fi
if [ ! -f "$METHOD_PROMPT" ]; then
  echo "错误: method_prompt.txt 不存在: $METHOD_PROMPT"
  exit 1
fi
if [ ! -f "$MDSPLIT" ]; then
  echo "错误: mdsplit.py 不存在: $MDSPLIT"
  exit 1
fi
if ! command -v kimi &>/dev/null; then
  echo "错误: kimi CLI 未安装。运行: pip install kimi-cli"
  exit 1
fi
if ! python3 -c "import langchain_text_splitters" &>/dev/null; then
  echo "安装依赖: langchain-text-splitters ..."
  pip3 install langchain-text-splitters -q
fi

# 收集输入文件
SOURCES=("$@")
for src in "${SOURCES[@]}"; do
  if [ ! -f "$src" ]; then
    echo "错误: 文件不存在: $src"
    exit 1
  fi
done

echo "=== 钩子+方法 超级并行提取 ==="
echo "工作目录: $WORKDIR"
echo "输入文件: ${#SOURCES[@]} 个"
for src in "${SOURCES[@]}"; do
  echo "  - $(basename "$src")"
done
echo ""

# ========== Step 1: 切块 ==========
echo "[Step 1] 切块..."
TOTAL_CHUNKS=0
for src in "${SOURCES[@]}"; do
  BASENAME=$(basename "$src" .md)
  CHUNK_DIR="$WORKDIR/chunks_$BASENAME"
  mkdir -p "$CHUNK_DIR"
  python3 "$MDSPLIT" "$src" -o "$CHUNK_DIR" --max-size 4000 --naming chunk 2>/dev/null

  i=1
  for chunk in "$CHUNK_DIR"/*.md; do
    [ -f "$chunk" ] && mv "$chunk" "$CHUNK_DIR/c$i.md"
    i=$((i + 1))
  done
  COUNT=$((i - 1))
  TOTAL_CHUNKS=$((TOTAL_CHUNKS + COUNT))
  echo "  $BASENAME: $COUNT 块"
done
TOTAL_TASKS=$((TOTAL_CHUNKS * 2))
echo "总计: $TOTAL_CHUNKS 块 × 2类型 = $TOTAL_TASKS 任务"
echo ""

# ========== Step 2: 全并行发射 ==========
echo "[Step 2] 全并行发射..."
mkdir -p "$WORKDIR/out_hook" "$WORKDIR/out_method"
PIDS=()

for src in "${SOURCES[@]}"; do
  BASENAME=$(basename "$src" .md)
  CHUNK_DIR="$WORKDIR/chunks_$BASENAME"

  for chunk in "$CHUNK_DIR"/c*.md; do
    [ -f "$chunk" ] || continue
    CNAME=$(basename "$chunk" .md)

    # 钩子提取
    (cat "$HOOK_PROMPT" "$chunk" | kimi --quiet --print > "$WORKDIR/out_hook/${BASENAME}_${CNAME}.txt" 2>&1) || true &
    PIDS+=($!)

    # 方法提取
    (cat "$METHOD_PROMPT" "$chunk" | kimi --quiet --print > "$WORKDIR/out_method/${BASENAME}_${CNAME}.txt" 2>&1) || true &
    PIDS+=($!)
  done
done

echo "已发射 ${#PIDS[@]} 个并行任务"
echo "等待完成..."
wait "${PIDS[@]}" 2>/dev/null
echo "全部完成！"
echo ""

# ========== Step 3: 合并 ==========
echo "[Step 3] 合并结果..."
mkdir -p "$WORKDIR/output"

# 钩子：合并 + 过滤空行和"无" + 按转化潜力降序
cat "$WORKDIR"/out_hook/*.txt 2>/dev/null | grep -v "^无$" | grep -v "^$" | grep "|" | sort -t'|' -k4 -rn > "$WORKDIR/output/hooks_ranked.txt"

# 方法：直接合并
cat "$WORKDIR"/out_method/*.txt 2>/dev/null | grep -v "^无$" | grep -v "^$" > "$WORKDIR/output/methods.txt"

# ========== 汇总 ==========
HOOK_COUNT=$(wc -l < "$WORKDIR/output/hooks_ranked.txt" 2>/dev/null | tr -d ' ')
METHOD_SECTIONS=$(grep -c "^### " "$WORKDIR/output/methods.txt" 2>/dev/null || echo 0)

echo ""
echo "=========================================="
echo "完成"
echo "   钩子: $HOOK_COUNT 条 (按转化潜力排序)"
echo "   方法: $METHOD_SECTIONS 个框架"
echo ""
echo "   产物路径:"
echo "   $WORKDIR/output/hooks_ranked.txt"
echo "   $WORKDIR/output/methods.txt"
echo ""
echo "   Top 5 钩子:"
head -5 "$WORKDIR/output/hooks_ranked.txt" 2>/dev/null
echo "=========================================="
