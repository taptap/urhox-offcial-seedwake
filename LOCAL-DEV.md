# 守灯 本地开发

## 引擎位置

启动器 [tools/play.py](tools/play.py) 按以下顺序查找 UrhoX 引擎根目录，`Play.cmd` 和 `Play.ps1` 都经由它：

1. 环境变量 `URHOX_ENGINE`；
2. 项目根目录的 `urhox.local.json`（已加入 `.gitignore`，只在本机生效）；
3. 与本项目同级的 `urhox-engine/` 目录。

```json
{ "engine": "C:/UrhoX/urhox-engine", "tools": "C:/UrhoX/UrhoXEditor" }
```

启动器在引擎根目录下依次查找 `Platform/Windows/build/bin`（引擎自带的 `gen_vs.bat` 就编译到这里）、`build/bin` 和 `build_agent/bin` 里的 `UrhoXRuntime.exe`。该目录下的 `Data`、`CoreData`、`Autoload` 须链接到引擎的 `bin/` 同名目录，`gen_vs.bat` 会自动建好。路径无效时启动器直接停止，不会改用其他安装版本。运行时以 `-project=<项目根目录>` 挂载 `.project/settings.json` 声明的资源目录，并应用 `.project/engine.json`。

构建器、预览索引和 AI 开发文档来自工具根目录，用 `URHOX_TOOLS` 或 `urhox.local.json` 的 `tools` 字段指定。普通游玩、截图和贴图采样不需要它。

## 常用命令

- `.\Play.cmd --doctor`：显示引擎根目录、实际程序、SHA-256、构建类型和资源目录。每次启动会把二进制摘要、PID 和时间记录到 `.cache/play/runs.jsonl`。
- `.\Play.cmd --renderer dx11`：改用 Direct3D 11，可与其他参数合用。默认是 Vulkan。
- `.\Play.cmd --shot CoastReview --frame 180 --size 1600x900`：截取指定帧后退出，图片默认写入 `.cache/play/`。每次使用未占用的名称。
- `.\Play.cmd --check-assets`：只读校验场景和资产。`python -B tools/check_sampling.py` 在运行时核对材质采样。
- `.\Play.cmd --meta`：用项目构建器补齐资源元数据。`.\Play.cmd --build`：本地扫描与场景校验，生成 `.build/preview/manifest.json`，不上传、不发布。
- 若项目内出现 `.build/debug/manifest.json`、`dist/latest.json` 或 `offline.json`，先移走再启动，它们会覆盖源码目录。

地形重建需要与 Runtime 同目录的 `WorldTerrainCLI.exe`，已有地形可直接运行。缺少相应工具时只停止对应操作。

海面着色器 [Tide.shader](assets/Shaders/BLGL/Tide.shader) 在 Direct3D 11 上刚好用满 16 个贴图位置。给它加贴图前先读文件开头的说明，并用 `--renderer dx11` 从水上和水下各看一遍海面。

## 代码从哪里看起

- [main.lua](scripts/main.lua)：正式入口。先画出标题，再打开场景、开始旅程，之后只转发引擎事件。
- [Stage.lua](scripts/Game/Stage.lua)：加载烘焙好的场景，启动天气、海面、植被、机械兽、主角和灯塔。
- [Session.lua](scripts/Game/Session.lua)：把玩家、任务、战斗、收集、声音和界面接到舞台上，规定每帧的先后顺序。
- `scripts/Game` 里其余文件各管一件事，文件开头写明用途。`Game/Interface` 是界面，`Game/Sound` 用代码合成全部音效。
- `scripts/_proc` 是离线制作和开发工具，正式游戏不加载。

给启动器加任何 `-vh-` 参数，都会改从 [_proc/Bench.lua](scripts/_proc/Bench.lua) 启动。它打开同一个舞台，用来跑回放、截图、录制和测时，不读写玩家的设置和存档。

| 命令 | 作用 |
|---|---|
| `.\Play.cmd -vh-route=express -vh-hud` | 自动玩一遍主线，约三分钟 |
| `.\Play.cmd -vh-route=tour` | 主线加全部收集 |
| `.\Play.cmd -vh-route=brakes -vh-hud` | 从铸厂开始，打完铁蟹战 |
| `.\Play.cmd -vh-route=studio` | 逐个点检视台的按钮 |
| `python -B tools/gallery.py` | 重拍首页的全部配图，见[制作说明](docs/production.md) |
| `.\Play.cmd -vh-route=express -vh-hud -vh-meter --tag <名称>` | 记录每帧耗时，再用 `python tools/performance.py <名称>` 汇总 |

## 文案和语言

玩家能看到的文字都在 [scripts/Game/Text](scripts/Game/Text)，每种语言一个文件，代码里只写 ID。文案中的 `{use}`、`{fire}` 会换成当前设备的键名，动作名见 [Keys.lua](scripts/Game/Keys.lua)。

- 改完文案运行 `python -B tools/check_text.py`。它核对各语言的条目、占位符和代码引用，也会列出标题字体缺的字。
- 标题字体只收录了用到的字。提示缺字时，按 [tools/serif.py](tools/serif.py) 开头的说明重新生成。
- 加一种语言：复制 `en.lua` 翻译，在 `settings.lang_<代号>` 写上语言名，再把代号加进 [Text.lua](scripts/Game/Text.lua) 的 `languages`。
- 加 `-vh-lang=en` 可以让自动回放和截图使用英文。

## 工具根目录

| 用途 | 位置 |
|---|---|
| AI 开发指南 | `.\Play.cmd --kit`、`.\Play.cmd --kit engine-docs/index.md` |
| 文档、技能、示例索引 | 工具根下的 `ai-dev-kit/` |
| 构建器、预览索引与配置规范 | 工具根下的 `tools/project-tools/` |
| 示例和 Lua 库 | 引擎根下的 `bin/Data/LuaScripts/`、`bin/Data/urhox-libs/` |
| API 绑定与启动参数 | 引擎根下的 `Source/Urho3D/LuaScript/pkgs/`、`Source/Tools/UrhoXRuntime/` |

API 如有差异，以所选引擎源码和实测为准。
