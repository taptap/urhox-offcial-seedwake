# 守灯 · KEEP THE LIGHT

![守灯 · 春汛之夜](docs/captures/M6/DockTitle.png)

春汛之夜，父亲的红帆停在断桥外。往常，母亲总会让灯塔闪三下。今晚，整片海峡一盏灯也没亮。

你是小满。母亲最后一班岗的记录沉在海底，分藏在两座观测站里。你得弄清她为什么没闪灯回应，才能把船带回家。

![断桥外等候闪灯回应的红帆](docs/captures/M16/Sail.jpg)

## 启程

[骑射双帆灯](docs/captures/M16/Gate.jpg) · [铁蟹交战场地（旧版）](docs/captures/M16/Keeper.jpg) · [本轮能力](docs/captures/M16/Awards.jpg) · [百塔亮起](docs/captures/M16/Home.jpg)

沿途景色　[双帆开闸](docs/captures/M6/VoyageGate.png) · [西站借泡](docs/captures/M6/VoyageWest.png) · [东站借光](docs/captures/M6/VoyageEast.png) · [侧廊借力](docs/captures/M7/TideRelay.jpg) · [暗河出口](docs/captures/M6/VoyageRise.png) · [东舷踏灯](docs/captures/M7/TideStep.jpg) · [闪灯回应](docs/captures/M6/VoyageReply.png)

**Windows 源码版**　准备支持 Vulkan 的显卡与 Python 3.12。默认使用独立 engine 仓每日编译的 Windows Release `D:\Engines\urhox-engine\build_agent\bin\UrhoXRuntime.exe`。仓库已有完整脚本、场景和烘焙资源。引擎根目录由 `URHOX_ENGINE` 覆盖，构建脚本和文档可单独用 `URHOX_TOOLS` 指定，详见[本地开发指引](LOCAL-DEV.md)。

双击 [Play.cmd](Play.cmd) 或 [启动源码版.cmd](启动源码版.cmd) 启动游戏。首次编译着色器需要一点时间。出现「开始游戏」后点击或按 Enter，红帆开场后进入「白穗测风」。在标题页用 ↑ ↓ 或 W、S 选择，Enter 或空格确认。可先看「操作指南」，按 Esc 返回。旧快捷方式 `Play-beta79.cmd` 和参数 `--beta79` 会提示已切换，始终运行同一源码版。普通启动和截图无需主仓工具。

M6 的[海岸植被与披风](docs/captures/M6/M6Bound_Levee.png)和[逆光发丝](docs/captures/M6/M6Bound_Sunward.png)已并入根目录工程。日常修改使用 `scripts/`、`assets/` 和 `tools/`；[迭代记录](docs/captures/M6/GroveAB.json)、历史视频和已构建的 Web 包不参与本地场景加载。

运行 `.\Play.cmd --doctor` 核对工具和资源路径，`.\Play.cmd --build` 构建本地预览索引并检查场景，`.\Play.cmd --check-assets` 只读检查游戏资产。修改运行时纹理配方后重启游戏即可。地表和断桥的离线贴图按[程序化制作入口](#程序化制作入口)分别重烘。

**在 Windows 上用浏览器试玩**：如果拿到的是 Web 候选 ZIP，请完整解压到空目录，双击其中的 `PlayWeb.cmd`。需要 Python 3、网络和支持 WebGPU 的桌面 Chrome 或 Edge，不需要编辑器。保持命令窗口打开，等场景预热约一分钟。看到望船岬后点击画面，按 W 前进，跟随当前版本的画面提示。退出时关闭命令窗口。

工程目录的 [PlayWeb.cmd](PlayWeb.cmd) 用源码构建器准备预览，要求同仓 `build_agent_wasm/bin` 已生成配套 Web Runtime，缺失时停止。本次 Windows 环境缺此构建。浏览器目标仍需联网获取官方播放器、清单模板及平台依赖。下列 Web 操作均需先满足这些条件。

**在自己的 Tailscale 网络里试玩**：主机连上已启用 HTTPS 的 Tailscale 后，在工程根目录运行 `python -B -u -X utf8 tools\web_preview.py --tailnet`。等终端显示 `Available within your tailnet`，复制 `Private playtest` 后的完整网址，在有权访问主机 8443 端口的设备上打开。只提供客户端和网页运行时，不上传到发行平台。主机和命令需保持运行，按 Ctrl+C 停止。修改资产后重启命令会重新构建；保留本机 `.amp/in/vh-playtest.key` 即可沿用同一网址。请勿公开此文件或链接。

**准备 Web 构建目录**：运行 `python -B -X utf8 tools\web_release.py --directory`。脚本检查资源完整性，输出包含 `.project/project.json` 和 `dist/` 的独立目录，供官方上传器读取。保留其中的 `web-runtime/`，编辑器重新构建会清空版本目录并换回未修复的引擎入口。省略 `--directory` 则生成本机试玩 ZIP。两种方式均不上传。

| 动作 | 键鼠 |
|---|---|
| 移动、环顾 | WASD、鼠标 |
| 步行 | 按住 V + WASD，松开 V 恢复跑步 |
| 跳跃、上浮 | 空格 |
| 翻滚、冲刺 | 徒步点按 Shift，配合方向键翻滚。平时长按 Shift 冲刺，持剑或交战时按下即滚。骑乘时按住加速，水下按住下潜 |
| 蹲伏、滑铲 | 按 C 蹲下或起身，冲刺中按 C 滑铲 |
| 上鞍与嵌芯 | 靠近按 E。终章也可按 E 回应父亲 |
| 收拔武器 | X 收起或拔出当前武器。脱战后 5 秒不用武器会自动收起，保留淡金选中框。左键直接拔出接攻击，右键直接举弓或架盾。取弓前可右键观察，武器栏隐藏 |
| 双武器切换 | 1 选松翎弓，2 选松燕伞盾剑。武器收起后仍按当前选择切换，滚轮只在已获得的武器间循环 |
| 1 · 松翎弓（引缆弓） | 右键自由瞄准，左键点射或按住蓄力后松开。水下和骑乘时也能射击 |
| 2 · 松燕伞盾剑 | 左键连按接三段剑招，跳起按左键落地劈斩。按住右键举伞，挡住攻击后点左键反击 |
| 铁蟹横扫、重砸 | 离开红圈或翻滚闪避。手持伞盾剑时也可以面向铁蟹举伞格挡 |
| 西站借泡、侧廊蓄力、暗河出口上浮 | 松开移动、下潜和上浮键，停一拍 |
| 东站借光 | 横游穿过银鱼群，可分几次游完 |
| 西舷蓄水、东舷踏灯 | 在大圆灯上站稳举盾，靠近小灯斩断缆绳后踏灯 |
| 追踪或返回主线 | 在野外按 Q 追踪野花，在拾光册中按 Q 追踪收藏或开始巡灯曲。再按 Q 返回主线 |
| 野外写生 | 探索时按住右键观察机械兽。瞄准灯心或进入战斗时优先使用武器 |
| 可选的陆地野花册 | 用 F 或附近引路灯唤醒，靠近自动采粉 |
| 返回最近落脚点，终章看向信标 | R |
| 暂停、打开守灯手记、恢复鼠标 | Esc |
| 渲染与美术检视台、自由相机 | Tab、F9 |

## 为回港的船点灯

**默认主线**　在标题页选择「开始游戏」，跟随小满在白穗间测风。原来的 16 个目标中间加入铁蟹封锁战。正常路线只需按两次 E，上鞍和最后嵌入灯芯。两封信自动收好，全部可选收集都能跳过。

金色铜环代表可射灯。转动鼠标让目标进入准星，右键瞄准，左键按下再松开射出光矢。命中会有钟声和流光。主线共八个灯靶，分别是一个风向灯、两盏风闸灯、两盏展柜灯、两个压力灯和塔顶最后一箭。光矢自动恢复，不会伤到帆鹿、灯鳐或鱼群。

**望船岬**　开场可以看完红帆的镜头，也可以直接移动。沿白穗走约 5 米测定风向，靠近巡灯架取弓。顺着缆绳射亮高处的风向灯，帆鹿会脱困并主动迎上来。靠近鞍座按 E 上鞍，沿桥直行。听到钳响也不用躲，响钳会让路。

桥上有两对雾钟。骑着帆鹿按住 Shift 疾驰穿过，钟圈会转青，多一条小艇跟着红帆归港。也可在鞍上瞄准补射。慢骑、不敲钟也能通关。闸前自动减速。先射哪边的风灯，那面帆就先展开。两帆齐亮才会开闸。想补敲雾钟，可以在开闸前掉头回桥。到桥头会自动下鞍，可以直接走入海，也可以跳下去。

![穿过第二对雾钟，两圈青光亮起](docs/captures/M6/HomewardBells.jpg)

**海底旧站**　入水时先松开冲刺键，再按住 Shift 下潜。松开后可以悬停，按空格上浮。两个观测站任选先后。

- 西站借泡：在金色铜壳旁的泡泡鱼中间停一拍。它们会用气泡托起记录器，收下母亲的信。
- 东站借光：横游穿过铜壳前的银鱼群，灯鳐会顺着你游过的地方照亮三道铜肋。漏了一段就游回来，已亮的灯不会熄灭。

![泡泡鱼在铜壳旁吐出气泡](docs/captures/M6/VoyageWest.png)

横渡两站之间的断拱，上层可以借流加速。也可以潜下去，从三簇管珊瑚上方游过。每一簇第一次经过时，都会送你一颗小灯。两封信收齐后、取芯前，仍可回到下层补收。取芯和闪灯回应时，沿途的小灯会按收集顺序亮起。不凑齐也能通关。首次穿过中段时选择的水层，会在第二封信和闪灯回应时留下灯鳐印或气泡印。

**灯室与暗河**　提前游进展厅，没收到信的那一侧会有光沿着展柜往回跑。两封信收齐后，朝展厅左右各射亮一盏展柜灯。沿着光游到航图前，靠近铜环一起接过灯芯和母亲的整套伞盾剑。从巨屏左边或右边绕过去都行。

等泡泡鱼跟上来，试试松手停一拍。它们会围过来鼓起肚子。这时朝想去的方向划水，鱼群会送你一程，松开就减速。也可以一直按平常的速度游。

![停下来等泡泡鱼围拢，下一次划水就能借力](docs/captures/M7/TideRelay.jpg)

**两格可切换，身上只留一套。** 选弓时只带弓和箭筒。选伞盾剑时只带整套伞盾剑。切换时先收好上一把，按 X 或自动收起也只挂当前这一把。第一次手动选择前，逆流和近战仍会自动取伞。手动选过以后，进出任务区也会保留选择。切换会取消手上的蓄力，松开再按可发起新攻击。按 R 保留选择，重新启程后重新取得装备。

侧廊遇到迎面而来的逆流时，选 2，按住右键举伞，顶住水压再前进。沿蓝灯游过三座泵，按 1 切回弓，瞄准转动的灯芯借流加速。第二座泵上层快、下层缓。出了最后一座泵，松开移动键停一拍，鱼群会托你上浮。也可以直接按住空格，朝金色灯带游上岸。

![鱼群接力穿过暗河](docs/captures/M6/VoyagePumps.png)

**山腹铸厂**　走到主阀的刻度圈内，先射来水侧的灯，再射另一盏。手轮转动后退出刻度圈。人在圈内时泵站会等你，没有倒计时。先收到哪边的信，哪一侧的地灯就先亮。

- 西舷：像在西站借泡一样，走上大圆灯，松开方向键，按住右键架盾蓄水。
- 东舷：靠近每盏小灯，左键挥剑割开缆绳再踏过去。先踩哪一盏都行，漏了就折返，不用跳。

![西舷的灯绕着脚边蓄水](docs/captures/M7/TideStill.jpg)

![东舷的三盏灯，踩过的灯会飞向阀门](docs/captures/M7/TideStep.jpg)

**铁蟹的最后一班岗**　三阀泄压后，可以先去西炉采炉心花。准备好就走进主轴前庭的光圈。铁蟹还在执行母亲的封航命令，打掉它的三段封锁护甲，它便会退开。

- 拉开距离射击，或绕到壳边连续挥剑。弓和剑都能从头打到尾，随时可以换。
- 看见铁蟹抬钳，走出红圈或朝侧面翻滚。翻滚快结束时可以提前点左键，起身就出剑。举伞挡住后也能接反击。
- 第一段横扫慢，第二段横扫快、重砸慢。最后一段横扫后，离得近还会有一次追砸。看到新的落点再躲，或精准挡住横扫，打断追砸。
- 破甲后可以追击一小套。命中时剑和钳甲短暂停顿，镜头仍能转动。
- 落败或按 R 返回落脚点，已破的护甲和当前段的削减进度都保留。三阀、装备和收集进度也会保留。

**双月升起**　铁蟹让路后，到主轴下的灯座按 E 嵌入灯芯。走到圆台中央自动上升。在塔顶举弓，射亮新航道的第一座信标。100 座灯塔亮起后，按 E 用三次闪光回应父亲的船，或静静等船入港。船队沿灯室航图的弯道绕开断桥。最后一箭命中后，转动鼠标或按方向键可以提前结束航道跟拍。只有在 Esc 手记里两次确认「重新启程」才会清空旅程。

![百塔的光沿着新航道亮起](docs/captures/M17/Channel.jpg)

![两对雾钟都敲响后，红帆带着两条小艇进港](docs/captures/M16/Fleet.jpg)

## 野花册与守灯手记

五种野花都可以跳过。按 Q 可以追踪附近的野花。水下也可以直接跟着漂走的光点游，靠近花心会自动写生。留意花旁的光点，它们会拼出[帆影](docs/captures/M7/TideSail.jpg)或[双月](docs/captures/M7/TideMoons.jpg)。陆地野花在约 20 米内按 F 唤醒，或射亮附近的金灯，靠近花心就能收集。收入野花册的花会在终章的升降台上开放。

按 Esc 打开**守灯手记**。W / S 切换野花册、海底来信、操作指南和拾光册，A / D 翻页，也可以直接点页签。选中本区未采集的花按 Q，会合上手记并指向这株花。再次按 Q 返回主线。手记可重读两封信和泵站值班簿，回到落脚点会保留本次旅程的收集进度。

![从东站走上层水路，西站来信盖上了灯鳐印](docs/captures/M6/HomewardLetter.jpg)

**拾光册**　八盏灯来自草坡追灯、两组雾钟、三簇珊瑚光与两侧泄压后的举伞接灯。两站回忆灯和四件旧物组成六份家庭回忆。另有六件水下珍藏。可选灯靶一共十二处，含两组雾钟、两站回忆灯、三座泵和五种野花的引路灯。疾驰与补射同一组雾钟只记一次。翻到想找的类别，按 Q 或点「追踪附近」即可跟随本区目标。

**巡灯曲**　按 Esc 打开拾光册，切到「巡灯曲」，按 Q 或点「跟随音符」。每首有九个音符。两音间隔不超过 5.8 秒可连音，放慢脚步也能收录。本区可中断续奏，奏完可重奏刷新最长连音。按 Q 即可回到主线。

| 曲名 | 在哪里开始 | 怎么奏响 |
|---|---|---|
| 风过白穗 | 上鞍前的望船岬 | 穿过风铃，靠近光羽时起跳 |
| 雾下鲸歌 | 取芯前的海底双站 | 跟随鱼群下潜、停一拍、上浮 |
| 炉心轮舞 | 铁蟹让路后、嵌芯前的前庭 | 随火星举伞、挥剑和翻滚 |

![雾下鲸歌，跟随音符游过断拱](docs/captures/M17/Patrol.jpg)

终章按 E 回应父亲时，收录的三首曲子会分别点出帆船、鲸影和灯伞。没有收集曲子也能看完归港。

**本轮能力**　按 Esc 打开操作指南，可查看四项进度。首次写生后写生速度提高 25%，点亮两组雾钟后徒步冲刺速度提高 10%，收集三种野花后采集半径扩大 25%，收齐三颗珊瑚光后潜泳水平速度提高 10%。每项只生效一次，返回落脚点会保留，重新启程会清空。

| 野花册 | 寻找位置 |
|---|---|
| 二月兰、风葵 | 启程时转身，沿身后的花坡与山脊寻找。骑上帆鹿之前返回银芒丛 |
| 海灯花 | 沉没展厅以西，穿过西侧观测站后方两根穹顶基座之间的缺口，潜到约 10 米深 |
| 紫珊瑚 | 拿到灯芯后，从巨屏右边出去，贴着外墙绕到东边的海带林 |
| 炉心花 | 三阀泄压后，在启动升降台前去炼铸厅西侧的炉口找一朵红花 |

## 检视与重玩

Tab 打开检视台后，可以拖动时间、预览天气、对照渲染通道。右侧的「机械兽图鉴」可以转动模型，切换自然姿态和行为观察。按住鼠标右键在野外写生，分别记录帆鹿、灯鳐、铁蟹和响钳。建议在上鞍前写生帆鹿。

**海面与船队**　远处海浪、近船排水和船尾水纹一起随风变化。红帆的分段帆翼随船速展开，靠港后逐渐收拢。终章首灯点亮，船队才会沿新航道转向。角色、机甲材质和海面道具的制作说明见[角色与材质核验](docs/characters.md)。

「复位闸门与机械兽」会保留泄压进度、野花册、图鉴与已读记录。若在门洞内操作，会回到桥上的安全位置。F9 切入自由相机后，用空格或鼠标右键升降、Shift 加速、滚轮调焦。再次按 F9 回到角色。Esc 菜单可回落脚点、重新启程或退出。落脚点只在本次旅程内有效。重新启程会清空本轮进度。

Windows Vulkan 游玩时，水下介质使用半分辨率，云影贴图与滤波贴图分别为 384×384 和 192×192，屏幕空间反射使用第 2 档并保留降噪。游戏输出分辨率不变。导演录制、探针采集和角色研究镜头沿用各自的画质设置。

展厅屏幕会把原生解码的 180 帧影像缓存在显存中，按原有 30 fps 循环播放。Windows Vulkan 版会在接近展厅时并行预读原片与两个无转码分段，分段不可用时仍可从原片预读。帧数据占约 633 MiB。需要降低显存占用时用 `.\Play.cmd -vh-loopcache=0` 直接解码循环。首次解码和连续上传的开销会因机器而异。

## 实机短片

仓库提供录制工具，不附带历史成片。录制后在 `docs/pv/` 查看 `PV_4K_60fps_Master.mp4`、`PV_1080p_60fps_Share.mp4`（各 75 秒）和 `PV_Vertical_15s_Highlight.mp4`（9∶16，15 秒）。

三版均为 60 fps。观看成片不需要安装引擎。新版导演版《三声回响》用 13 个机位重演引航主线：从泡泡鱼与灯鳐的水下近景切到白穗测风、双帆开闸，再随雾灯跃海，穿过双站取回灯芯。鱼群的三声回响在东舷踏灯与片尾百灯中重现。片名在升灯后出现，片中不插播白模或拆甲演示。导演版按镜头调度角色，不是连续操作录像。

使用本地雾灯面部素材录制的版本仅供个人学习研究和本地审片。文件名中的 `Share` 仅指压缩规格，不代表已取得传播授权。

- **重新录制**　双击启动后按 Tab，点「录制实机 PV」，或在根目录运行 `.\Play.cmd --record-pv`。录制会结束当前游玩，读取本地场景和资产。请保留启动器窗口，让录制、转码和检查一并完成。所有版本检查通过后才开始替换文件。缺少部分版本、缺少记录或旧成片的 SHA-256 已变时会暂停。
- **所需空间**　C 盘预留 121 GB 可用空间。4,500 帧原生 3840×2160 无损帧占约 112 GB。录制成功会清理该次缓存。固定步长为 1/60 秒，实际耗时随机器而变。
- **制作环境**　使用本地源码版 Runtime、Python 3.12、NumPy、SciPy、psutil 和 PATH 中的 FFmpeg 9.0、ffprobe。程序从 SoundSynth 导出分轨，每帧对应 800 个 48 kHz 采样点。竖屏版重新选取焦点，保留原始纵向视野，另编 15 秒配乐。
- **核对**　录制成功后，运行 `.\Play.cmd --check` 或 `.\Play.ps1 --check` 可在本机只读核对场景依赖、地形和三版视频。它会比对拍摄时的项目指纹，提示录制后是否改过场景或制作源。`docs/pv/Projection.json` 记录片源、事件帧、声轨、编码参数、逐帧检查和成片哈希。要比对原始声音和画面，可在录制命令追加 `--keep-rushes` 并运行 `python -B tools/cutcheck.py --full --vmaf`。`--full` 另取逐帧完整像素指纹，并比对整轨和每半秒起算的一秒音频窗。`--vmaf` 会追加分享版与全部 4,500 张原始画面的对照。保留模式会留下当次临时帧供检查，默认模式更适合日常使用。

## 程序化制作入口

游玩和重新录制时，小满默认穿戴雾灯 B-Petal 整装。[主场景](assets/Scenes/Main.xml)和[角色预制体](assets/Prefabs/Neris.prefab)直接加载 [Petal.mdl](assets/Models/Petal.mdl) 和近景发丝。当前 Petal 使用 134 根骨骼，动作和武器挂点须与新版 3C 骨架匹配。旧版 119 骨动作仅适用于原骨架。实机采用 [Petal 五层状态机](scripts/FSM/Neris.fsm)，由移动、交互、重心转移、近战上身与支撑腿共同驱动。动作与机械伞引用本地 Petal、Voyage 和 ParasolField 资源，正常开局不会预先解锁装备。头部和贴图使用 GymBundleBoysandGirls 的 `SK_GYMGIRLS_HEAD_02`，对外分发前须核对素材许可。

仅重做雾灯时，准备本地 `docs/design/Seedwake/Foglight-Tripo/B-Petal/` 下的 `Foglight-Petal.glb` 和 `Textures/`、`--tailor` 生成的 `.cache/verdant/atelier/Neris.glb`，并按 [yulan.py](tools/yulan.py) 文件头安装 meshoptimizer。运行 `python -B tools/petal.py` 生成蒙皮和贴图，再运行 `python -B tools/neris.py outfit`。后一步只换主角并同步预制体，不重建世界。要换回玉兰或原版，将 [Diver.lua](scripts/_proc/Diver.lua) 的 `outfit` 改为 `"Yulan"` 或 `"Neris"`，备好对应的 `.skin` 缓存后再运行后一步。

下列操作会重建对应的项目文件，仅在修改制作源时执行。所有命令均从根目录运行，脚本位于 [scripts/_proc](scripts/_proc)。角色重绑需要 Pillow、Numba、Blender 5.2 和未随仓库分发的 `.cache/tripo/Neris_Tripo_H35.glb` 原件。首次 `--bake` 如果没有 `Neris.skin` 缓存，也会触发重绑并检查原件的 SHA-256。

| 制作内容 | 入口与次序 |
|---|---|
| 真实地形、海床与开洞 | `python -B scripts/_proc/Coast.py` 需要独立引擎另行提供 WorldTerrainCLI。再运行 `python -B scripts/_proc/Habitat.py` 重建种植点与林下遮蔽、银芒远景覆盖图。只再生覆盖图可加 `--cover-only` |
| 土路、草地、岩壁和潮滩 | 修改 [Strata.lua](scripts/_proc/Strata.lua) 或 [Headland.xml](assets/Materials/Headland.xml) 的 `WTDetail` 首值后，运行 `python -B tools/tideforge.py --strata`。源码版按地面实际尺寸生成纹理，Pillow 打包成 [八张贴图](assets/Textures/Strata)。重启游戏即可，不用重建地形或场景。`Coast.py` 不再覆盖这些贴图 |
| 断桥与机械兽的金属、釉面 | 修改 [Tideforge.lua](scripts/_proc/Tideforge.lua) 后运行 `python -B tools/tideforge.py`，用源码版 TextureBaker Graph 和 Pillow 写入 [九张贴图](assets/Textures/Tideforge)，并用同仓构建器补齐元数据。机械兽按自身 UV 读取釉面和铜材，磨损会随关节运动。无需重烘场景，游戏直接读取成图 |
| 榕树、棕榈和林下蕉叶 | `python -B tools/tideforge.py --bark` 用源码版生成树皮与地衣。`python -B scripts/_proc/Foliage.py` 用 NumPy、SciPy 和 Pillow 生成叶色、法线、透光和粗糙度贴图。两步可独立执行，重启游戏即可。只有修改 [树形](scripts/_proc/Woodland.lua) 时才需要按下方场景流程重建模型和林地边界 |
| 星空、体积云、粒子、展厅影像 | 分别运行 `scripts/_proc/` 中的 `SkyNoise.py`、`Westerly.py`、`Squall.py`、`Transmission.py` |
| 人物与动作 | `.\Play.cmd --tailor --bake` 从 H3.5 原件生成原版分区 PBR、119 根骨骼和 18 段动作，再按 `outfit` 重建场景。`Petal` 和 `Yulan` 复用各自烘焙好的模型，分别由 [petal.py](tools/petal.py) 和 [yulan.py](tools/yulan.py) 适配 |
| 场景与通用模型 | `.\Play.cmd --bake` 运行 `Bake.lua`，写入 `assets/Scenes/Main.xml`、模型和关联元数据 |
| 红帆、船队与雾钟 | 场景烘焙时由 [Packet.lua](scripts/_proc/Packet.lua) 生成船体、帆具、吊架、雾钟和光圈。帆布色纹和风摆见 [Suncloth.shader](assets/Shaders/BLGL/Suncloth.shader)。[Homeward.lua](scripts/Game/Homeward.lua) 在游戏中按船首尾的实时浪高、敲钟次数与灯塔进度驱动同一支船队 |
| 景物反射 | 场景稳定后用 `.\Play.cmd --survey-probes` 采集三处 HDR 六面图并预滤波。结果写入 `assets/Reflections` |
| UUID 校验与补齐 | `.\Play.cmd --meta` 只调用指定版本的 `project_builder.py --meta-only` |

### 小满的原版蒙皮与共用步态

早期的 18 段动作共用 119 根骨骼。行走和潜行的双步周期分别为 0.78 秒和 0.72 秒，移速仍为每秒 1.70 米和 1.72 米。蹲下时左手移向披风扣，骑乘、持弓和松弦各用独立的手指姿势。下方影像与检测数据记录的是早期原版蒙皮，不代表当前动作。

[原版与优化版左右对比](docs/captures/M5/NerisCompare.mp4) · [四套步态对比图](docs/captures/M5/NerisCompare.jpg)

左侧为重绑前的角色，右侧为优化版。两边用相同机位和速度跑同一段山路，保留各自的步频。前 10 秒依次是走路、小跑、冲刺和潜行，最后 4 秒以 0.25 倍速回放冲刺，可观察屈肘摆臂与脚掌着地。

[四套步态实拍](docs/captures/M5/NerisTrail.mp4) · [18 段动作图](docs/captures/M5/NerisPoses.jpg) · [蒙皮和接触检测](docs/captures/M5/NerisMotion.json)

Blender 在原网格上绑定骨骼，使用多姿势约束调整肩、肘、髋和衣物接缝的权重，再通过 `Neris.skin` 写入原生 MDL。[Motion.py](scripts/_proc/atelier/Motion.py) 读取 `tools/neris_expedition.npz` 中的 make-motion 拟合数据，按 82% 散步和 18% 快走混合行走与潜行的上身动作，脚掌着地和滚动单独求解。小跑混合这套数据与 CMU 动捕，冲刺沿用 CMU 动捕。

游玩只读烘焙好的 `.ani`。要重新生成 `tools/neris_strides.npz` 中的 [CMU Graphics Lab 动捕](https://mocap.cs.cmu.edu/)（NSF #0196217）拟合数据，将 [16.asf](https://mocap.cs.cmu.edu/subjects/16/16.asf)、[16_15.amc](https://mocap.cs.cmu.edu/subjects/16/16_15.amc)、[16_35.amc](https://mocap.cs.cmu.edu/subjects/16/16_35.amc)、[09.asf](https://mocap.cs.cmu.edu/subjects/09/09.asf)、[09_01.amc](https://mocap.cs.cmu.edu/subjects/09/09_01.amc) 放进 `.cache/mocap/`，先运行 `python -B tools/neris_mocap.py .cache/mocap`，再按上表重建人物。[CMU 使用说明](https://mocap.cs.cmu.edu/faqs.php)允许复制、修改和再分发数据。

用 `python -B tools/neris.py light --tag Gallery --width 3840` 逐机位拍摄。下列前四条命令分别记录当前角色的原地动作、转身、实际上下坐骑和山路匀速移动。最后一条检查器只适用于 H3.5 整套原装网格，须先换回 `Neris` 再录制四组动作。每次复测选用新标签，在最后一条中按相同顺序引用。

```powershell
python -B tools/neris.py cycle --tag Steps
python -B tools/neris.py turn --tag Turns
python -B tools/neris.py ride --tag Outrider
python -B tools/neris.py trail --tag Footfalls
python -B tools/neris_check.py Steps Turns Outrider Footfalls
```

检查器读取渲染后的骨骼矩阵、工程内两个 MDL、三张角色贴图及原始 GLB，报告位于 `.cache/verdant/Steps-motion.json`。`mid_stance` 用原地动作估算支撑中段的前后速度误差；`trail` 在场景内按目标速度直线移动根节点，测量同一阶段脚踝在世界水平面上的速度，并检查发辫、披风、衣摆和前臂的穿插。两项均不代表整步滑动距离或玩家急转表现。[角色动作图](docs/captures/M5_Hero/Rig_18.jpg)和[检测记录](docs/captures/M5_Hero/Motion_Tripo.json)已随角色更新，重绑前的表现见上方左右对比。

本地制作档案另存于 `docs/FINAL_REPORT.md`、`docs/STATUS.json`、`docs/BLOCKERS.md` 和 `TASK_BRIEF.md`，不随公开仓库分发。
