#!/bin/bash

# list_files.sh — 递归遍历目录，输出文件结构及文本文件内容
# 用法: ./list_files.sh [目录] [选项]

set -e

# ====== 默认配置 ======
DIR="${1:-.}"
OUTPUT="output.txt"
MAX_DEPTH=""
EXCLUDE_DIRS=(".git" "node_modules" ".cache" ".local" ".config" ".npm" ".claude")
EXCLUDE_PATTERNS=("*.zip" "*.png" "*.jpg" "*.jpeg" "*.gif" "*.ico" "*.svg"
                  "*.ttf" "*.woff" "*.woff2" "*.eot"
                  "*.mp3" "*.mp4" "*.avi" "*.mov"
                  "*.pdf" "*.doc" "*.docx" "*.xls" "*.xlsx"
                  "*.pyc" "*.class" "*.o" "*.so" "*.dll" "*.exe"
                  "*.tar" "*.gz" "*.bz2" "*.xz" "*.rar" "*.7z"
                  "*.lock" "package-lock.json" "pnpm-lock.yaml" "yarn.lock"
                  "*.min.js" "*.bundle.*")

SHOW_TREE=true
SHOW_CONTENT=true
QUIET=false

# ====== 颜色 ======
if [[ -t 1 ]]; then
    GREEN='\033[0;32m'; BLUE='\033[0;34m'; YELLOW='\033[0;33m'; CYAN='\033[0;36m'; NC='\033[0m'
else
    GREEN=''; BLUE=''; YELLOW=''; CYAN=''; NC=''
fi

# ====== 解析参数 ======
POSITIONAL=()
while [[ $# -gt 0 ]]; do
    case "$1" in
        -o|--output) OUTPUT="$2"; shift 2 ;;
        -d|--max-depth) MAX_DEPTH="$2"; shift 2 ;;
        -e|--exclude) EXCLUDE_DIRS+=("$2"); shift 2 ;;
        --no-tree) SHOW_TREE=false; shift ;;
        --no-content) SHOW_CONTENT=false; shift ;;
        -q|--quiet) QUIET=true; shift ;;
        -h|--help)
            echo "用法: $0 [目录] [选项]"
            echo "  目录              要遍历的目录 (默认: .)"
            echo "  -o, --output      输出文件名 (默认: output.txt)"
            echo "  -d, --max-depth   最大递归深度"
            echo "  -e, --exclude     额外排除的目录名"
            echo "  --no-tree         跳过目录树输出"
            echo "  --no-content      跳过文件内容输出"
            echo "  -q, --quiet       静默模式"
            exit 0 ;;
        -*)
            echo "未知选项: $1 (使用 -h 查看帮助)" >&2
            exit 1 ;;
        *) POSITIONAL+=("$1"); shift ;;
    esac
done
[[ ${#POSITIONAL[@]} -gt 0 ]] && DIR="${POSITIONAL[0]}"
DIR="${DIR%/}"  # 去掉尾部斜杠

# ====== 构建 find 排除参数 ======
FIND_EXCLUDES=()
for d in "${EXCLUDE_DIRS[@]}"; do
    FIND_EXCLUDES+=(-not -path "*/$d/*" -not -path "*/$d")
done
# 排除输出文件自身
OUTPUT_NAME=$(basename "$OUTPUT")
FIND_EXCLUDES+=(-not -name "$OUTPUT_NAME")

DEPTH_ARGS=()
[[ -n "$MAX_DEPTH" ]] && DEPTH_ARGS=(-maxdepth "$MAX_DEPTH")

# ====== 判断是否文本文件 ======
is_text_file() {
    local file="$1"
    local mime
    mime=$(file -b --mime-type "$file" 2>/dev/null) || return 1
    [[ "$mime" == text/* ]] && return 0
    [[ "$mime" == application/json ]] && return 0
    [[ "$mime" == application/xml ]] && return 0
    [[ "$mime" == application/javascript ]] && return 0
    [[ "$mime" == application/x-yaml ]] && return 0
    return 1
}

should_exclude_pattern() {
    local file="$1"
    local name
    name=$(basename "$file")
    for pat in "${EXCLUDE_PATTERNS[@]}"; do
        # shellcheck disable=SC2053
        [[ "$name" == $pat ]] && return 0
    done
    return 1
}

# ====== 清空输出 ======
> "$OUTPUT"

# ====== 收集文件列表 ======
$QUIET || echo -e "${BLUE}正在扫描: $DIR ...${NC}"
FILES=()
while IFS= read -r -d '' f; do
    FILES+=("$f")
done < <(find "$DIR" -type f "${DEPTH_ARGS[@]}" "${FIND_EXCLUDES[@]}" -print0 2>/dev/null || true)

TOTAL=${#FILES[@]}
$QUIET || echo -e "${GREEN}找到 $TOTAL 个文件${NC}"

# ====== 1. 输出目录树 ======
if $SHOW_TREE; then
    $QUIET || echo -e "${BLUE}生成目录树...${NC}"
    {
        echo "=========================================="
        echo " 目录结构"
        echo " 根目录: $(realpath "$DIR")"
        echo "=========================================="
        echo ""
    } >> "$OUTPUT"

    # 用 tree 命令（如果有），否则用 find 模拟
    if command -v tree &>/dev/null; then
        TREE_DEPTH=""
        [[ -n "$MAX_DEPTH" ]] && TREE_DEPTH="-L $MAX_DEPTH"
        # 构建 tree 排除参数
        TREE_EXCLUDES=()
        for d in "${EXCLUDE_DIRS[@]}"; do
            TREE_EXCLUDES+=(-I "$d")
        done
        tree "$DIR" ${TREE_DEPTH:+"$TREE_DEPTH"} "${TREE_EXCLUDES[@]}" --charset=C -a \
            --dirsfirst -I '.git' >> "$OUTPUT" 2>/dev/null || true
    else
        # 用 find 输出简化路径列表
        find "$DIR" "${DEPTH_ARGS[@]}" "${FIND_EXCLUDES[@]}" -print 2>/dev/null \
            | sort \
            | while IFS= read -r p; do
                rel="${p#"$DIR"}"
                [[ "$rel" == "" ]] && continue
                echo ".${rel}"
            done >> "$OUTPUT" || true
    fi
    echo "" >> "$OUTPUT"
fi

# ====== 2. 输出文件内容 ======
if $SHOW_CONTENT; then
    $QUIET || echo -e "${BLUE}输出文件内容...${NC}"

    {
        echo "=========================================="
        echo " 文件内容"
        echo "=========================================="
        echo ""
    } >> "$OUTPUT"

    COUNT=0
    SKIPPED=0
    BINARY_SKIPPED=0

    for file in "${FILES[@]}"; do
        # 跳过匹配排除模式的文件
        if should_exclude_pattern "$file"; then
            ((SKIPPED++))
            continue
        fi

        if is_text_file "$file"; then
            realpath "$file" >> "$OUTPUT"
            echo "--------" >> "$OUTPUT"
            cat "$file" >> "$OUTPUT" 2>/dev/null || echo "[读取失败]" >> "$OUTPUT"
            echo -e "\n" >> "$OUTPUT"
            ((COUNT++))
        else
            {
                realpath "$file" >> "$OUTPUT"
                echo "--------" >> "$OUTPUT"
                echo "[非文本文件，跳过内容]" >> "$OUTPUT"
                echo -e "\n" >> "$OUTPUT"
            }
            ((BINARY_SKIPPED++))
        fi
    done

    # ====== 统计信息 ======
    {
        echo "=========================================="
        echo " 统计"
        echo "=========================================="
        echo " 总文件数:    $TOTAL"
        echo " 文本已输出:  $COUNT"
        echo " 二进制跳过:  $BINARY_SKIPPED"
        echo " 模式排除:    $SKIPPED"
        echo "=========================================="
    } >> "$OUTPUT"
fi

$QUIET || echo -e "${GREEN}完成!${NC} 输出: $(realpath "$OUTPUT")"
$QUIET || echo -e "  文本: ${CYAN}$COUNT${NC}  二进制跳过: ${YELLOW}$BINARY_SKIPPED${NC}  模式排除: ${YELLOW}$SKIPPED${NC}"
