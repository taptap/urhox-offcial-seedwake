# 守灯 · KEEP THE LIGHT

[English](README.en.md) · [通关指南](docs/walkthrough.md) · [本地开发](LOCAL-DEV.md) · [制作说明](docs/production.md) · [素材来源](ATTRIBUTION.md)

![红帆停在断桥外，标题画面就是实时场景](docs/captures/title.jpg)

春汛之夜，父亲的红帆停在断桥外。往常，母亲总会让灯塔闪三下。今晚，整片海峡一盏灯也没亮。你是小满，要弄清灯为什么灭了，再把船带回家。

《守灯》是 [UrhoX 引擎](https://github.com/taptap/urhox-engine)的整机演示。它是一段完整的冒险，有骑行、潜水、弓、伞盾剑、机械兽和一百座灯塔，全部玩法用 Lua 写成。场景、植被、机械、海面、影像和音效都由仓库里的脚本生成，可以读，可以改，也可以重新烘焙。

| | | |
|---|---|---|
| ![望船岬的白穗草坡](docs/captures/cape.jpg) | ![骑着帆鹿过断桥](docs/captures/ride.jpg) | ![海底旧站的海带林](docs/captures/reef.jpg) |
| ![沉没的灯室](docs/captures/hall.jpg) | ![铸厂里的铁蟹](docs/captures/crab.jpg) | ![百灯亮起，三艘船归港](docs/captures/home.jpg) |

## 运行

**需要**　Windows 10 或 11，64 位，Python 3.11 以上，以及自行编译的 UrhoX 引擎。不需要安装 Python 包，也不用重新制作任何资源。

| | 最低 | 推荐 |
|---|---|---|
| 显卡 | 支持 Vulkan 或 Direct3D 11，显存 6 GB | RTX 3070，显存 8 GB |
| 处理器、内存 | 6 核，16 GB | 8 核，16 GB |
| 硬盘 | 仓库约 0.7 GB，着色器缓存约 20 MB | 同左 |

推荐配置是实测机器。最低配置按显存占用推算，没有逐一测过。

**编译引擎**　安装 Git LFS、Visual Studio 2022 和 CMake，然后：

```bat
git clone https://github.com/taptap/urhox-engine
cd urhox-engine\Platform\Windows
gen_vs.bat
cmake --build build --target UrhoXRuntime --config Release
```

本项目在引擎提交 `a6204602`（2026-12-30）上测试。更新的提交通常也能用。

**启动**　把本仓库和 `urhox-engine` 放在同一个目录下，双击 [Play.cmd](Play.cmd)。引擎在别处时，在仓库根目录新建 `urhox.local.json`：

```json
{ "engine": "C:/UrhoX/urhox-engine" }
```

也可以设置环境变量 `URHOX_ENGINE`。`.\Play.cmd --doctor` 会显示实际用到的引擎和资源路径。不用启动器时，可以直接运行 `UrhoXRuntime.exe main.lua -project=<本仓库目录> -w`。

**图形接口**　启动器默认用 Vulkan，加 `--renderer dx11` 改用 Direct3D 11，两者画面一致。第一次启动要编译着色器，加载画面会显示进度，窗口可以放在后台。在推荐配置上，Vulkan 约两分钟，Direct3D 11 约十二分钟，其中有两个大着色器各要三分多钟，进度条会停一会儿。编译结果会缓存，以后启动约二十秒。

## 操作

画面提示会跟着最近使用的设备显示键名。键盘可以在设置里改。

| 动作 | 键鼠 | 手柄 |
|---|---|---|
| 移动、环顾 | W A S D、鼠标 | 左摇杆、右摇杆 |
| 步行 | 按住 V | 轻推左摇杆 |
| 跳跃、上浮 | 空格 | A |
| 翻滚、冲刺、下潜 | 点按 Shift 翻滚，长按冲刺。骑乘时加速，水下下潜 | B |
| 蹲伏、滑铲 | C，冲刺中按下是滑铲 | 十字键 ↓ |
| 上鞍、嵌芯、回应父亲 | 靠近按 E | X |
| 松翎弓 | 1。右键瞄准，左键点射或蓄力后松开 | 十字键 ←，LT 瞄准，RT 射 |
| 松燕伞盾剑 | 2。左键剑招，空中左键劈斩，右键举伞 | 十字键 →，RT 攻击，LT 举伞 |
| 收拔武器 | X | Y |
| 探灯，唤醒野花 | F | LB |
| 追踪收藏或巡灯曲 | Q，再按返回主线 | RB |
| 返回落脚点 | R | 十字键 ↑ |
| 手记，暂停 | Esc | Menu |
| 检视台、自由相机 | Tab、F9 | View、按下右摇杆 |

到达每个落脚点和取得收集时会自动存档。标题页可以继续旅程，也能从六个章节中任选一个开始。存档和设置放在系统的用户配置目录 `UrhoX/KeepTheLight`，不在仓库里。切到别的窗口会自动暂停。

## 从哪里看引擎

![检视台里切到暴雨](docs/captures/inspector.jpg)

游戏里随时按 **Tab** 打开检视台，标题菜单里也有入口。它能实时切换时间、天气和各项渲染特性，还能转动四只机械兽的模型。

| 引擎能力 | 在游戏里 | 代码 |
|---|---|---|
| 延迟渲染，时序级联阴影和静态缓存，聚簇灯光阴影 | 全程，铸厂和灯室的灯最多 | [engine.json](.project/engine.json)、[Stage.lua](scripts/Game/Stage.lua) |
| SSGI、带降噪的 SSR、GTAO、TAA、自动曝光、ACES | 雨后的桥面，灯室的地板 | [Quality.lua](scripts/Game/Quality.lua) |
| 体积云和云影、物理大气、体积雾 | 从黄昏骑进暴雨 | [Weather.lua](scripts/Game/Weather.lua) |
| FFT 海面、水下介质、浮力查询 | 断桥外的海，海底三站 | [Tide.shader](assets/Shaders/BLGL/Tide.shader)、[Swell.lua](scripts/Game/Swell.lua) |
| 自定义着色器 | 97 个，含 10 个计算着色器。角色、机械、植物、水、天空和灯光都有 | [assets/Shaders/BLGL](assets/Shaders/BLGL) |
| 计算着色器 | 近海波浪、船尾浪、焦散、展厅影片缓存 | [SunsetSea.lua](scripts/Game/SunsetSea.lua)、[PacketSea.lua](scripts/Game/PacketSea.lua) |
| 大地形和开洞，GPU 草，GPU 实例化 | 草坡和海带林，植物、鱼群和碎石共 7.2 万个实例 | [Orchard.lua](scripts/Game/Orchard.lua)、[Meadow.lua](scripts/Game/Meadow.lua) |
| 动画状态机、IK、二次物理 | 步行、骑乘、潜泳和持弓切换，披风和发辫 | [Pose.lua](scripts/Game/Pose.lua)、[Neris.fsm](scripts/FSM/Neris.fsm) |
| 角色控制器、刚体、导航网格 | 碎裂的风闸落水漂浮，铁蟹绕场 | [Pilot.lua](scripts/Game/Pilot.lua)、[Fracture.lua](scripts/Game/Fracture.lua) |
| 程序化声音 | 42 种音效全部由代码合成，按水下和室内滤波 | [Sound](scripts/Game/Sound) |
| 界面、手柄、多语言 | 手记、检视台、设置，中英文 | [Interface](scripts/Game/Interface)、[Text](scripts/Game/Text) |

代码的阅读顺序、自动回放和测时工具见[本地开发](LOCAL-DEV.md)。

## 画质和帧率

设置里有高、中、低三档，默认是中。三档开着同样的效果，画面分辨率也不变，差别在采样精细度、植物模型的精细程度和投影的灯数，具体数值都在 [Quality.lua](scripts/Game/Quality.lua)。

| | 高 | 中 | 低 |
|---|---|---|---|
| 体积雾网格 | 8 像素，128 层 | 16 像素，64 层 | 16 像素，64 层 |
| 水下光柱采样 | 56 | 32 | 20 |
| 云影贴图，每格覆盖的天空一样大 | 384 | 224 | 160 |
| 全局光照、反射 | 第 2 档 | 第 1 档 | 第 1 档 |
| 同屏投影的灯 | 8 盏 | 8 盏 | 2 盏 |
| 海带、珊瑚在灯下的影子 | 有 | 无 | 无 |
| 海带、珊瑚摆动时的边缘抗锯齿 | 有 | 有 | 无 |
| 岸上植物换成简化模型的距离 | 100% | 80% | 40% |
| 海底植物和鱼换成简化模型的距离 | 100% | 60% | 40% |
| 细草铺到的距离 | 100% | 100% | 76% |
| 展厅影片 | 720p，约 633 MB 显存 | 同左 | 360p，约 83 MB 显存 |

下面是 RTX 3070、i7-10700K 在 1920×1080、Vulkan、开着界面、不限帧时的实测。自动回放走同一条路线，各档交替跑三到六轮取平均，括号里是 P95 帧间隔。

| | 高 | 中 | 低 |
|---|---|---|---|
| 望船岬到入海 | 53 帧（26 毫秒） | 61 帧（24 毫秒） | 63 帧（20 毫秒） |
| 海底三站 | 51 帧（25 毫秒） | 69 帧（20 毫秒） | 72 帧（19 毫秒） |

## 许可

代码和美术的许可证还没有确定，确定前请不要再分发。第三方素材的来源和条款逐项列在 [ATTRIBUTION.md](ATTRIBUTION.md)。

**主角头部不能公开分发。** 现在的头部和贴图来自 GymBundleBoysandGirls 的 `SK_GYMGIRLS_HEAD_02`，仅限个人学习研究，正在换成项目自有的版本。
