# uv 离线统一目录部署

预置 `uv.env`(部署锚点)与 `conf/uv.toml`(业务偏好),运行 `install.sh` 完成安装。

## 安装

1. 运行 `install.sh`(自动写死 UV_HOME、创建子目录、配置 bashrc):
   ```bash
   cd uv-offline && ./install.sh
   ```

2. 往 `bin/` 放 uv 二进制:
   - `github.com/astral-sh/uv` releases 下载对应架构包,解压取 `uv`、`uvx` 放入 `bin/`

3. 往 `python-mirror/` 放 python-build-standalone:
   - `github.com/astral-sh/python-build-standalone` releases 下载 `.tar.gz` 放入 `python-mirror/`

4. 新开终端或 `source ~/.bashrc` 生效,验证:
   ```bash
   uv --version
   ```

## 配置分工

| 文件 | 职责 | 内容 |
|---|---|---|
| `uv.env` | 部署锚点 | `UV_HOME`、PATH、目录变量、离线开关、隔离策略 |
| `conf/uv.toml` | 业务偏好 | `link-mode`、`resolution`、`prerelease`、`index` 等 |

优先级:命令行 > 环境变量(`UV_*`) > `uv.toml`。环境变量覆盖 toml 同名设置。

## 自定义安装路径

`install.sh` 自动把 `UV_HOME` 写死为脚本所在目录绝对路径。复制 `uv-offline` 到任意位置(如 `/opt/uv`),跑 `install.sh` 即可。

## 目录结构

```
uv-offline/              (= UV_HOME,install.sh 写死)
├── install.sh           # 安装脚本
├── uv.env               # 部署锚点(source 即生效)
├── README.md
├── conf/uv.toml         # 业务偏好
├── bin/                 # uv/uvx 二进制(自行下载)
├── cache/               # 依赖缓存(可删,uv 重建)
├── python/              # 托管 Python 实际安装位置
├── python-bin/          # python3.x 命令符号链接(可选启用)
├── python-cache/        # Python 归档缓存(可删)
├── python-mirror/       # file:// Python 构建镜像(自行下载)
├── tools/  tool-bin/    # uv tool install 的工具与入口
└── local-pypi/          # 本地 PyPI find-links
```

## cron 用法(cron 不读 bashrc,需显式 source)

```cron
SHELL=/bin/bash
0 3 * * * . /root/uv/uv.env && uv run /opt/app/job.py
*/5 * * * * . /root/uv/uv.env && uv pip install --offline -r /opt/app/reqs.txt
```

## 切换到内部镜像(可选)

1. 编辑 `uv.env`,注释 `export UV_OFFLINE=true`
2. 取消注释并填入 `UV_DEFAULT_INDEX`、`UV_ASTRAL_MIRROR_URL`、`UV_INSTALLER_GITHUB_BASE_URL`
3. 创建 `conf/.netrc` 填凭据(权限 600):
   ```
   machine internal-mirror.example.com
     login <user>
     password <token>
   ```
4. 或在 `conf/uv.toml` 的 `[[index]]` 段配置包源

## 启用 python3.x 命令(可选)

取消 `uv.env` 中 `python-bin` 三行成组注释(两个 `export` + 一条 `PATH` case)。
