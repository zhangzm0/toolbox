#!/data/data/com.termux/files/usr/bin/bash
# =============================================================
# Claude Code Termux 智能配置脚本（进度提示 + 简化依赖）
# 副本独立、API 智能配置、避免重复安装
# 用法：./setup.sh          # 交互式
#       ./setup.sh --quiet  # 静默模式（跳过所有确认，几乎无输出）
# =============================================================

set -e

# ---------- 颜色控制 ----------
if [[ -t 1 ]]; then
    RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[0;33m'; BLUE='\033[0;34m'; NC='\033[0m'
else
    RED=''; GREEN=''; YELLOW=''; BLUE=''; NC=''
fi

# ---------- 日志函数 ----------
print_info()  { echo -e "${BLUE}ℹ${NC} $1"; }
print_ok()    { echo -e "${GREEN}✔${NC} $1"; }
print_warn()  { echo -e "${YELLOW}⚠${NC} $1"; }
print_error() { echo -e "${RED}✘${NC} $1"; }

# ---------- 静默模式检测 ----------
QUIET=false
[[ "$1" == "--quiet" ]] && QUIET=true

# 静默执行函数（仅重定向输出，但进度信息在非静默时显示）
run_silent() {
    if $QUIET; then
        "$@" >/dev/null 2>&1
    else
        "$@"
    fi
}

# ---------- 1. 环境准备 ----------
if ! $QUIET; then
    print_info "检查环境并安装必要工具..."
fi

# 更新包列表（静默）
run_silent pkg update -y

# 安装基础包（移除 jq，使用 node 解析 JSON）
run_silent pkg install -y nodejs-lts git curl unzip

NODE_VER=$(node -v | cut -d'v' -f2 | cut -d'.' -f1)
if [[ $NODE_VER -lt 18 || $NODE_VER -gt 24 ]]; then
    print_warn "Node.js 版本 $NODE_VER 可能不兼容（建议 v18~v24）"
else
    if ! $QUIET; then
        print_ok "Node.js: $(node -v)"
    fi
fi

# ---------- 2. 检测已有副本 ----------
INSTALLED=false
CLI_COPY="$HOME/.local/bin/claude-code.js"
if [[ -f "$CLI_COPY" ]]; then
    INSTALLED=true
    if ! $QUIET; then
        print_warn "检测到已有副本: $CLI_COPY"
        read -p "是否重新安装/覆盖？(y/N): " OVERWRITE
        if [[ ! "$OVERWRITE" =~ ^[Yy]$ ]]; then
            print_info "跳过安装，使用现有副本"
        else
            INSTALLED=false
        fi
    else
        INSTALLED=false   # 静默默认覆盖
    fi
fi

# ---------- 3. 安装（如果需要） ----------
if [[ "$INSTALLED" == "false" ]]; then
    if ! $QUIET; then
        print_info "安装 @anthropic-ai/claude-code@2.1.112 ..."
    fi
    run_silent npm uninstall -g @anthropic-ai/claude-code
    run_silent npm install -g --registry=https://registry.npmmirror.com @anthropic-ai/claude-code@2.1.112

    NPM_ROOT=$(npm root -g)
    CLI_SRC="$NPM_ROOT/@anthropic-ai/claude-code/cli.js"
    if [[ ! -f "$CLI_SRC" ]]; then
        print_error "找不到 cli.js，安装失败"
        exit 1
    fi

    mkdir -p ~/.local/bin
    cp "$CLI_SRC" "$CLI_COPY"
    chmod +x "$CLI_COPY"
    if ! $QUIET; then
        print_ok "副本已创建: $CLI_COPY"
    fi
fi

# ---------- 4. PATH 和别名 ----------
if [[ ":$PATH:" != *":$HOME/.local/bin:"* ]]; then
    echo 'export PATH="$HOME/.local/bin:$PATH"' >> ~/.bashrc
    export PATH="$HOME/.local/bin:$PATH"
fi

# 添加别名（避免被官方覆盖）
ALIAS_CMD='alias claude="node $HOME/.local/bin/claude-code.js"'
if ! grep -q "$ALIAS_CMD" ~/.bashrc; then
    echo "$ALIAS_CMD" >> ~/.bashrc
    if ! $QUIET; then
        print_ok "别名已添加到 ~/.bashrc"
    fi
else
    if ! $QUIET; then
        print_info "别名已存在，跳过添加"
    fi
fi
source ~/.bashrc 2>/dev/null || true

# ---------- 5. API 配置 ----------
HAS_API=false
if grep -q "export ANTHROPIC_" ~/.bashrc 2>/dev/null; then
    HAS_API=true
fi

if $QUIET; then
    if $HAS_API; then
        if ! $QUIET; then
            print_info "检测到已有 API 配置，跳过配置步骤"
        fi
        source ~/.bashrc
        exit 0
    else
        print_error "静默模式下未检测到 API 配置，请手动设置环境变量"
        exit 1
    fi
fi

echo ""
print_info "========== API 配置 =========="
if $HAS_API; then
    print_warn "检测到已有 API 配置，是否重新配置？(y/N): "
    read -p "" RECONF
    if [[ ! "$RECONF" =~ ^[Yy]$ ]]; then
        source ~/.bashrc
        print_ok "保留原有配置"
        print_ok "✅ 安装完成！"
        print_info "可使用 'claude' 启动（需先执行 'source ~/.bashrc' 或新开终端）"
        exit 0
    fi
    sed -i '/export ANTHROPIC_/d' ~/.bashrc
fi

echo "  1) DeepSeek API（国内推荐，自动获取模型列表）"
echo "  2) Anthropic 官方 API"
echo "  3) 自定义兼容 API"
read -p "请选择 (1/2/3): " API_CHOICE

case "$API_CHOICE" in
    1)
        read -p "请输入 DeepSeek API Key (sk-...): " DS_KEY
        [[ -z "$DS_KEY" ]] && { print_warn "未输入密钥，跳过"; exit 0; }
        echo "export ANTHROPIC_BASE_URL=\"https://api.deepseek.com/anthropic\"" >> ~/.bashrc
        echo "export ANTHROPIC_AUTH_TOKEN=\"$DS_KEY\"" >> ~/.bashrc
        
        print_info "正在获取模型列表..."
        MODELS_JSON=$(curl -s -X GET "https://api.deepseek.com/models" \
            -H "Authorization: Bearer $DS_KEY" 2>/dev/null || echo '{"data":[]}')
        # 使用 Node.js 解析 JSON（无需 jq）
        MODELS=()
        if [[ -n "$MODELS_JSON" ]]; then
            # 将 JSON 通过管道传给 node 脚本解析
            while IFS= read -r line; do
                MODELS+=("$line")
            done < <(echo "$MODELS_JSON" | node -e "
const data = JSON.parse(require('fs').readFileSync(0, 'utf8'));
if (data.data) {
    data.data.forEach(m => console.log(m.id));
}
" 2>/dev/null)
        fi

        if [[ ${#MODELS[@]} -eq 0 ]]; then
            print_warn "获取模型列表失败，请手动输入模型名（如 deepseek-chat）"
            read -p "模型名: " MODEL_NAME
        else
            echo "可用模型："
            for i in "${!MODELS[@]}"; do
                echo "  $((i+1))) ${MODELS[$i]}"
            done
            read -p "请选择序号（或输入自定义模型名）: " MODEL_SEL
            if [[ "$MODEL_SEL" =~ ^[0-9]+$ ]] && [ "$MODEL_SEL" -ge 1 ] && [ "$MODEL_SEL" -le "${#MODELS[@]}" ]; then
                MODEL_NAME="${MODELS[$((MODEL_SEL-1))]}"
            else
                MODEL_NAME="$MODEL_SEL"
            fi
        fi
        echo "export ANTHROPIC_MODEL=\"$MODEL_NAME\"" >> ~/.bashrc
        export ANTHROPIC_MODEL="$MODEL_NAME"
        print_ok "DeepSeek 配置完成 → 模型: $MODEL_NAME"
        ;;
    2)
        read -p "请输入 Anthropic API Key (sk-ant-...): " ANTH_KEY
        [[ -z "$ANTH_KEY" ]] && { print_warn "未输入密钥，跳过"; exit 0; }
        echo "export ANTHROPIC_API_KEY=\"$ANTH_KEY\"" >> ~/.bashrc
        print_ok "Anthropic 官方 API 配置完成"
        ;;
    3)
        read -p "Base URL: " CUSTOM_URL
        read -p "API Key: " CUSTOM_KEY
        read -p "模型名: " CUSTOM_MODEL
        [[ -z "$CUSTOM_URL" || -z "$CUSTOM_KEY" || -z "$CUSTOM_MODEL" ]] && { print_warn "信息不完整"; exit 0; }
        echo "export ANTHROPIC_BASE_URL=\"$CUSTOM_URL\"" >> ~/.bashrc
        echo "export ANTHROPIC_AUTH_TOKEN=\"$CUSTOM_KEY\"" >> ~/.bashrc
        echo "export ANTHROPIC_MODEL=\"$CUSTOM_MODEL\"" >> ~/.bashrc
        print_ok "自定义 API 配置完成"
        ;;
    *)
        print_warn "无效选择，跳过"
        ;;
esac

source ~/.bashrc

# ---------- 6. 验证 ----------
if node "$CLI_COPY" --help &>/dev/null; then
    print_ok "✅ 安装成功！"
    echo ""
    print_info "使用方法："
    echo "  1. 重新打开终端或执行 'source ~/.bashrc'"
    echo "  2. 直接输入 'claude' 启动（别名）"
    echo "  3. 或运行 'node ~/.local/bin/claude-code.js'"
    echo ""
    print_info "💡 节省 token 建议：启动前设置"
    echo "   export ANTHROPIC_MAX_TOKENS=2048   # 限制单次回复长度"
else
    print_error "测试启动失败，请手动运行 'node ~/.local/bin/claude-code.js' 查看错误"
fi