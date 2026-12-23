# 守灯 本地源码开发

## 默认引擎

从 2026-12-22 起，Windows 开发默认使用独立 engine 仓 `D:\Engines\urhox-engine` 每天早上编译的 Release Runtime。双击 `Play.cmd` 或 `启动源码版.cmd`，均经 `Play.ps1` 调用 `tools/horizon.py`。旧快捷方式和 `--beta79` 也使用同一入口。

- `.\Play.cmd --doctor` 显示引擎根目录、实际程序、文件更新时间、SHA-256、CMake 构建信息和资源目录。Runtime 位于 `build_agent\bin\UrhoXRuntime.exe`。每次启动记录本次二进制摘要、PID、时间和项目到 `.cache/verdant/runs.jsonl`。每日更新无需修改哈希。
- 当前构建为静态链接。启动检查同仓 `bin\Data`、`bin\CoreData`、`bin\Autoload` 及其在 `build_agent\bin` 的链接。运行时使用 `-project=<项目根目录>` 挂载 `.project/settings.json` 声明的资源目录并应用 `.project/engine.json`。无需 `Urho3D.dll`、`Res` 或 `engine\` 子目录。
- 可在 PowerShell 以 `$env:URHOX_ENGINE = 'D:\Engines\urhox-engine'` 显式指定引擎根目录。路径无效时终止，不自动改用旧主仓或安装版。显式选择旧式嵌套源码树时才沿用旧启动参数。
- 正式入口为 `scripts/main.lua`。本地开发保持 `local-resource-dirs`。若有 `.build/debug/manifest.json`、`dist/latest.json` 或 `offline.json`，先核实归属再归档。旧调试清单曾引起 Meadow 模块重复加载。预览索引不影响此模式。

## 启动与检查

- `.\Play.cmd --shot CoastReview --frame 180 --size 1600x900` 使用未占用的名称。独立 Runtime 用 `tools/runtime_shot.lua` 加载正式入口，读回指定帧并退出，图片和回执默认位于 `.cache/verdant/`。正常游玩不加载取帧脚本。
- `.\Play.cmd --check-assets` 只读校验场景和资产。`python -B tools/check_sampling.py` 实测材质采样。旧 `--check` 还比对拍摄时的场景和历史视频。
- `.\Play.cmd --meta` 使用项目构建器生成正式元数据。`.\Play.cmd --build` 做本地扫描与场景校验，生成 `.build/preview/manifest.json`。不上传、不发布。仅制作资源时才运行场景、地形、角色、探针和 PV 生成命令。
- 地形重建需要所选引擎的 `build_agent/bin/WorldTerrainCLI.exe`。当前独立构建缺此工具，已有地形可直接运行。Web 预览仍需同仓 `build_agent_wasm/bin` 及联网获取的官方播放器、清单和平台资源。缺少相应工具时只停止对应操作，禁止用安装版补缺。

## 文档与项目构建工具

独立 engine 仓不含 `ai-dev-kit` 或 `tools/project-tools`。这两项目录按需从工具根目录读取，默认使用 `D:\Engines\UrhoXEditor`。主仓已停止每日维护，仅提供文档和 Python 工具。可用 `$env:URHOX_TOOLS = 'D:\Engines\UrhoXEditor'` 单独指定工具根目录。普通启动、截图及采样无需这些工具。API 如有差异，以所选引擎源码和实测为准。

| 用途 | 位置 |
|---|---|
| AI 开发指南 | `.\Play.cmd --kit`、`.\Play.cmd --kit engine-docs/index.md` |
| 文档、技能、示例索引 | 工具根下的 `ai-dev-kit/{engine-docs,editor-docs,plugin-docs,skills,config}` |
| 构建器、预览索引与配置规范 | 工具根下的 `tools/project-tools/` |
| 示例和 Lua 库 | 引擎根下的 `bin/Data/LuaScripts/Hand-picked/`、`bin/Data/urhox-libs/` |
| API 绑定与启动参数 | 引擎根下的 `Source/Urho3D/LuaScript/pkgs/`、`Source/Tools/UrhoXRuntime/` |

项目内旧文档、.emmylua、.installer、.cli 和宿主技能副本仅供追溯。不要执行随包安装器、下载替代 Runtime、整套刷新项目或执行云端发布步骤。
