# uv 离线统一目录(预置包)

本目录含 `uv.env` 激活文件与 `mkdirs.sh` 目录创建脚本。git 不追踪空目录,clone 后需先跑 `mkdirs.sh` 补建子目录,再复制到 `~/uv`。

## 安装

1. 创建子目录:
   ```bash
   cd uv-offline && ./mkdirs.sh
   ```

2. 复制到 `~/uv`:
   ```bash
   cd .. && cp -r uv-offline ~/uv
   ```

3. `~/.bashrc` 末尾追加一行:
   ```bash
   [ -f "$HOME/uv/uv.env" ] && . "$HOME/uv/uv.env"
   ```

4. 验证:
   ```bash
   . ~/uv/uv.env && uv --version
   ```

## 目录结构

```
~/uv/
├── bin/               # uv/uvx 二进制(待放入)
├── cache/             # 依赖缓存(可删,uv 重建)
├── python/            # 托管 Python 实际安装位置
├── python-bin/        # python3.x 命令符号链接(可选启用)
├── python-cache/      # Python 归档缓存(可删)
├── python-mirror/     # file:// Python 构建镜像(待放入)
├── tools/  tool-bin/  # uv tool install 的工具与入口
├── local-pypi/        # 本地 PyPI find-links(待放入)
├── conf/              # uv.toml、.netrc(待生成)
└── uv.env             # 单一激活文件(source 即生效)
```

## 自定义安装路径

默认装到 `~/uv`(`uv.env` 中 `UV_HOME` 用 `$HOME` 自动展开)。若装到其他位置(如 `/opt/uv`),编辑 `uv.env` 首个 `UV_HOME` 行,把 `$HOME/uv` 改为目标绝对路径。

## cron 用法(cron 不读 bashrc,需显式 source)

```cron
SHELL=/bin/bash
0 3 * * * . /root/uv/uv.env && uv run /opt/app/job.py
*/5 * * * * . /root/uv/uv.env && uv pip install --offline -r /opt/app/reqs.txt
```

## 后续准备(待补)

`uv`/`uvx` 二进制、`python-mirror/`、`local-pypi/`、`conf/uv.toml`、`conf/.netrc` 的有网机器打包脚本后续开发。当前仅预置 `mkdirs.sh`(目录创建)、`uv.env`(激活文件)。
