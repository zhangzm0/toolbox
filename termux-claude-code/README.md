# Termux Claude Code Setup

在 Termux 上一键安装并配置 [Claude Code](https://claude.ai/code) 的脚本。

**锁定版本 `@anthropic-ai/claude-code@2.1.112`——最后一个纯 JavaScript 版本。** 后续版本已改用 Go 实现，此脚本保留了旧版工作流的安装方式。

## 功能

- 自动安装 Node.js、Git 等依赖
- 安装 `@anthropic-ai/claude-code@2.1.112` 并创建独立副本（防止被覆盖）
- 配置 `PATH` 和 `claude` 别名
- 交互式 API 配置：支持 DeepSeek API（国内推荐）、Anthropic 官方 API、自定义兼容 API
- DeepSeek 模式下自动拉取可用模型列表供选择
- 支持 `--quiet` 静默模式

## 用法

```bash
chmod +x setup.sh

# 交互式安装
./setup.sh

# 静默模式（跳过确认）
./setup.sh --quiet
```

## 说明

脚本会把 Claude Code 的可执行文件复制到 `~/.local/bin/claude-code.js`，避免被全局 npm 覆盖。同时会在 `~/.bashrc` 中添加别名和 API 环境变量。

启动前建议执行 `source ~/.bashrc` 或重新打开终端，然后直接输入 `claude` 即可运行。
