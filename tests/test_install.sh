#!/usr/bin/env bash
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

# 运行所有 test_* 函数
for fn in $(declare -F | awk '{print $3}' | grep '^test_'); do "$fn"; done
echo "----"; echo "PASS=$PASS FAIL=$FAIL"
[[ "$FAIL" -eq 0 ]]
