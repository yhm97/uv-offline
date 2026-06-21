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
# uvx = uv tool run 的别名(官方 Release 中为独立文件),存在则部署,缺席则跳过
if [[ -f "$FROM/uvx" ]]; then
  install -m 0755 "$FROM/uvx" "$PREFIX/bin/uvx"
fi

# 复制离线源(目录缺失则跳过,不报错;用 if 守卫避免 set -e 下退出码 1)
if [[ -d "$FROM/python-mirror" ]]; then cp -r "$FROM/python-mirror/." "$PREFIX/python-mirror/"; fi
if [[ -d "$FROM/local-pypi"    ]]; then cp -r "$FROM/local-pypi/."    "$PREFIX/local-pypi/"; fi

# 生成 uv.env(quoted heredoc 保持 $UV_HOME 等 source 时展开,仅占位符替换为绝对 prefix)
# 重跑时备份旧 uv.env 为 uv.env.bak,提示用户合并定制
# (uv.env 需按 --prefix 重生成 UV_HOME 默认值,不能像 .netrc 跳过)
if [[ -f "$PREFIX/uv.env" ]]; then
  cp "$PREFIX/uv.env" "$PREFIX/uv.env.bak"
  echo "已备份旧 uv.env 为 uv.env.bak,请合并你的定制到新 uv.env"
fi
cat > "$PREFIX/uv.env" <<'UVENV'
# ~/uv/uv.env — uv 离线统一目录激活文件
# 要求:uv >= 0.11.16(用到 UV_NO_SYSTEM_CONFIG / UV_ASTRAL_MIRROR_URL)
# 用法:
#   ~/.bashrc 末尾追加:  [ -f "$HOME/uv/uv.env" ] && . "$HOME/uv/uv.env"
#   crontab 每条命令:    * * * * * . /abs/path/uv.env && uv run ...
#
# install.sh 已把下方 UV_HOME 默认值替换为实际 --prefix 的绝对路径。

# ── 基础路径(单点定义,整体迁移只改此处)──────────────────────
UV_HOME="${UV_HOME:-__UV_HOME_DEFAULT__}"
export UV_HOME

# ── PATH 注入(幂等,重复 source 不膨胀)──────────────────────
case ":$PATH:" in *":$UV_HOME/bin:"*) ;; *) PATH="$UV_HOME/bin:$PATH";; esac
case ":$PATH:" in *":$UV_HOME/tool-bin:"*) ;; *) PATH="$UV_HOME/tool-bin:$PATH";; esac
export PATH

# ── 缓存与数据目录(全部收纳于 $UV_HOME)──────────────────────
export UV_CACHE_DIR="$UV_HOME/cache"
export UV_TOOL_DIR="$UV_HOME/tools"
export UV_TOOL_BIN_DIR="$UV_HOME/tool-bin"
export UV_PYTHON_INSTALL_DIR="$UV_HOME/python"
export UV_PYTHON_CACHE_DIR="$UV_HOME/python-cache"
export UV_CONFIG_FILE="$UV_HOME/conf/uv.toml"

# ── 可选:python3.x 命令符号链接(三行成组,一同取消注释即生效)──
# export UV_PYTHON_BIN_DIR="$UV_HOME/python-bin"
# export UV_PYTHON_INSTALL_BIN=true
# case ":$PATH:" in *":$UV_HOME/python-bin:"*) ;; *) PATH="$UV_HOME/python-bin:$PATH";; esac && export PATH

# ── Python 偏好:只用托管 Python,不碰系统 Python ─────────────
export UV_PYTHON_PREFERENCE="only-managed"
export UV_PYTHON_DOWNLOADS="manual"      # 禁止自动下载,显式 uv python install

# ── 离线源:本地 file:// Python 构建镜像 ──────────────────────
export UV_PYTHON_INSTALL_MIRROR="file://$UV_HOME/python-mirror"
# 本地 PyPI(find-links flat 目录,多架构 wheel 可混放)
export UV_FIND_LINKS="$UV_HOME/local-pypi"
# 纯离线模式:禁止任何网络访问
# 注意:启用下方任一内部镜像 URL 时,必须注释掉此行
export UV_OFFLINE=true

# ── 镜像/内部源覆盖(预留,默认注释)──────────────────────────
# 取消注释并填写内部镜像后,务必同时注释掉上面的 UV_OFFLINE
# export UV_DEFAULT_INDEX="https://internal-mirror/pypi/simple"
# export UV_ASTRAL_MIRROR_URL="https://internal-mirror/astral"
# export UV_INSTALLER_GITHUB_BASE_URL="https://internal-mirror/github"

# ── 凭据:.netrc(内部镜像认证)──────────────────────────────
export NETRC="$UV_HOME/conf/.netrc"

# ── 隔离:不读系统级配置,不让 uv 自改 PATH ──────────────────
export UV_NO_SYSTEM_CONFIG=true
export UV_NO_MODIFY_PATH=true
UVENV

# 占位符替换为绝对 prefix(用 | 作分隔,prefix 路径假定不含 |)
sed -i "s|__UV_HOME_DEFAULT__|$PREFIX|g" "$PREFIX/uv.env"
chmod 0644 "$PREFIX/uv.env"

# 生成 uv.toml(最小模板)
cat > "$PREFIX/conf/uv.toml" <<'UVTOML'
# uv 配置文件 — 离线部署默认无需配置,环境变量已在 uv.env 中设置
# 如需项目级覆盖,在此追加顶层键,例如:
#   link-mode = "copy"
#   compile-bytecode = true
UVTOML

# 生成 .netrc(已存在则跳过,不覆盖用户凭据)
if [[ -f "$PREFIX/conf/.netrc" ]]; then
  echo "保留现有 .netrc(未覆盖)"
else
  cat > "$PREFIX/conf/.netrc" <<'NETRC'
# 内部镜像凭据模板 — 填入后取消注释(本行可删)
# machine internal-mirror.example.com
#   login <user>
#   password <token>
NETRC
  chmod 600 "$PREFIX/conf/.netrc"
fi

# ── 用法提示 ──────────────────────────────────────────────
cat <<EOF

安装完成: $PREFIX

1. ~/.bashrc 末尾追加一行:
   [ -f "$PREFIX/uv.env" ] && . "$PREFIX/uv.env"

2. crontab 用法(绝对路径,不依赖 bashrc):
   0 3 * * * . $PREFIX/uv.env && uv run /opt/app/job.py

3. 安装托管 Python(从本地镜像,不联网):
   . $PREFIX/uv.env && uv python install 3.12

4. 验证离线装包:
   . $PREFIX/uv.env && uv pip install --offline -r reqs.txt
EOF

# ── uv 版本自检(≥ 0.11.16)──────────────────────────────
MIN="0.11.16"
VER="$("$PREFIX/bin/uv" --version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -1)"
if [[ -n "$VER" ]]; then
  if printf '%s\n%s\n' "$MIN" "$VER" | sort -VC; then
    echo "版本校验通过: uv $VER >= $MIN"
  else
    echo "警告: uv $VER < $MIN,UV_NO_SYSTEM_CONFIG / UV_ASTRAL_MIRROR_URL 将失效,隔离性破坏" >&2
  fi
else
  echo "警告: 无法解析 uv 版本,跳过版本校验" >&2
fi

# 列出镜像可用 Python 版本(便利输出,失败不阻塞)
"$PREFIX/bin/uv" python list 2>/dev/null || true
