#!/usr/bin/env bash
# uv 离线统一目录安装脚本(自包含,内嵌 uv.env/uv.toml/.netrc 模板)
set -euo pipefail

PREFIX="$HOME/uv"
FROM="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

usage() {
  cat <<EOF
用法: $0 [--prefix <dir>] [--from <pkg-dir>]
  --prefix  安装目标目录,默认 \$HOME/uv
  --from    迁移包目录(含 uv/python-mirror/local-pypi),默认脚本所在目录
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --prefix) PREFIX="$2"; shift 2;;
    --from)   FROM="$2"; shift 2;;
    -h|--help) usage; exit 0;;
    *) echo "未知参数: $1" >&2; usage; exit 1;;
  esac
done

# 绝对化 --prefix:展开 ~,非绝对路径则前缀 $PWD
PREFIX="${PREFIX/#\~/$HOME}"
case "$PREFIX" in
  /*) ;;
  *)  PREFIX="$PWD/$PREFIX";;
esac

mkdir -p "$PREFIX"
SUBDIRS=(bin cache python python-bin python-cache python-mirror tools tool-bin local-pypi conf)
for d in "${SUBDIRS[@]}"; do
  mkdir -p "$PREFIX/$d"
done

if [[ ! -f "$FROM/uv" ]]; then
  echo "错误: $FROM/uv 不存在" >&2
  exit 1
fi
install -m 0755 "$FROM/uv" "$PREFIX/bin/uv"

# 复制离线源(目录缺失则跳过,不报错;用 if 守卫避免 set -e 下退出码 1)
if [[ -d "$FROM/python-mirror" ]]; then cp -r "$FROM/python-mirror/." "$PREFIX/python-mirror/"; fi
if [[ -d "$FROM/local-pypi"    ]]; then cp -r "$FROM/local-pypi/."    "$PREFIX/local-pypi/"; fi
