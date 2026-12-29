# 守灯 本地开发

## 引擎位置

启动器 [tools/horizon.py](tools/horizon.py) 按以下顺序查找 UrhoX 引擎根目录，`Play.cmd`、`Play.ps1` 和 `PlayWeb.cmd` 都经由它：

1. 环境变量 `URHOX_ENGINE`；
2. 项目根目录的 `urhox.local.json`（已加入 `.gitignore`，只在本机生效）；
3. 与本项目同级的 `urhox-engine/` 目录。

```json
{ "engine": "C:/UrhoX/urhox-engine", "tools": "C:/UrhoX/UrhoXEditor" }
```

引擎根目录需要包含 Windows Release `build_agent/bin/UrhoXRuntime.exe`，以及 `bin/Data`、`bin/CoreData`、`bin/Autoload`（`build_agent/bin` 下同名目录须链接到这三处）。路径无效时启动器直接停止，不会改用其他安装版本。运行时以 `-project=<项目根目录>` 挂载 `.project/settings.json` 声明的资源目录，并应用 `.project/engine.json`。

构建器、预览索引和 AI 开发文档来自工具根目录，用 `URHOX_TOOLS` 或 `urhox.local.json` 的 `tools` 字段指定。普通游玩、截图和贴图采样不需要它。

## 常用命令

- `.\Play.cmd --doctor`：显示引擎根目录、实际程序、SHA-256、构建类型和资源目录。每次启动会把二进制摘要、PID 和时间记录到 `.cache/verdant/runs.jsonl`。
- `.\Play.cmd --shot CoastReview --frame 180 --size 1600x900`：截取指定帧后退出，图片默认写入 `.cache/verdant/`。每次使用未占用的名称。
- `.\Play.cmd --check-assets`：只读校验场景和资产。`python -B tools/check_sampling.py` 在运行时核对材质采样。
- `.\Play.cmd --meta`：用项目构建器补齐资源元数据。`.\Play.cmd --build`：本地扫描与场景校验，生成 `.build/preview/manifest.json`，不上传、不发布。
- 若项目内出现 `.build/debug/manifest.json`、`dist/latest.json` 或 `offline.json`，先移走再启动，它们会覆盖源码目录。

地形重建需要引擎的 `build_agent/bin/WorldTerrainCLI.exe`，已有地形可直接运行。Web 预览需要同一引擎仓的 `build_agent_wasm/bin`，并联网获取官方播放器。缺少相应工具时只停止对应操作。

## 工具根目录

| 用途 | 位置 |
|---|---|
| AI 开发指南 | `.\Play.cmd --kit`、`.\Play.cmd --kit engine-docs/index.md` |
| 文档、技能、示例索引 | 工具根下的 `ai-dev-kit/` |
| 构建器、预览索引与配置规范 | 工具根下的 `tools/project-tools/` |
| 示例和 Lua 库 | 引擎根下的 `bin/Data/LuaScripts/`、`bin/Data/urhox-libs/` |
| API 绑定与启动参数 | 引擎根下的 `Source/Urho3D/LuaScript/pkgs/`、`Source/Tools/UrhoXRuntime/` |

API 如有差异，以所选引擎源码和实测为准。
