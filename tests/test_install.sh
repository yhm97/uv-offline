#!/usr/bin/env bash
# shellcheck shell=bash disable=SC2015,SC2016
# SC2015: assert helper 用 A && B || C 模式(B 总返回 0,C 不会在 A true 时误执行)
# SC2016: assert_contains 搜索串故意用单引号(搜索字面量 $UV_HOME 等,不展开)
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT="$(cd "$HERE/.." && pwd)"
PASS=0; FAIL=0

assert_exists()  { [[ -e "$1" ]] && { echo "PASS: exists $1"; PASS=$((PASS+1)); } || { echo "FAIL: exists $1"; FAIL=$((FAIL+1)); }; }
assert_not_exists() { [[ -e "$1" ]] && { echo "FAIL: not_exists $1"; FAIL=$((FAIL+1)); } || { echo "PASS: not_exists $1"; PASS=$((PASS+1)); }; }
assert_eq()      { [[ "$1" == "$2" ]] && { echo "PASS: eq [$1]"; PASS=$((PASS+1)); } || { echo "FAIL: eq [$1] != [$2]"; FAIL=$((FAIL+1)); }; }
assert_contains(){ grep -qF "$2" "$1" && { echo "PASS: contains [$2] in $1"; PASS=$((PASS+1)); } || { echo "FAIL: contains [$2] in $1"; FAIL=$((FAIL+1)); }; }
assert_not_contains(){ grep -qF "$2" "$1" && { echo "FAIL: not_contains [$2] in $1"; FAIL=$((FAIL+1)); } || { echo "PASS: not_contains [$2] in $1"; PASS=$((PASS+1)); }; }
assert_executable(){ [[ -x "$1" ]] && { echo "PASS: exec $1"; PASS=$((PASS+1)); } || { echo "FAIL: exec $1"; FAIL=$((FAIL+1)); }; }
assert_perm()    { [[ "$(stat -c %a "$1")" == "$2" ]] && { echo "PASS: perm $1 $2"; PASS=$((PASS+1)); } || { echo "FAIL: perm $1=$(stat -c %a "$1") != $2"; FAIL=$((FAIL+1)); }; }

# 构造一份最小迁移包 fixture 到 $1/pkg
setup_fixture() {
  local tmp="$1"
  mkdir -p "$tmp/pkg/python-mirror" "$tmp/pkg/local-pypi"
  cat > "$tmp/pkg/uv" <<'UV'
#!/usr/bin/env bash
echo "uv 0.11.16"
UV
  chmod +x "$tmp/pkg/uv"
  echo "fake-wheel" > "$tmp/pkg/local-pypi/foo-1.0-py3-none-any.whl"
  echo "fake-pybs"  > "$tmp/pkg/python-mirror/cpython-3.12.4-x86_64-unknown-linux-gnu-install_only.tar.gz"
  cp "$PROJECT/install.sh" "$tmp/pkg/install.sh"
  chmod +x "$tmp/pkg/install.sh"
}

# 构造一份旧版 uv fixture(版本 < 0.11.16),用于版本校验测试
setup_fixture_old_uv() {
  local tmp="$1"
  mkdir -p "$tmp/pkg/python-mirror" "$tmp/pkg/local-pypi"
  cat > "$tmp/pkg/uv" <<'UV'
#!/usr/bin/env bash
echo "uv 0.10.0"
UV
  chmod +x "$tmp/pkg/uv"
  cp "$PROJECT/install.sh" "$tmp/pkg/install.sh"
  chmod +x "$tmp/pkg/install.sh"
}

test_smoke() {
  local tmp; tmp="$(mktemp -d)"
  setup_fixture "$tmp"
  "$tmp/pkg/install.sh" --prefix "$tmp/uv" --from "$tmp/pkg" >"$tmp/out.log" 2>&1
  assert_exists "$tmp/uv"
  rm -rf "$tmp"
}

test_subdirs() {
  local tmp; tmp="$(mktemp -d)"
  setup_fixture "$tmp"
  "$tmp/pkg/install.sh" --prefix "$tmp/uv" --from "$tmp/pkg" >/dev/null 2>&1
  local d
  for d in bin cache python python-bin python-cache python-mirror tools tool-bin local-pypi conf; do
    assert_exists "$tmp/uv/$d"
  done
  rm -rf "$tmp"
}

test_uv_deployed() {
  local tmp; tmp="$(mktemp -d)"
  setup_fixture "$tmp"
  "$tmp/pkg/install.sh" --prefix "$tmp/uv" --from "$tmp/pkg" >/dev/null 2>&1
  assert_exists "$tmp/uv/bin/uv"
  assert_executable "$tmp/uv/bin/uv"
  assert_eq "$(cat "$tmp/uv/bin/uv")" "$(cat "$tmp/pkg/uv")"
  rm -rf "$tmp"
}

test_mirrors_copied() {
  local tmp; tmp="$(mktemp -d)"
  setup_fixture "$tmp"
  "$tmp/pkg/install.sh" --prefix "$tmp/uv" --from "$tmp/pkg" >/dev/null 2>&1
  assert_exists "$tmp/uv/python-mirror/cpython-3.12.4-x86_64-unknown-linux-gnu-install_only.tar.gz"
  assert_exists "$tmp/uv/local-pypi/foo-1.0-py3-none-any.whl"
  rm -rf "$tmp"
}

test_mirrors_skipped_when_absent() {
  local tmp; tmp="$(mktemp -d)"
  # 最小 fixture:只有 uv 和 install.sh,无 python-mirror/local-pypi
  mkdir -p "$tmp/pkg"
  cat > "$tmp/pkg/uv" <<'UV'
#!/usr/bin/env bash
echo "uv 0.11.16"
UV
  chmod +x "$tmp/pkg/uv"
  cp "$PROJECT/install.sh" "$tmp/pkg/install.sh"
  chmod +x "$tmp/pkg/install.sh"
  "$tmp/pkg/install.sh" --prefix "$tmp/uv" --from "$tmp/pkg" >"$tmp/out.log" 2>&1
  assert_eq "$?" "0"
  assert_exists "$tmp/uv/python-mirror"
  assert_exists "$tmp/uv/local-pypi"
  # 目录为空(ls -A 无输出)
  [[ -z "$(ls -A "$tmp/uv/python-mirror")" ]] && { echo "PASS: empty python-mirror"; PASS=$((PASS+1)); } || { echo "FAIL: empty python-mirror"; FAIL=$((FAIL+1)); }
  [[ -z "$(ls -A "$tmp/uv/local-pypi")" ]] && { echo "PASS: empty local-pypi"; PASS=$((PASS+1)); } || { echo "FAIL: empty local-pypi"; FAIL=$((FAIL+1)); }
  rm -rf "$tmp"
}

test_uvenv_content() {
  local tmp; tmp="$(mktemp -d)"
  setup_fixture "$tmp"
  "$tmp/pkg/install.sh" --prefix "$tmp/uv" --from "$tmp/pkg" >/dev/null 2>&1
  local f="$tmp/uv/uv.env"
  assert_exists "$f"
  # UV_HOME 默认值是绝对路径
  assert_contains "$f" '"${UV_HOME:-'"$tmp"'/uv}"'
  # 关键变量逐项
  assert_contains "$f" 'export UV_CACHE_DIR="$UV_HOME/cache"'
  assert_contains "$f" 'export UV_TOOL_DIR="$UV_HOME/tools"'
  assert_contains "$f" 'export UV_TOOL_BIN_DIR="$UV_HOME/tool-bin"'
  assert_contains "$f" 'export UV_PYTHON_INSTALL_DIR="$UV_HOME/python"'
  assert_contains "$f" 'export UV_PYTHON_CACHE_DIR="$UV_HOME/python-cache"'
  assert_contains "$f" 'export UV_CONFIG_FILE="$UV_HOME/conf/uv.toml"'
  assert_contains "$f" 'export UV_PYTHON_PREFERENCE="only-managed"'
  assert_contains "$f" 'export UV_PYTHON_DOWNLOADS="manual"'
  assert_contains "$f" 'export UV_PYTHON_INSTALL_MIRROR="file://$UV_HOME/python-mirror"'
  assert_contains "$f" 'export UV_FIND_LINKS="$UV_HOME/local-pypi"'
  assert_contains "$f" 'export UV_OFFLINE=true'
  assert_contains "$f" 'export NETRC="$UV_HOME/conf/.netrc"'
  assert_contains "$f" 'export UV_NO_SYSTEM_CONFIG=true'
  assert_contains "$f" 'export UV_NO_MODIFY_PATH=true'
  # 镜像 URL 默认注释
  assert_contains "$f" '# export UV_DEFAULT_INDEX='
  assert_contains "$f" '# export UV_ASTRAL_MIRROR_URL='
  assert_contains "$f" '# export UV_INSTALLER_GITHUB_BASE_URL='
  # python-bin 三行成组注释
  assert_contains "$f" '# export UV_PYTHON_BIN_DIR="$UV_HOME/python-bin"'
  assert_contains "$f" '# export UV_PYTHON_INSTALL_BIN=true'
  assert_contains "$f" '# case ":$PATH:" in *":$UV_HOME/python-bin:"*) ;; *) PATH="$UV_HOME/python-bin:$PATH";; esac && export PATH'
  # PATH 幂等 case 存在
  assert_contains "$f" 'case ":$PATH:" in *":$UV_HOME/bin:"*) ;; *) PATH="$UV_HOME/bin:$PATH";; esac'
  assert_contains "$f" 'case ":$PATH:" in *":$UV_HOME/tool-bin:"*) ;; *) PATH="$UV_HOME/tool-bin:$PATH";; esac'
  rm -rf "$tmp"
}

test_prefix_relative_absolutized() {
  local tmp; tmp="$(mktemp -d)"
  setup_fixture "$tmp"
  ( cd "$tmp" && "./pkg/install.sh" --prefix "myuv" --from "$tmp/pkg" >/dev/null 2>&1 )
  assert_contains "$tmp/myuv/uv.env" '"${UV_HOME:-'"$tmp"'/myuv}"'
  rm -rf "$tmp"
}

test_uvtoml() {
  local tmp; tmp="$(mktemp -d)"
  setup_fixture "$tmp"
  "$tmp/pkg/install.sh" --prefix "$tmp/uv" --from "$tmp/pkg" >/dev/null 2>&1
  assert_exists "$tmp/uv/conf/uv.toml"
  assert_contains "$tmp/uv/conf/uv.toml" "uv 配置文件"
  rm -rf "$tmp"
}

test_netrc_created() {
  local tmp; tmp="$(mktemp -d)"
  setup_fixture "$tmp"
  "$tmp/pkg/install.sh" --prefix "$tmp/uv" --from "$tmp/pkg" >/dev/null 2>&1
  assert_exists "$tmp/uv/conf/.netrc"
  assert_contains "$tmp/uv/conf/.netrc" "machine"
  rm -rf "$tmp"
}

test_netrc_perm() {
  local tmp; tmp="$(mktemp -d)"
  setup_fixture "$tmp"
  "$tmp/pkg/install.sh" --prefix "$tmp/uv" --from "$tmp/pkg" >/dev/null 2>&1
  assert_perm "$tmp/uv/conf/.netrc" "600"
  rm -rf "$tmp"
}

test_netrc_skip_on_rerun() {
  local tmp; tmp="$(mktemp -d)"
  setup_fixture "$tmp"
  "$tmp/pkg/install.sh" --prefix "$tmp/uv" --from "$tmp/pkg" >/dev/null 2>&1
  # 用户填入真实凭据
  printf 'machine real.example.com\n  login alice\n  password secret\n' > "$tmp/uv/conf/.netrc"
  chmod 600 "$tmp/uv/conf/.netrc"
  # 重跑安装
  "$tmp/pkg/install.sh" --prefix "$tmp/uv" --from "$tmp/pkg" >/dev/null 2>&1
  # 用户凭据必须保留
  assert_contains "$tmp/uv/conf/.netrc" "secret"
  assert_not_contains "$tmp/uv/conf/.netrc" "# machine"
  rm -rf "$tmp"
}

test_hints_printed() {
  local tmp; tmp="$(mktemp -d)"
  setup_fixture "$tmp"
  "$tmp/pkg/install.sh" --prefix "$tmp/uv" --from "$tmp/pkg" >"$tmp/out.log" 2>&1
  assert_contains "$tmp/out.log" '[ -f "'"$tmp"'/uv/uv.env" ] && . "'"$tmp"'/uv/uv.env"'
  assert_contains "$tmp/out.log" 'crontab'
  assert_contains "$tmp/out.log" 'uv python install'
  rm -rf "$tmp"
}

test_version_ok() {
  local tmp; tmp="$(mktemp -d)"
  setup_fixture "$tmp"   # fake uv = 0.11.16
  "$tmp/pkg/install.sh" --prefix "$tmp/uv" --from "$tmp/pkg" >"$tmp/out.log" 2>"$tmp/err.log"
  assert_contains "$tmp/out.log" "版本校验通过"
  assert_not_contains "$tmp/err.log" "警告"
  rm -rf "$tmp"
}

test_version_warns_old() {
  local tmp; tmp="$(mktemp -d)"
  setup_fixture_old_uv "$tmp"   # fake uv = 0.10.0
  "$tmp/pkg/install.sh" --prefix "$tmp/uv" --from "$tmp/pkg" >"$tmp/out.log" 2>"$tmp/err.log"
  assert_contains "$tmp/err.log" "警告"
  assert_contains "$tmp/err.log" "0.10.0"
  assert_contains "$tmp/err.log" "UV_NO_SYSTEM_CONFIG"
  rm -rf "$tmp"
}

test_uvenv_backup_on_rerun() {
  local tmp; tmp="$(mktemp -d)"
  setup_fixture "$tmp"
  "$tmp/pkg/install.sh" --prefix "$tmp/uv" --from "$tmp/pkg" >/dev/null 2>&1
  # 首次安装无 .bak
  assert_not_exists "$tmp/uv/uv.env.bak"
  # 记录首次 uv.env 指纹
  local h; h="$(md5sum "$tmp/uv/uv.env" | awk '{print $1}')"
  # 重跑
  "$tmp/pkg/install.sh" --prefix "$tmp/uv" --from "$tmp/pkg" >"$tmp/out.log" 2>&1
  # .bak 存在且内容为旧 uv.env
  assert_exists "$tmp/uv/uv.env.bak"
  assert_eq "$h" "$(md5sum "$tmp/uv/uv.env.bak" | awk '{print $1}')"
  # 提示信息
  assert_contains "$tmp/out.log" "uv.env.bak"
  rm -rf "$tmp"
}

test_idempotent_rerun() {
  local tmp; tmp="$(mktemp -d)"
  setup_fixture "$tmp"
  "$tmp/pkg/install.sh" --prefix "$tmp/uv" --from "$tmp/pkg" >/dev/null 2>&1
  # 记录首次 uv.env 与 uv 二进制指纹
  local h1; h1="$(md5sum "$tmp/uv/uv.env" | awk '{print $1}')"
  local h2; h2="$(md5sum "$tmp/uv/bin/uv" | awk '{print $1}')"
  # 重跑两次
  "$tmp/pkg/install.sh" --prefix "$tmp/uv" --from "$tmp/pkg" >/dev/null 2>&1
  "$tmp/pkg/install.sh" --prefix "$tmp/uv" --from "$tmp/pkg" >/dev/null 2>&1
  assert_eq "$h1" "$(md5sum "$tmp/uv/uv.env" | awk '{print $1}')"
  assert_eq "$h2" "$(md5sum "$tmp/uv/bin/uv" | awk '{print $1}')"
  rm -rf "$tmp"
}

test_uvenv_sourceable() {
  local tmp; tmp="$(mktemp -d)"
  setup_fixture "$tmp"
  "$tmp/pkg/install.sh" --prefix "$tmp/uv" --from "$tmp/pkg" >/dev/null 2>&1
  # 在干净 shell 中 source uv.env,验证关键变量生效且 uv 在 PATH
  bash -c '
    set -e
    . "'"$tmp"'/uv/uv.env"
    [[ "$UV_HOME" == "'"$tmp"'/uv" ]] || exit 11
    [[ "$UV_CACHE_DIR" == "'"$tmp"'/uv/cache" ]] || exit 12
    [[ "$UV_OFFLINE" == "true" ]] || exit 13
    [[ "$UV_NO_SYSTEM_CONFIG" == "true" ]] || exit 14
    [[ -x "$UV_HOME/bin/uv" ]] || exit 15
    command -v uv >/dev/null || exit 16
    # PATH 幂等:再 source 一次,bin 路径只出现一次
    . "'"$tmp"'/uv/uv.env"
    n=$(echo ":$PATH:" | tr ":" "\n" | grep -cx "'"$tmp"'/uv/bin")
    [[ "$n" -eq 1 ]] || exit 17
  '
  assert_eq "$?" "0"
  rm -rf "$tmp"
}

test_uvx_deployed() {
  local tmp; tmp="$(mktemp -d)"
  setup_fixture "$tmp"
  # 额外创建 uvx(模拟从 Release 同时下载)
  cat > "$tmp/pkg/uvx" <<'UVX'
#!/usr/bin/env bash
echo "uvx 0.11.16"
UVX
  chmod +x "$tmp/pkg/uvx"
  "$tmp/pkg/install.sh" --prefix "$tmp/uv" --from "$tmp/pkg" >/dev/null 2>&1
  assert_exists "$tmp/uv/bin/uvx"
  assert_executable "$tmp/uv/bin/uvx"
  assert_eq "$(cat "$tmp/uv/bin/uvx")" "$(cat "$tmp/pkg/uvx")"
  rm -rf "$tmp"
}

test_uvx_not_required() {
  local tmp; tmp="$(mktemp -d)"
  setup_fixture "$tmp"   # 不带 uvx 的标准 fixture
  "$tmp/pkg/install.sh" --prefix "$tmp/uv" --from "$tmp/pkg" >/dev/null 2>&1
  assert_not_exists "$tmp/uv/bin/uvx"
  assert_eq "$?" "0"
  rm -rf "$tmp"
}

# 运行所有 test_* 函数
for fn in $(declare -F | awk '{print $3}' | grep '^test_'); do "$fn"; done
echo "----"; echo "PASS=$PASS FAIL=$FAIL"
[[ "$FAIL" -eq 0 ]]
