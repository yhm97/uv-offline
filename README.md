# uv 离线统一目录部署

把 uv 二进制、Python 构建、PyPI wheel、配置、凭据统一收纳进单一 `~/uv/` 目录;交互 shell 与 cron 共用同一 `uv.env` 激活文件。

## 目标平台与版本要求

- Linux x86_64 / aarch64(按架构分别打包)
- **uv ≥ 0.11.16**(用到 `UV_NO_SYSTEM_CONFIG` / `UV_ASTRAL_MIRROR_URL`)

## 一、在有网机器准备迁移包

```
uv-offline-pkg/
├── install.sh          # 本仓库的 uv-offline/install.sh
├── uv                  # 目标架构 uv 二进制
├── uvx                 # uvx 二进制(工具运行器,等价 uv tool run)
├── python-mirror/      # python-build-standalone .tar.gz
└── local-pypi/         # 预下载 wheel(平铺)
```

| 项 | 来源 | 放入位置 |
|---|---|---|
| install.sh | 本仓库 `uv-offline/install.sh` | `install.sh` |
| uv 二进制 | `github.com/astral-sh/uv` releases(**版本须 ≥ 0.11.16**,按架构选 `uv-x86_64-unknown-linux-gnu.tar.gz`,解压取 `uv` 和 `uvx`) | `uv`、`uvx` |
| python-build-standalone | `github.com/astral-sh/python-build-standalone` releases(如 `cpython-3.12.4+20240713-x86_64-unknown-linux-gnu-install_only.tar.gz`) | `python-mirror/` |
| PyPI wheel | `uv pip download -r reqs.txt --python-platform <arch> --python-version <ver> -d local-pypi/` | `local-pypi/` |

## 二、在离线机器安装

```bash
./install.sh                      # 默认安装到 ~/uv
./install.sh --prefix /opt/uv     # 自定义目录
```

按提示把一行追加到 `~/.bashrc`:

```bash
[ -f "$HOME/uv/uv.env" ] && . "$HOME/uv/uv.env"
```

## 三、cron 用法(cron 不读 bashrc,需显式 source)

```cron
SHELL=/bin/bash
0 3 * * * . /root/uv/uv.env && uv run /opt/app/job.py
*/5 * * * * . /root/uv/uv.env && uv pip install --offline -r /opt/app/reqs.txt
```

## 四、安装后验证

```bash
. ~/uv/uv.env && uv --version                              # 1. 二进制可用
uv python install 3.12                                      # 2. 从本地镜像装 Python(不联网)
uv pip install --offline -r reqs.txt                        # 3. 纯离线装包
uv run --python 3.12 -c "import sys; print(sys.version)"    # 4. 端到端
```

## 五、目录结构

```
~/uv/
├── bin/uv               # uv 二进制
├── cache/               # 依赖缓存(可删,uv 重建)
├── python/              # 托管 Python 实际安装位置
├── python-bin/          # python3.x 命令符号链接(可选启用)
├── python-cache/        # Python 归档缓存(可删)
├── python-mirror/       # file:// Python 构建镜像
├── tools/  tool-bin/    # uv tool install 的工具与入口
├── local-pypi/          # 本地 PyPI(find-links flat)
├── conf/uv.toml  .netrc # 配置与凭据(.netrc 权限 600)
└── uv.env               # 单一激活文件(source 即生效)
```

## 六、切换到内部镜像(可选)

编辑 `~/uv/uv.env`:

1. 注释 `export UV_OFFLINE=true`
2. 取消注释并填入:
   - `UV_DEFAULT_INDEX`(内部 PyPI simple URL)
   - `UV_ASTRAL_MIRROR_URL`(python-build-standalone 等)
   - `UV_INSTALLER_GITHUB_BASE_URL`(uv 自更新源)
3. 在 `~/uv/conf/.netrc` 填凭据:
   ```
   machine internal-mirror.example.com
     login <user>
     password <token>
   ```

## 七、启用 python3.x 命令(可选)

默认不启用,避免与系统 `python3` 混淆。需要时取消 `~/uv/uv.env` 中 `python-bin` 三行成组注释(两个 `export` + 一条 `PATH` case)。

## 八、更新

用新迁移包重跑 `./install.sh` 即更新二进制与 `python-mirror/`、`local-pypi/`(合并拷贝,迁移包中已删除的旧 wheel 可手动清理)。

- `.netrc` 已存在则跳过,保留你的凭据。
- `uv.env` 每次重生成(按 `--prefix` 更新 `UV_HOME` 默认值),旧版备份为 `uv.env.bak`。若你曾修改 `uv.env`(启用镜像 URL、启用 python-bin 等),请把定制合并到新 `uv.env`。
