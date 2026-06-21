#!/usr/bin/env bash
# 在脚本所在目录创建 uv 离线部署所需的子目录
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

SUBDIRS=(bin cache python python-bin python-cache python-mirror tools tool-bin local-pypi conf)
for d in "${SUBDIRS[@]}"; do
  mkdir -p "$DIR/$d"
done
