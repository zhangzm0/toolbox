# File Lister

递归遍历目录，输出文件结构树和文本文件内容。

## 用法

```bash
./list_files.sh [目录] [选项]
```

## 选项

| 选项 | 说明 |
|------|------|
| `-o, --output` | 输出文件名 (默认: `output.txt`) |
| `-d, --max-depth` | 最大递归深度 |
| `-e, --exclude` | 额外排除的目录名 |
| `--no-tree` | 跳过目录树输出 |
| `--no-content` | 跳过文件内容输出 |
| `-q, --quiet` | 静默模式 |

## 示例

```bash
# 遍历当前目录
./list_files.sh

# 指定目录，限制深度，静默模式
./list_files.sh /some/dir -d 3 -q

# 只输出目录树，排除 build 目录
./list_files.sh . --no-content -e build
```

## 说明

默认排除 `.git`、`node_modules`、`.cache` 等常见目录，以及图片、音视频、压缩包等二进制文件。
