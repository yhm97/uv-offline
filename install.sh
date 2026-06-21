#!/usr/bin/env bash
# uv 离线部署安装脚本:写死 UV_HOME、创建目录、配置 bashrc
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# 1. 写死 uv.env 的 UV_HOME 为当前目录
if [[ ! -f "$DIR/uv.env" ]]; then
  echo "错误: $DIR/uv.env 不存在" >&2
  exit 1
fi
sed -i "s|^UV_HOME=.*|UV_HOME=\"$DIR\"|" "$DIR/uv.env"
echo "UV_HOME 已设为 $DIR"

# 2. 创建子目录(git 不追踪空目录,clone 后需补建)
SUBDIRS=(bin cache python python-bin python-cache python-mirror tools tool-bin local-pypi conf)
for d in "${SUBDIRS[@]}"; do
  mkdir -p "$DIR/$d"
done
echo "目录已创建"

# 3. 配置 bashrc(防重复)
LINE="[ -f \"$DIR/uv.env\" ] && . \"$DIR/uv.env\""
BASHRC="$HOME/.bashrc"
touch "$BASHRC"
if ! grep -qF "$LINE" "$BASHRC"; then
  printf '\n%s\n' "$LINE" >> "$BASHRC"
  echo "已追加到 $BASHRC"
else
  echo "$BASHRC 已配置,跳过"
fi

cat <<EOF

安装完成: $DIR

1. 往 bin/ 放 uv 二进制(github.com/astral-sh/uv releases)
2. 往 python-mirror/ 放 python-build-standalone(github.com/astral-sh/python-build-standalone releases)
3. source ~/.bashrc 或新开终端生效
4. 验证: uv --version
EOF
