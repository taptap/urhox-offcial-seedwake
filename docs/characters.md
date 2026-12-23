# 小满与机器兽｜角色迭代和材质

**主线定稿为雾灯 B-Petal 整装。** 小满使用项目内修订后的脸部、上提的右垂编辫、黛青色发带、黑白金衣装、左肩白披风和双灯。辨认版本先看 [Main.xml](../assets/Scenes/Main.xml) 中 `Trailblazer / Neris` 的模型和材质。节点、动作状态机和[预制体](../assets/Prefabs/Neris.prefab)沿用 Neris 这个名字。

**水墨武器与 3C 骨架**　主程序使用松燕伞盾剑和松翎弓。小满的 134 根骨骼和五层状态机配套 33 段重定向动画。[武器与动作](#水墨武器与动作)一节说明实际绑定。黛青版主程序实拍、跑停慢放与复核记录保存在 `docs/captures/M22/`。初次换骨与武器接入记录在 `docs/captures/M21/`。

初版外观参考　[红发带整装](captures/Characters/Xiaoman.jpg) · [原头近景](captures/Characters/XiaomanHead.jpg)

[四只机器兽实拍](captures/Characters/Machines.jpg) · [主游戏入口](../scripts/main.lua) · [回到游玩说明](../README.md)

## 角色怎么迭代到这一版

| 阶段 | 外观、材质与用途 |
|---|---|
| Neris H3.5 | 原始六槽 PBR 和 119 骨骨架。保留动作、握持和旧版检测基准。旧文档里的涅里斯对应现在的小满。 |
| Yulan 玉兰 | V6 的头脸、雀斑、琥珀眼，配 V7 衣装、发辫和玉兰簪。旧的 `YulanSkin` 和 `YulanIris` 不控制当前小满。 |
| 雾灯 B 系列 | Portrait 调整五官，Outfit 确定披风、长辫和双灯，Voyage 增加衣装使用痕迹，Visage 保留原头修订。高模与 T 姿只供制作。 |
| **B-Petal 当前整装** | 黛青发带、辫根上提 31 毫米，保留编辫、刘海和近景碎发。主模型 `Petal.mdl`（`956285318589`），头发 `PetalVeil.mdl`（`c37af92992e4`）。 66 根 3C 共用骨与 68 根扩展骨合计 134 根，3 组二次物理驱动 58 根骨骼。 |
| **当前皮肤与头发** | 皮肤从统一调色改为分区处理眼睑、鼻翼、唇、面颊和耳缘。控制背光下脸颈的紫色偏色，保留眼线和嘴唇边缘。发束和发片按梳理方向反光，远处展宽高光，降低闪烁。 |

### 起跑、停步和披风

[Diver.lua](../scripts/_proc/Diver.lua)、主场景和角色预制体使用相同的 8 个披风碰撞胶囊。左右上臂和前臂各有一个，约束袖口附近的布面。[Pose.lua](../scripts/Game/Pose.lua) 在地面起跑的前 0.45 秒平滑摆臂，左肘后摆时避开肩扣，手套靠近腰灯时保留肘弯和袖口扭转。瞄准和持武器沿用各自的握持解算。

在正式主场景中分别空手、背伞起跑，13 帧加速至 5.9 米/秒，随后急停。两段各 348 帧，60 Hz。起跑前 26 帧内左上臂最大相邻帧转角均为 8.26°。衣料与装备接触仅复核本次采样的动作与视角。

### 改哪个材质

下表按主模型槽序列出。材质在 [Materials](../assets/Materials/)，贴图在 [Textures/Petal](../assets/Textures/Petal/)。版本列沿用黛青版交付清单的材质综合摘要前 12 位。

| 槽 | 材质 | 改动位置与实机贴图 | 材质版本 |
|---|---|---|---|
| 1 | [PetalSkin](../assets/Materials/PetalSkin.xml) | 脸、颈、耳。Skin 2048²，SkinDetail 1024² | `703059cf0074` |
| 2 | [PetalIris](../assets/Materials/PetalIris.xml) | 虹膜、眼白和眼神光。Iris 512² | `d082b41702cf` |
| 3 | [PetalSuit](../assets/Materials/PetalSuit.xml) | 服装和部分发束。InkSuit 4096²，SuitDetail 1024² | `d5a5aec32604` |
| 4 | [PetalGear](../assets/Materials/PetalGear.xml) | 灯具、护具和配饰。InkGear、GearDetail 各 1024² | `057f3752f89a` |
| 5 | [PetalBraid](../assets/Materials/PetalBraid.xml) | 棕色粗辫。Braid、BraidDetail 各 512² | `271e3692b8ba` |
| 6 | [PetalTrim](../assets/Materials/PetalTrim.xml) | 镶边和小零件。颜色与粗糙度来自顶点，金属度来自 UV | `47e30ea02503` |
| 7 | [PetalSilk](../assets/Materials/PetalSilk.xml) | 双面发片。Silk 2048×1024，SilkDetail 1024×512 | `fde5cd368e0e` |
| 8 | [PetalLash](../assets/Materials/PetalLash.xml) | 睫毛。Lash 512²，独立裁切并跟随眨眼 | `8541feda591d` |
| 头部挂件 | [Filament](../assets/Materials/Filament.xml) | Bip001 Head 下的 PetalVeil 第一槽，9 米内显示近景细发 | `f757ae5c82cc` |
| 头部挂件 | [PetalFringe](../assets/Materials/PetalFringe.xml) | PetalVeil 第二槽，刘海与鬓发。Sweep 768×640 | `a9d8b9ebf48e` |

前六槽使用 [Petal.shader](../assets/Shaders/BLGL/Petal.shader)，后两槽使用 [PetalSilk.shader](../assets/Shaders/BLGL/PetalSilk.shader)。两者共用 [Lustre.shaderinc](../assets/Shaders/BLGL/Lustre.shaderinc)。刘海与鬓发使用 [PetalLocks.shader](../assets/Shaders/BLGL/PetalLocks.shader)。单独的近景飞发用 [Filament.shader](../assets/Shaders/BLGL/Filament.shader)。[Pose.lua](../scripts/Game/Pose.lua) 只向角色传入眨眼、风摆、天气和手持光源等动态参数。

## 水墨武器与动作

- **松燕伞盾剑**　灯室交接和主角使用同一套[伞盾剑预制体](../assets/Prefabs/ParasolField.prefab)。收拢时直接贴背，剑身插入中轴。展开后左手握盾柄，右手抽剑。38 根骨骼包括中轴、滑套和 12 组伞骨、撑杆、扣件。[ParasolCarry](../scripts/Game/ParasolCarry.lua) 处理背负与交接，[ParasolMotion](../scripts/Game/ParasolMotion.lua) 负责格挡、挥剑和反击。
- **松翎弓**　[引缆弓预制体](../assets/Prefabs/InkBowField.prefab)用于巡灯架和角色手持。[InkBow](../scripts/Game/InkBow.lua) 驱动 7 骨弓身、两侧连杆、弦、箭筒和吊饰。筒内、搭弦和离弦三处共用 `InkArrow.mdl`。引缆弓仍可在非任务区域自由射击。
- **角色绑定**　[五层状态机](../scripts/FSM/Neris.fsm)负责移动、交互、重心、上身攻防和支撑腿。33 段动画与 [3C 骨架](../assets/official-3c-shooter/Skeletons/VoxelMale_Skeleton.skeleton) 配套。[PetalRig](../scripts/Game/PetalRig.lua) 在握点和脚底解算时转换骨骼坐标。换装时应一起核对角色模型、动作、轴向表和场景中的物理约束。
- **武器笔触**　[松翎弓](captures/M23/Arrow.webp)的墨线沿两段弓弦收向指尖，箭尾拖出飞白，打中实物才散墨。灯心保留青色确认，满弓点灯多一圈回墨。[松燕伞盾剑](captures/M23/Blade.webp)按剑尖的实际轨迹落笔，格挡和伞冲沿伞缘出墨，回光从伞柄连到镜灯。弦、箭迹和回光共用 [Brushstroke](../assets/Shaders/BLGL/Brushstroke.shader)，剑弧和伞缘用 [ParasolWake](../assets/Shaders/BLGL/ParasolWake.shader)。[水下与实战复核](captures/M23/Check.md)

## 四只机器兽与泡泡鱼

[主场景](../assets/Scenes/Main.xml) 的 `Menagerie` 里有四只机器兽。四只模型及泡泡鱼与本地定稿逐字节一致，模型在此 Git 基线上的最近一次变更均为 `5a83a7f`。游戏通过 [Species.lua](../scripts/Game/Species.lua) 对应名称与机构，通过 [Machine.lua](../scripts/Game/Machine.lua) 驱动运动与灯色。图鉴由 [Specimen.lua](../scripts/Game/Interface/Specimen.lua) 从实机对象取模型与材质，四种机械兽都能写生。断桥附近放慢帆鹿，按住右键观察响钳。铁蟹开战前也可以写生。

| 实景位置 | 角色与内部模型 | 骨骼 / 槽数 | 最容易认的材质与部件 | 模型版本 |
|---|---|---|---|---|
| 左上 · 望船岬 | 帆鹿 A17 · [Strider](../scripts/_proc/Strider.lua) | 23 / 12 | [Windcloth](../assets/Materials/Windcloth.xml) 双帆，[Saddlery](../assets/Materials/Saddlery.xml) 皮鞍和束带，静息时琥珀眼 | `b2f3299f8b4d` |
| 右上 · 断桥 | 响钳 R04 · [Pursuer](../scripts/_proc/Pursuer.lua) | 23 / 11 | [Trawl](../assets/Materials/Trawl.xml) 红色耳帆与白纹，Zest 铜钳 | `7d66aba086e4` |
| 左下 · 海底旧站 | 灯鳐 N09 · [Caiman](../scripts/_proc/Caiman.lua) | 22 / 11 | Trawl 张紧翼膜和尾舵，腹灯配独立探照光束 | `4672fb8d53d8` |
| 右下 · 山腹泵站 | 铁蟹 K01 · [Keeper](../scripts/_proc/Keeper.lua) | 29 / 11 | [Ember](../assets/Materials/Ember.xml) 炉心、阀灯与六条支撑腿 | `bddf4b239eba` |
| 水下鱼群 | 泡泡鱼 · [Puffer](../scripts/_proc/Puffer.lua) | 静态模型 / 1 | 83 个实例共用 [Puffer.xml](../assets/Materials/Puffer.xml)。[Puffers.lua](../scripts/Game/Puffers.lua) 传入状态，着色器驱动鼓胀与收鳍。材质版本 `ae67b5184854` | `6182014ef10c` |

- **釉面与铜件**　Nacre 象牙白、Jet 深蓝、Zest 铜色共用 [Ceramic.shader](../assets/Shaders/BLGL/Ceramic.shader)。前两者取 TideEnamel，铜件取 TideBronze。磨损跟随部件 UV。[Tideforge 贴图](../assets/Textures/Tideforge/)也供断桥等物体使用。
- **骨架与灯光**　Carbon、Alloy、Hose、Chrome 使用 Laminate。Cerulean、Oculus、Strontium 使用 Diode。每只机器兽克隆自己的 Oculus 控制警戒色。[Markings.lua](../scripts/Game/Markings.lua) 另给甲片加编号贴花。
- **布料**　Windcloth（`9d4a8f1f82da`）和 Trawl（`8bd6aac42b59`）同读 Sailcloth.png，前者有风摆，后者固定在肋条上。鞍具 Saddlery（`25aa82e448bc`）另用皮革磨损。铁蟹的 Ember（`b85e9e8d63e8`）走 Flux。

<details>
<summary>机器兽共用材质的版本号</summary>

| 材质 | 着色器 | 材质版本 |
|---|---|---|
| [Carbon](../assets/Materials/Carbon.xml) | Laminate | `968ca46946b8` |
| [Alloy](../assets/Materials/Alloy.xml) | Laminate | `fce9ec936e01` |
| [Hose](../assets/Materials/Hose.xml) | Laminate | `cf963c301a33` |
| [Chrome](../assets/Materials/Chrome.xml) | Laminate | `a950ac4f1747` |
| [Nacre](../assets/Materials/Nacre.xml) | Ceramic | `555e2fd761a9` |
| [Jet](../assets/Materials/Jet.xml) | Ceramic | `3fa4f1372ef5` |
| [Zest](../assets/Materials/Zest.xml) | Ceramic | `87b16ccdfe8f` |
| [Cerulean](../assets/Materials/Cerulean.xml) | Diode | `2cc88231c4dc` |
| [Oculus](../assets/Materials/Oculus.xml) | Diode | `13750c0381c1` |
| [Strontium](../assets/Materials/Strontium.xml) | Diode | `8f7225f34b45` |

</details>

## 结构磨损和裸露金属

上表记录烘焙材质。运行时由 [FrameFinish.lua](../scripts/Game/FrameFinish.lua) 把边缘磨损、接缝遮蔽和部件编号绑定到实景模型。机甲、帆船和泵站共 29 个模型使用同一幅 2048 × 1024 图集，按模型顶点顺序读取，不改原有 UV 或骨骼。改动参与烘焙的网格后，运行 `python -B tools/frame_finish.py` 同步更新图集与索引。只调灯光、动作和参数无需重新烘焙。

## 换版与核对

1. 展开主场景和预制体中 `Trailblazer / Neris` 的角色子树，核对模型、身体 8 槽、头部挂件 2 槽和物理绑定。对照本机 `docs/petal-3c.json` 的模型、骨架和动作输出摘要，检查状态机及混合空间的引用。旧版 `roster` 命令在当前工具中不可用。
2. 下列离线重建步骤用于旧版制作资料。重建后必须重新匹配 3C 骨架和动画，避免把旧的 119 骨模型与当前动作混用。
3. 日常改材质后重启 [Play.cmd](../Play.cmd)。仅重建雾灯时，准备本地 `docs/design/Seedwake/Foglight-Tripo/B-Petal/` 下的 `Foglight-Petal.glb`、`Textures/` 和 `.cache/verdant/atelier/Neris.glb`，按 [yulan.py](../tools/yulan.py) 配好 meshoptimizer，运行 `python -B tools/petal.py`。高模与制作缓存不随仓库分发。
4. 需要重新换装时，在 [Diver.lua](../scripts/_proc/Diver.lua) 选择 `Petal`、`Yulan` 或 `Neris`，备好相应的 `.skin` 缓存和项目构建工具。前两版还需要同名 Veil 缓存。运行 `python -B tools/neris.py outfit` 同步主场景角色子树与预制体。只改预制体不会更新主游戏。
5. 用 `.\Play.cmd --check-assets` 检查资源，`python -B tools/check_sampling.py` 核对实际贴图加载。复拍可用 `python -B tools/neris.py light --tag Review01 --only Front_Quarter_Sunward_Visage` 和 `python -B tools/neris.py ride --tag Ride01`。每次另取新标签，输出在 `.cache/verdant/`。

## B-Petal 初次接入时的实测

- Windows Release 以 Vulkan 运行，Runtime SHA-256 前缀为 `2af13f5a4c53`。原整装模型与材质加载通过，主场景和预制体 8 个身体材质槽一致。
- `python -B tools/neris.py roster` 通过，主场景与预制体一致；`python -B tools/check_sampling.py` 检查 245 个绑定通过。
- 主游戏 `--shot RestoreShot01 --frame 120 --size 1280x720` 与五灯棚拍 `Front_Quarter_Sunward_Visage` 四机位通过，无脚本错误，四张棚拍 `ik_mm=0.00024`。
